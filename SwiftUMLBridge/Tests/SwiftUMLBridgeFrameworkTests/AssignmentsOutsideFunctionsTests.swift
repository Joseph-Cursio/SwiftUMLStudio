import Foundation
@testable import SwiftUMLBridgeFramework
import Testing

/// Assignments in code of a type that isn't in a `func` (#308). The rules that matter to a reader of a
/// diagram are in `Specs/Features/state/detection.feature`.
@Suite("Assignments outside functions")
struct AssignmentsOutsideFunctionsTests {
    /// The transitions of `Job`, as `idle>running body`. `*` is an unknown state.
    private static func arrows(_ members: String, property: String = "var phase: Phase = .idle") -> [String] {
        let source = """
        enum Phase { case idle, running, done }
        class Job {
            \(property)
            \(members)
        }
        """
        let transitions = StateMachineExtractor.extract(from: source).first?.transitions ?? []
        return transitions.map { "\($0.from)>\($0.toState) \($0.trigger ?? "-")" }
    }

    private static let start = "switch phase { case .idle: phase = .running; default: break }"

    @Test("each kind of member is a trigger", arguments: [
        ("var next: Int { \(start); return 1 }", "next"),
        ("var next: Int { get { \(start); return 1 } }", "next"),
        ("var next = 0 { willSet { \(start) } }", "next"),
        ("lazy var next: () -> Void = { [weak self] in switch self?.phase { case .idle: self?.phase = .running; "
            + "default: break } }", "next"),
        ("var `default`: Int { \(start); return 1 }", "`default`"),
        ("deinit { \(start) }", "deinit"),
        ("subscript(index: Int) -> Int { \(start); return index }", "subscript"),
        ("init() { run { \(start) } }", "init"),
        // The innermost function counts, and a variable of a function has no name to show.
        ("var next: Int { func go() { \(start) }; go(); return 1 }", "go"),
        ("init() { func go() { \(start) }; go() }", "go"),
        ("func go() { let next = { \(start) }; next() }", "go"),
        ("func go() { var next: Int { \(start); return 1 } }", "go"),
        ("init() { var next: Int { \(start); return 1 }; print(next) }", "init"),
        ("var `next`: Int { \(start); return 1 }", "next"),
        ("lazy var (first,\n    second) = ({ \(start) }, 1)", "(first, second)"),
        ("#if DEBUG\nvar next: Int { \(start); return 1 }\n#endif", "next"),
    ])
    func triggers(member: String, trigger: String) {
        #expect(Self.arrows(member) == ["idle>running \(trigger)"])
    }

    @Test("a member after another has its own trigger")
    func triggerEnds() {
        let members = "var one: Int { phase = .running; return 1 }; init() {}; subscript(index: Int) -> Int { index }"
            + "; deinit {}; func two() { phase = .done }; var three = 0 { didSet { phase = .idle } }"
        #expect(Self.arrows(members) == ["*>running one", "*>done two", "*>idle three"])
    }

    @Test("an observer of the property itself can change it")
    func ownObserver() {
        let property = "var phase: Phase = .idle "
            + "{ didSet { switch phase { case .done: phase = .idle; default: break } } }"
        #expect(Self.arrows("", property: property) == ["done>idle phase"])
    }

    @Test("an initializer only sets the first state", arguments: [
        "init() { phase = .running }",
        "init(isOn: Bool) { if isOn { self.phase = .running } }",
        "var next: Int { @storageRestrictions(initializes: raw) init(newValue) { phase = .running } get { 1 } }",
        "convenience init(isOn: Bool) { self.init(); switch phase { case .idle: phase = .running; default: break } }",
    ])
    func initializer(member: String) {
        #expect(Self.arrows(member).isEmpty)
    }

    @Test("a closure in an initializer starts from what that set")
    func closureInInitializer() {
        let member = "init() { switch phase { "
            + "case .idle: phase = .running; run { self.phase = .done }; default: break } }"
        #expect(Self.arrows(member) == ["running>done init"])
    }

    @Test("a function that works out what an initializer sets makes no transition", arguments: [
        "let phase: Phase", "var phase: Phase", "var phase: Phase = .idle",
    ])
    func helperInInitializer(property: String) {
        let member = "init() { var phase: Phase?; func add() { if phase == nil { phase = .running } }; add(); "
            + "self.phase = phase ?? .idle }"
        #expect(Self.arrows(member, property: property).isEmpty)
    }

    @Test("a type inside an initializer has code of its own")
    func typeInInitializer() {
        let member = "init() { class Inner { var phase: Phase = .idle; deinit { phase = .done } } }"
        #expect(Self.arrows(member) == ["*>done deinit"])
    }

    @Test("a state known in one accessor isn't known in the next")
    func accessors() {
        let member = "var isOn: Bool { get { switch phase { case .idle: return false; default: return true } } "
            + "set { phase = newValue ? .running : .idle } }"
        #expect(Self.arrows(member) == ["*>running isOn", "*>idle isOn"])
    }

    @Test("a variable with the property's name isn't the property", arguments: [
        "var next: Int { var phase = Phase.idle; phase = .running; print(phase); return 1 }",
        "var next: Int { get { 1 } set(phase) { switch phase { case .idle: self.phase = .running; default: break } } }",
        "subscript(phase: Phase) -> Int { switch phase { case .idle: self.phase = .running; default: break }; "
            + "return 1 }",
    ])
    func variable(member: String) {
        #expect(!Self.arrows(member).contains { $0.hasPrefix("idle>") })
    }

    /// The value that a setter or observer is given has a name that isn't written.
    @Test("newValue and oldValue aren't properties with those names", arguments: [
        ("newValue", "var next: Int { get { 1 } set { START } }"),
        ("newValue", "var next = 1 { willSet { START } }"),
        ("oldValue", "var next = 1 { didSet { START } }"),
    ])
    func impliedName(name: String, member: String) {
        let code = "switch \(name) { case .idle: self.\(name) = .running; default: break }"
        let filled = member.replacingOccurrences(of: "START", with: code)
        #expect(Self.arrows(filled, property: "var \(name): Phase = .idle") == ["*>running next"])
    }

    private static let localCode: [String] = [
        "let phase: Phase; if isOn { phase = .running } else { phase = .done }; return show(phase)",
        "var phase: Phase = .idle; if isOn { phase = .running }; return phase.title",
        "var phase = Phase.idle; if isOn { phase = .running }; return phase",
        "var phase = phase; if isOn { phase = .running }; return show(phase)",
        "var phase = Filter.all; if isOn { phase = .some }; return phase",
        "var phase = Phase.idle; switch phase { case .idle: phase = .running; default: break }; return phase",
        "var phase = Phase.idle; phase = .running; self.last = phase; return phase",
        "#if DEBUG\nlet phase: Phase; if isOn { phase = .running } else { phase = .done }; return show(phase)\n#endif",
        "#if DEBUG\nvar (phase, last) = (Phase.idle, 1)\n#else\nvar phase = Phase.done\n#endif\n"
            + "phase = .running; return phase",
        "#if A\n#if B\nvar phase = Phase.idle\n#endif\nphase = .running\n#endif\nreturn show(phase)",
        // Another `phase` is handed on.
        "work { var phase = item.phase; phase = .done; return phase.title }; on { _, phase in self.phase = phase }",
        "self.phase = take { var phase = Phase.idle; phase = .running; return phase }; return 1",
        "var phase = Phase.idle; func next() { phase = .running }; next(); return phase",
    ]
    private static let places: [String] = [
        "var next: Int { CODE }", "var next: Int { get { CODE } set {} }", "var next = 1 { didSet { CODE } }",
        "subscript(index: Int) -> Int { CODE }", "deinit { CODE }", "init() { run { CODE } }",
        "init() { CODE }", "var next: Int = { CODE }()", "lazy var next = { CODE }",
    ]
    private static let properties: [String] = [
        "", "var phase: Phase = .idle", "let phase: Phase", "var phase: String", "var phase: Color = .red",
        "var phase: Phase { .idle }",
    ]

    /// Such code mostly works out a value to show or return.
    @Test("a variable that isn't handed on to the property isn't the property", arguments: localCode, places)
    func onlyLocal(code: String, place: String) {
        for property in Self.properties {
            let source = """
            enum Phase { case idle, running, done }
            enum Filter { case all, some }
            class Job { \(property); \(place.replacingOccurrences(of: "CODE", with: code)) }
            """
            #expect(StateMachineExtractor.extract(from: source).isEmpty, "\(property)")
        }
    }

    @Test("a variable that is handed on to the property is", arguments: [
        "var phase = phase; phase = .running; self.phase = phase",
        "let phase: Phase; phase = .running; self.phase = phase",
        "var phase = phase; phase = .running; self.phase = isOn ? phase : .running",
        "var phase = phase; phase = .running; self.phase = same(phase)",
        "var phase = phase; phase = .running; self.phase = if isOn { phase } else { .running }",
        "var phase = phase; phase = .running; self.phase = switch isOn { case true: phase; case false: .running }",
        "#if DEBUG\nvar phase = phase\n#endif\nphase = .running; self.phase = phase",
        // The property is handed in.
        "update(&phase) { phase in phase = .running }",
        // This one is the property, as the variable is only in the other clause.
        "#if DEBUG\nlet phase = 1\nshow(phase)\n#else\nphase = .running\n#endif",
        "work {\n#if DEBUG\nlet phase = 1\nshow(phase)\n#endif\n}; phase = .running",
    ])
    func handedOn(code: String) {
        #expect(Self.arrows("var next: Int { run { \(code) }; return 1 }") == ["*>running next"])
    }

    @Test("a switch over a variable says something of the property only if it is a copy", arguments: [
        ("let phase = item.phase", false), ("let phase: Phase = .idle", false), ("var phase = Phase.idle", false),
        ("guard let phase = last else { return }", false),
        ("let phase = phase", true), ("let phase = self.phase", true), ("guard let phase else { return }", true),
        ("guard let phase = self?.phase else { return }", true),
    ])
    func switchOverVariable(variable: String, isCopy: Bool) {
        let code = "\(variable); switch phase { case .idle: run { self.phase = .running }; default: break }"
        #expect(Self.arrows("var next: Int { run { \(code) }; return 1 }") == ["\(isCopy ? "idle" : "*")>running next"])
        // What is told of a switch in a function stays as it was.
        #expect(Self.arrows("func next() { \(code) }") == ["idle>running next"])
    }

    /// Only so many names are looked up for one member.
    @Test("a member with very many variables gives no machine of a variable", arguments: [100, 250])
    func manyVariables(count: Int) {
        let line = "run { var phase = Phase.idle; phase = .running; print(phase.hashValue) }\n"
        #expect(Self.arrows("var next: Int { \(String(repeating: line, count: count)) return 1 }").isEmpty)
        let inFunction = "run { var phase = Phase.idle; phase = .running; finish(phase) }\n"
        let each = "each { phase in switch phase { case .done: self.phase = .idle; default: break } }"
        let arrows = Self.arrows("func go() { \(String(repeating: inFunction, count: count)) \(each) }")
        #expect(arrows == ["*>running go", "*>idle go"])
    }

    @Test("a variable elsewhere in the member doesn't hide the property", arguments: [
        "let phase: String = item.phase", "let phase = MoonPhase.full", "let phase = item.phase", "let phase: Filter",
    ])
    func variableElsewhere(variable: String) {
        let source = """
        struct Job {
            enum Phase { case one, two }
            var phase: Job.Phase = .one
            var body: some View { ForEach(items) { item in \(variable); show(phase) }; Button("") { phase = .two } }
        }
        struct Other { enum Phase { case big, small } }
        """
        let machines = StateMachineExtractor.extract(from: source)
        #expect(machines.map(\.identifier) == ["Job.Phase"])
        #expect(machines.first?.states.map(\.name) == ["one", "two"])
    }

    @Test("`self.phase` is the property beside a variable with its name", arguments: [
        "let phase = phase", "let phase: Int = 1", "let phase: String", "var phase = Other.one",
    ])
    func besideVariable(variable: String) {
        let member = "enum Other { case one }; "
            + "var next: Int { \(variable); run { self.phase = Phase.running }; return 1 }"
        #expect(Self.arrows(member) == ["*>running next"])
    }

    @Test("code of a type inside a member belongs to that type")
    func nestedType() {
        let member = "var next: Int { class Inner { var phase = 0; var last: Int { phase = 1; return 1 } }; return 1 }"
        #expect(Self.arrows(member).isEmpty)
    }

    @Test("a diagram has parentheses only after a trigger that is called", arguments: [
        ("var body: Int { \(start); return 1 }", "body"),
        ("subscript(index: Int) -> Int { \(start); return index }", "subscript"),
        ("deinit { \(start) }", "deinit"),
        ("init() { run { \(start) } }", "init()"),
        ("func go() { \(start) }", "go()"),
    ])
    func label(member: String, label: String) throws {
        let source = "enum Phase { case idle, running }; class Job { var phase: Phase = .idle; \(member) }"
        let machine = try #require(StateMachineExtractor.extract(from: source).first)
        for format in [DiagramFormat.mermaid, .plantuml] {
            var configuration = Configuration.default
            configuration.format = format
            let lines = StateScript(model: machine, configuration: configuration).text.split(separator: "\n")
            #expect(lines.contains("idle --> running : \(label)"))
        }
    }

    @Test("a note names a function and a property in its own way")
    func note() throws {
        let source = """
        enum Phase { case idle, running }
        class Job {
            var phase: Phase = .idle
            var next: Int { phase = .idle; return 1 }
            init() { run { self.phase = .running } }
            func reset() { phase = .idle }
            func step() { \(Self.start) }
        }
        """
        let machine = try #require(StateMachineExtractor.extract(from: source).first)
        #expect(machine.notes.contains { $0.contains("to idle in next, to running in init(), to idle in reset()") })
    }
}
