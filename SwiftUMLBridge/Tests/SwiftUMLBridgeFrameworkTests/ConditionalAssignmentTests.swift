@testable import SwiftUMLBridgeFramework
import Testing

/// Assignments whose value is one of several cases, or that go through a weak `self` (#309). The rules
/// that matter to a reader of a diagram are in `Specs/Features/state/detection.feature`.
@Suite("Conditional assignments")
struct ConditionalAssignmentTests {
    /// The transitions of `load`, as `idle>loading`. `*` is an unknown state.
    private static func arrows(_ body: String) -> Set<String> {
        let source = """
        enum Phase { case idle, loading, paused, done, failed }
        final class Job {
            var phase: Phase = .idle
            func load() async throws {
                \(body)
            }
        }
        """
        let transitions = StateMachineExtractor.extract(from: source).first?.transitions ?? []
        return Set(transitions.map { "\($0.from)>\($0.toState)" })
    }

    /// `body`, run while the phase is idle.
    private static func arrowsWhenIdle(_ body: String) -> Set<String> {
        arrows("switch phase {\ncase .idle:\n\(body)\ndefault: break\n}")
    }

    @Test("the code after starts from each value", arguments: [
        ("phase = ready ? .loading : .paused; phase = .done", ["loading>done", "paused>done"]),
        ("phase = if ready { .loading } else { .paused }; phase = .done", ["loading>done", "paused>done"]),
        ("phase = ready ? .loading : phase; phase = .done", ["loading>done", "idle>done"]),
        ("phase = ready ? .loading : self.phase; phase = .done", ["loading>done", "idle>done"]),
        // Nothing is said of the value of `next()`.
        ("phase = ready ? .loading : next(); phase = .done", ["loading>done"]),
        ("phase = if ready { .loading } else { fatalError() }; phase = .done", ["loading>done"]),
        ("phase = if ready { .loading } else { throw Late() }; phase = .done", ["loading>done"]),
    ])
    func afterwards(body: String, later: [String]) {
        let values = Self.arrowsWhenIdle(body).filter { $0.hasPrefix("idle>") && $0 != "idle>done" }
        #expect(!values.isEmpty)
        #expect(Self.arrowsWhenIdle(body).subtracting(values) == Set(later))
    }

    /// The second switch assigns nothing. It has `failed` as a state to go on from only if the value before
    /// it can't be read.
    @Test("only a value that can't be read may be any case", arguments: [
        ("phase = ready ? .loading : last ?? next()", true),
        ("phase = if ready { .loading } else { throw Late() }", false),
        ("phase = if ready { .loading } else { log(); throw Late() }", false),
        ("phase = if ready { .loading } else { fatalError() }", false),
        ("phase = if ready { .loading } else { preconditionFailure() }", false),
        ("phase = if let phase = saved { phase } else { .loading }", true),
    ])
    func unreadable(body: String, isUnreadable: Bool) {
        let arrows = Self.arrowsWhenIdle("""
        \(body)
        switch phase { case .failed: log(); default: break }
        phase = .done
        """)
        #expect(arrows == Set(["idle>loading", "loading>done"] + (isUnreadable ? ["failed>done"] : [])))
    }

    @Test("a parameter or variable with the property's name isn't the property", arguments: [
        ("self.phase = saved; self.phase = .done", []),
        ("self.phase = phase; self.phase = .done", []),
        ("let phase = saved; self.phase = phase; self.phase = .done", []),
        ("if let phase = saved { self.phase = phase; self.phase = .done }", []),
        ("self.phase = ready ? .loading : phase; self.phase = .done", ["idle>loading", "loading>done"]),
        ("self.phase = ready ? .loading : self.phase; self.phase = .done",
         ["idle>loading", "loading>done", "idle>done"]),
    ])
    func shadowed(body: String, expected: [String]) {
        let source = """
        final class Job {
            enum Phase { case idle, loading, done }
            var phase: Phase = .idle
            func load(_ phase: Phase) { switch self.phase { case .idle: \(body); default: break } }
        }
        """
        let machine = StateMachineExtractor.extract(from: source).first
        #expect(machine?.transitions.map { "\($0.from)>\($0.toState)" } == (expected.isEmpty ? ["*>done"] : expected))
    }

    /// The transitions of a type with `function`, whose property is `phase`.
    private static func transitions(of function: String) -> [String]? {
        let source = "final class Job { enum Phase { case idle, done }; var phase: Phase = .idle; \(function) }"
        return StateMachineExtractor.extract(from: source).first?.transitions.map { "\($0.from)>\($0.toState)" }
    }

    @Test("a switch over a parameter says nothing of the property", arguments: [
        "func go(_ phase: Phase) { switch phase { case .idle: self.phase = .done; default: break } }",
        "func go(_ phase: Phase) { self.phase = switch phase { case .idle: .done; default: next() } }",
        "func go() { run { phase in switch phase { case .idle: self.phase = .done; default: break } } }",
        "func go() { run { (phase: Phase) in self.phase = switch phase { case .idle: .done; default: next() } } }",
        "func go() { run { (_ phase: Phase) in switch phase { case .idle: self.phase = .done; default: () } } }",
        "init(_ phase: Phase) { func go() { switch phase { case .idle: self.phase = .done; default: () } }; go() }",
        "func go(_ phase: Phase) { run { [phase] in switch phase { case .idle: self.phase = .done; default: () } } }",
        // The `phase` that is assigned to is a variable of its own.
        """
        func go() { run { phase in
            switch phase { case .idle: self.phase = .done; default: break }
            do { var phase = old; phase = next(); print(phase) }
        } }
        """,
    ])
    func valueParameter(function: String) {
        #expect(Self.transitions(of: function) == ["*>done"])
    }

    @Test("a switch over an inout parameter or a copy of the property may be over the property", arguments: [
        "func go(_ phase: inout Phase) { switch phase { case .idle: phase = .done; default: break } }",
        "func go(_ phase: inout Phase) { switch phase { case .idle: try phase = .done; default: break } }",
        "func go(_ phase: inout Phase) { phase = switch phase { case .idle: .done; default: next() } }",
        "func go() { run(&phase) { phase in switch phase { case .idle: phase = .done; default: break } } }",
        "func go() { run(&phase) { phase in switch phase { case .idle: try phase = .done; default: break } } }",
        """
        func go() { run(&phase) { (phase: inout Phase) in
            switch phase { case .idle: phase = .done; default: break }
        } }
        """,
        """
        func go(phase: Int) {
            let phase = self.phase
            switch phase { case .idle: self.phase = .done; default: break }
        }
        """,
        """
        func go() { run { [weak self] in
            guard let phase = self?.phase else { return }
            switch phase { case .idle: self?.phase = .done; default: break }
        } }
        """,
    ])
    func maybeProperty(function: String) {
        #expect(Self.transitions(of: function) == ["idle>done"])
    }

    @Test("a kept value is that of the parameter or copy that is assigned to", arguments: [
        ("func go(_ phase: inout Phase) {", "}"),
        ("func go() { var phase = self.phase;", "; self.phase = phase }"),
    ])
    func keptOutsideProperty(start: String, end: String) {
        let body = "switch phase { case .idle: phase = ready ? .loading : phase; phase = .done; default: break }"
        let machine = StateMachineExtractor.extract(from: """
        final class Job {
            enum Phase { case idle, loading, done }
            var phase: Phase = .idle
            \(start) \(body)\(end)
        }
        """).first
        let arrows = machine?.transitions.map { "\($0.from)>\($0.toState)" }
        #expect(arrows == ["idle>loading", "loading>done", "idle>done"])
    }

    @Test("a value kept where an outer case rules it out isn't in that case")
    func keptInNestedCases() {
        let body = """
        phase = switch phase {
        case .idle: .loading
        case .paused: switch phase { case .paused: .failed; case .idle: phase; default: .loading }
        default: phase
        }
        phase = .done
        """
        #expect(!Self.arrowsWhenIdle(body).contains("idle>done"))
    }

    @Test("a value kept in a case of a switch is only in that case", arguments: [
        ("case .idle:", ["idle>loading", "loading>done"]),
        ("case .idle, .paused:", ["idle>loading", "loading>done", "paused>done"]),
    ])
    func keptInCase(label: String, expected: [String]) {
        #expect(Self.arrows("""
        switch phase {
        \(label)
            phase = switch phase { case .idle: .loading; case .loading, .paused, .done, .failed: phase }
            phase = .done
        default: break
        }
        """) == Set(expected))
    }

    @Test("each clause of an #if is read", arguments: [
        "phase = switch ready {\ncase true: .loading\n#if DEBUG\n"
            + "case false: .paused\n#else\ncase false: .done\n#endif\n}",
        "phase = if ready { .loading } else {\n#if DEBUG\n.paused\n#else\n.done\n#endif\n}",
    ])
    func compiledConditionally(body: String) {
        #expect(Self.arrowsWhenIdle(body) == ["idle>loading", "idle>paused", "idle>done"])
    }

    @Test("a value in default has no known start, and is in the note")
    func omitted() {
        let candidate = StateMachineExtractor.candidates(in: """
        final class Job {
            enum Phase { case idle, loading, failed }
            var phase: Phase = .idle
            func load() { phase = switch phase { case .idle: .loading; default: .failed } }
        }
        """).first
        #expect(candidate?.transitions.map(\.toState) == ["loading"])
        #expect(candidate?.omittedTransitions.map(\.toState) == ["failed"])
    }

    @Test("what is assigned once self is gone has no known start, and is in the note")
    func omittedWithoutSelf() {
        let candidate = StateMachineExtractor.candidates(in: """
        final class Job {
            enum Phase { case idle, loading, failed }
            var phase: Phase = .idle
            func load() { run { [weak self] in switch self?.phase {
                case .none: self?.phase = .failed
                case .idle: self?.phase = .loading
                default: break
            } } }
        }
        """).first
        #expect(candidate?.transitions.map(\.toState) == ["loading"])
        #expect(candidate?.omittedTransitions.map(\.toState) == ["failed"])
    }

    @Test("a value in a switch over the property starts from its case", arguments: [
        ("phase = switch phase { case .idle: .loading; default: .failed }", ["idle>loading"]),
        ("self.phase = switch self.phase { case .idle, .paused: .loading; default: phase }",
         ["idle>loading", "paused>loading"]),
        ("phase = switch phase { case .idle: ready ? .loading : .paused; default: phase }",
         ["idle>loading", "idle>paused"]),
        ("phase = switch phase { case .idle: if ready { .loading } else { .paused }; default: phase }",
         ["idle>loading", "idle>paused"]),
        ("phase = switch (ready) { case true: .loading; case false: .paused }", ["*>loading", "*>paused"]),
    ])
    func switchOverProperty(body: String, expected: [String]) {
        #expect(Self.arrows(body) == Set(expected))
    }

    @Test("a case is read only where it is the whole value", arguments: [
        "phase = .done == last ? next() : other()", "phase = ready ? make(.done) : next()",
        "phase = ready ? last ?? .done : next()", "phase = if check(.done) { next() } else { other() }",
        "phase = switch last { case .done: next(); default: other() }", "other.phase = ready ? .done : .paused",
        "other?.phase = .done",
    ])
    func notAssigned(body: String) {
        #expect(Self.arrows(body).isEmpty)
    }

    @Test("try, await and parentheses can be around a value", arguments: [
        "phase = try await check() ? .loading : .paused", "phase = (try await check()) ? (.loading) : (.paused)",
        "phase = try (ready ? .loading : .paused)", "phase = await (ready ? .loading : .paused)",
        "try phase = ready ? .loading : .paused",
    ])
    func wrapped(body: String) {
        #expect(Self.arrowsWhenIdle(body) == ["idle>loading", "idle>paused"])
    }

    @Test("a weak self is self, also in a switch over it", arguments: [
        "Task { [weak self] in self?.phase = .loading }", "Task { [weak self] in self!.phase = .loading }",
        "Task { [weak self] in switch self?.phase { case .idle: self?.phase = .loading; default: break } }",
        "Task { [weak self] in switch self?.phase { case .none, .idle: self?.phase = .loading; default: break } }",
        "Task { [weak self] in switch self?.phase { case .idle?: self?.phase = .loading; default: break } }",
    ])
    func weakSelf(body: String) {
        #expect(Self.arrowsWhenIdle(body) == ["idle>loading"])
        #expect(Self.arrows(body) == [body.contains("switch") ? "idle>loading" : "*>loading"])
    }

    @Test("a local variable with the property's name isn't the property")
    func localVariable() {
        #expect(Self.arrows("var phase: Phase; phase = ready ? .done : .paused; print(phase)").isEmpty)
    }

    @Test("the enum and the property can be in other files", arguments: [
        "phase = ready ? .running : next()", "phase = ready ? next() : .running", "self?.phase = .running",
        "phase = if ready { .running } else { phase }",
    ])
    func otherFiles(assignment: String) throws {
        typealias Sample = StateMachineProjectSample
        let summaries = try Sample.summaries(of: [
            "A.swift": Sample.phase, "B.swift": "class Job { \(Sample.property) }",
            "C.swift": "extension Job { func go() { switch phase { case .idle: \(assignment); default: break } } }",
        ])
        #expect(summaries == ["Job.Phase high: [idle] running done; idle-running"])
    }
}
