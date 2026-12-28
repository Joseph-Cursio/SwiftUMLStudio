@testable import SwiftUMLBridgeFramework
import Testing

/// Which assignments to a local variable are none to the property with its name (#311).
@Suite("Local variables")
struct LocalVariablesTests {
    /// The arrows, as `idle>done`, of a type whose property is `phase` and whose members are `members`.
    /// With `noted`, also those that the diagram leaves out with a note.
    private func arrows(_ members: String, before: String = "", noted: Bool = false) -> Set<String> {
        let source = """
        \(before)
        enum Phase { case idle, running, done }
        final class Job {
            var phase: Phase = .idle
            \(members)
        }
        """
        guard let machine = StateMachineExtractor.candidates(in: source).first else { return [] }
        let all = machine.transitions + (noted ? machine.omittedTransitions : [])
        return Set(all.map { "\($0.from)>\($0.toState)" })
    }

    @Test("a variable of any kind is left out when nothing is done with it", arguments: [
        "var phase = Phase.idle; phase = .done",
        "let phase: Phase; phase = .done",
        "var phase: Phase?; phase = .done",
        "var (phase, count) = next(); phase = .done",
        "var phase = Phase.idle; change { phase = .done }",
        "var phase = Phase.idle; func inner() { phase = .done }",
        "if var phase = saved { phase = .done }",
        "while var phase = next() { phase = .done }",
        "guard var phase = saved else { return }; phase = .done",
        "for var phase in all { phase = .done }",
        "switch event { case .change(var phase): phase = .done }",
        "var `phase` = Phase.idle; phase = .done",
        "var phase = self.phase; phase = .done; print(phase)",
        "let work = { var phase = Phase.idle; phase = .done; print(phase) }",
        "do { var phase = Phase.idle; phase = .done }; do { let phase = self.phase; print(phase) }",
    ])
    func variable(body: String) {
        #expect(arrows("func run() { \(body) }").isEmpty)
    }

    /// Each comes after `var phase = Phase.idle; phase = .done`.
    @Test("a use that plainly doesn't hand the value on leaves the variable out", arguments: [
        "print(phase)",
        "debugPrint(phase)",
        "print(phase, count, separator: separator, terminator: \"\")",
        "print(count, phase.title.count, phase?.title)",
        "print(\"now \\(phase)\")",
        "logger.info(\"now \\(phase.title, privacy: .public)\")",
        "text = \"now \\(phase)\"",
        "change { print(phase) }",
    ])
    func harmless(use: String) {
        let body = "var phase = Phase.idle; phase = .done; \(use)"
        #expect(arrows("func run() { \(body) }").isEmpty)
    }

    /// Each comes after `var phase = Phase.idle; phase = .done`.
    @Test("any other use keeps the transition", arguments: [
        "self.phase = phase",
        "self?.phase = phase",
        "self.phase = (phase)",
        "self.phase = phase ?? .idle",
        "self.phase = isReady ? phase : .idle",
        "self.phase = consume phase",
        "self.phase = if isReady { phase } else { .idle }",
        "self.phase = if phase == .done { .running } else { .idle }",
        "self.phase = switch phase { case .idle: .done; default: .idle }",
        "self.phase = phase == .done ? .running : .idle",
        "(self.phase, count) = (phase, 0)",
        "(phase, count) = (.idle, 0)",
        "current = phase",
        "let other = phase; self.phase = other",
        "var phase: Phase { get { self.phase } set { self.phase = newValue } }",
        "var phase: Phase = .idle { didSet { self.phase = phase == .done ? .idle : .done } }",
        "@Shared var phase: Phase",
        "isDone = phase == .done",
        "if let phase { self.phase = phase }",
        "if let other = Optional(phase) { self.phase = other }",
        "if case let other = phase { self.phase = other }",
        "for item in all { if item == phase { self.phase = item } }",
        "for item in all { if isReady && phase == item { self.phase = item } }",
        "if phase.commit(to: self) { return }",
        "if commit(phase) { return }",
        "defer { self.phase = phase }",
        "change { [phase] in self.phase = phase }",
        "change { if phase == .done { .running } else { .idle } }",
        "change { switch phase { case .idle: .running; default: .idle } }",
        "switch phase { case let other: self.phase = other }",
        "for item in all where item == phase { self.phase = item }",
        "set(phase)",
        "apply(phase, to: self)",
        "with(phase) { self.phase = $0 }",
        "self.phase = dump(phase)",
        "print(phase == .done)",
        "print(phase, to: &text)",
        "print(phase) { text in read(text) }",
        "completion(phase)",
        "subject.send(phase)",
        "Just(phase).assign(to: &$phase)",
        "phase.apply(to: self)",
        "[phase].forEach(set)",
        "phase.map { self.phase = $0 }",
        "pending += [phase]",
        "self.phase <- phase",
        "if self.phase <- phase { return }",
        "swap(&phase, &self.phase)",
        "return phase",
        "change { phase }",
        "#update(phase)",
        "phase",
    ])
    func handedOn(use: String) {
        let members = "func set(_ value: Phase) {}; func run(completion: (Phase) -> Void) {"
            + "var phase = Phase.idle; phase = .done; \(use) }"
        // Some of these assign the property a case too.
        #expect(arrows(members, noted: true).contains("*>done"))
    }

    /// Each comes after `var phase = Phase.idle; phase = .done`.
    @Test("a choice made by the value may be of the state to set", arguments: [
        "switch phase { case .done: set(.done); default: break }",
        "if phase == .done { set(.done) }",
        "if isReady { print(1) } else if !(phase == .idle) { set(.done) }",
        "if phase.isOver { set(.done) }",
        "guard phase == .done else { return }; set(.done)",
        "while phase == .done { set(.done) }",
        "if phase == .done { return .done }; return .idle",
        "guard let phase else { return }; set(.done)",
        "if let phase { print(phase); set(.done) }",
        "while let phase { print(phase); set(.done) }",
    ])
    func choice(use: String) {
        let members = "func set(_ value: Phase) {}\n"
            + "func run() -> Phase { var phase = Phase.idle; phase = .done; \(use) }"
        #expect(arrows(members) == ["*>done"])
    }

    @Test("an assignment before or after the variable's is told from its own", arguments: [
        "phase = .running; var phase = Phase.idle; phase = .done; print(phase)",
        "do { let phase = next(); print(phase) }; phase = .running\n"
            + "guard var phase = saved else { return }; phase = .done; print(phase)",
        "if var phase = saved { phase = .done; print(phase) } else { phase = .running }",
        "change { (phase: inout Phase) in phase = .running; do { let phase = next(); print(phase) } }",
    ])
    func several(body: String) {
        #expect(arrows("func run() { \(body) }") == ["*>running"])
    }

    @Test("print isn't Swift's if the file gives the name to something else", arguments: [
        "func print(_ value: Phase) { self.phase = value }; func run() {",
        "lazy var print = { (value: Phase) in self.phase = value }; func run() {",
        "func run(print: (Phase) -> Void) {",
        "func run(with print: (Phase) -> Void) {",
        "func run() { let work = { print in",
        "func run() { let print = { (value: Phase) in self.phase = value };",
    ])
    func otherPrint(start: String) {
        let close = start.contains("work") ? " }" : ""
        #expect(arrows("\(start) var phase = Phase.idle; phase = .done; print(phase) }\(close)") == ["*>done"])
    }

    @Test("an assignment to the property is one, whatever local names there are", arguments: [
        "func run() { phase = .done }",
        "func run(phase: Phase) { self.phase = .done }",
        "func run() { if let phase = saved { print(phase) }; phase = .done }",
        "func run() { if let phase = saved { print(phase) } else { phase = .done } }",
        "func run() { do { let phase = next(); print(phase) }; phase = .done }",
        "func run() { change { phase in print(phase) }; phase = .done }",
        "func other() { let phase = next(); print(phase) }; func run() { phase = .done }",
        "static func reduce(_ phase: inout Phase) { phase = .done }",
        "func run() { change { phase in phase = .done } }",
    ])
    func property(members: String) {
        #expect(arrows(members) == ["*>done"])
    }

    @Test("a switch over a name reads as one over the property", arguments: [
        "let phase = self.phase",
        "let phase = current()",
        "guard let phase = saved else { return }",
    ])
    func switched(before: String) {
        let body = "\(before); switch phase { case .idle: self.phase = .done; default: break }"
        #expect(arrows("func run() { \(body) }") == ["idle>done"])
    }

    /// A lookup goes over the statements around, so one for each name would take the square of that.
    @Test("a function with many assignments in one list takes a time in proportion to them", arguments: [
        "",
        "var phase = Phase.idle",
        "var phase = Phase.idle\nvar item = 0; repeat { item += 1; if item > 1 { phase = .done } } while item < 2",
        "do { let phase = next(); print(phase) }",
    ])
    func manyStatements(first: String) {
        let body = first + "\n" + String(repeating: "print(count)\nphase = .done\n", count: 4_000)
        let start = ContinuousClock.now
        #expect(arrows("func run() { \(body) }").isEmpty == first.hasPrefix("var"))
        WallClockLimit.expect(ContinuousClock.now - start, under: .seconds(30))
    }

    @Test("many names to look up take a time in proportion to them", arguments: [
        ("func run() { switch phase { case .idle:\n", "phase = isReady ? .running : phase\n", "default: break } }"),
        ("func run(_ phase: Phase) {\n", "switch phase { case .idle: self.phase = .done; default: break }\n", "}"),
        ("func run() { change { phase in\n", "switch phase { case .idle: self.phase = .done; default: () }\n", "} }"),
    ])
    func manyLookups(first: String, line: String, last: String) {
        let start = ContinuousClock.now
        #expect(!arrows(first + String(repeating: line, count: 1_000) + last).isEmpty)
        WallClockLimit.expect(ContinuousClock.now - start, under: .seconds(30))
    }

    @Test("a function with many assignments in blocks of their own gives up, and leaves the diagram as it was")
    func manyBlocks() {
        let body = "var phase = Phase.idle\nif isReady { phase = .running }\n"
            + String(repeating: "if isReady { phase = .done }\n", count: 2_000)
        let start = ContinuousClock.now
        #expect(arrows("func run() { \(body) }") == ["*>running", "*>done"])
        WallClockLimit.expect(ContinuousClock.now - start, under: .seconds(30))
    }
}
