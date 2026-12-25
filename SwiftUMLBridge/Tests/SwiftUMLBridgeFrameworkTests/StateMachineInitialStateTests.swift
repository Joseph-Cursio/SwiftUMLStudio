@testable import SwiftUMLBridgeFramework
import Testing

/// A machine starts as the case its property is declared with (#319).
@Suite("Where a state diagram starts")
struct StateMachineInitialStateTests {
    private static let states = "enum Phase { case idle, running, paused, done }; "
    private static let step = "func step() { switch phase { case .idle: phase = .done; default: break } }"

    private func initialStates(of machine: StateMachineModel?) -> [String]? {
        machine?.states.filter(\.isInitial).map(\.name)
    }

    @Test("the case a property is declared with is initial", arguments: [
        "var phase: Phase = .running",
        "var phase: Phase = Phase.running",
        "var phase: Phase = .`running`",
        "var phase = Phase.running",
        "@State private var phase: Phase = .running",
        "lazy var phase: Phase = .running",
        "var phase: Phase = .running { didSet { save() } }",
        // Another with its name says nothing of it.
        "var phase: Phase = .running; static var phase: Phase = .paused",
        "static var phase: Phase = .paused; var phase: Phase = .running",
        "var phase: Phase = .running; var text: String { var phase: Phase = .paused; return \"\" }",
    ])
    func declared(property: String) {
        let source = Self.states + "class Job { \(property); \(Self.step) }"
        #expect(initialStates(of: StateMachineExtractor.extract(from: source).first) == ["running"])
    }

    @Test("the first case is initial if the declaration names none", arguments: [
        "var phase: Phase",
        "var phase: Phase; init() { phase = .running }",
        "var phase: Phase = .standard",
        "var phase: Phase = saved()",
        "var phase: Phase = Defaults.running",
        "var phase: Phase = isNew ? .running : .paused",
        "var phase: Phase { get { load() } set { save(newValue) } }",
        // Which of the two has the value isn't known.
        """
        var one: Phase = .running; var two: Phase = .paused
        var phase: Phase { get { isOn ? one : two } set { if isOn { one = newValue } else { two = newValue } } }
        """,
        // The value may be that of `one`, which can't be read.
        """
        var one: Phase; var two: Phase = .paused; init() { one = .running }
        var phase: Phase { get { isOn ? two : one } set { one = newValue; if isOn { two = newValue } } }
        """,
        // The model's state isn't the type's own.
        """
        let model = Model(); var state: Phase = .paused
        var phase: Phase { get { model.state } set { model.state = newValue } }
        """,
    ])
    func undeclared(property: String) {
        let source = Self.states + "class Job { \(property); \(Self.step) }"
        #expect(initialStates(of: StateMachineExtractor.extract(from: source).first) == ["idle"])
    }

    @Test("a computed property starts as the one that stores its value", arguments: [
        "var _phase: Phase = .running; var phase: Phase { get { _phase } set { _phase = newValue } }",
        """
        var _phase: Phase = .running; var other: Phase = .paused
        var inner: Phase { get { lock.withLock { _phase } } set { _phase = newValue } }
        var phase: Phase { get { inner } set { inner = newValue } }
        """,
        // The getter only compares with it, itself or in another property.
        """
        var _phase: Phase = .running; var target: Phase = .paused; var isDone: Bool { _phase == target }
        var phase: Phase { get { isDone || _phase == target ? .done : _phase } set { _phase = newValue } }
        """,
        // The setter also keeps the value elsewhere.
        """
        var _phase: Phase = .running; var last: Phase = .paused
        var phase: Phase { get { _phase } set { _phase = newValue; last = newValue } }
        """,
        // The setter makes something else of it.
        """
        var _phase: Phase = .running; var isDone = false
        var phase: Phase { get { isDone ? .done : _phase } set { _phase = newValue; isDone = newValue == .done } }
        """,
        """
        var stored: Phase? = .running; var fallback: Phase = .paused
        var phase: Phase { get { stored ?? fallback } set { stored = newValue } }
        """,
        "var _phase: Phase = .running; var phase: Phase { get { _phase } _modify { yield &_phase } }",
        // `current` has `_state` in two ways, and `state` and `current` name each other.
        """
        var _state: Phase = .running; var state: Phase { get { _state } set { _state = newValue; phase = newValue } }
        var phase: Phase { get { isOn ? _state : state } set { _state = newValue; state = newValue } }
        """,
        // `state` only shows it.
        """
        var _state: Phase = .running; var state: Phase { _state }
        var phase: Phase { get { _state } set { _state = newValue } }
        """,
        """
        @Published var state: Phase = .running
        var phase: Phase { get { _state.value } set { _state.value = newValue } }
        """,
        """
        var _phase: Phase
        var phase: Phase = .running { init(value) { _phase = value } get { _phase } set { _phase = newValue } }
        """,
        // Only the instance's own says where it starts.
        """
        static var one: Phase = .paused; static var phase: Phase { get { one } set { one = newValue } }
        var two: Phase = .running; var phase: Phase { get { two } set { two = newValue } }
        """,
        // A local variable has the name of a property.
        """
        var _phase: Phase = .running; var result: Phase = .paused
        var phase: Phase { get { let result = _phase; return result } set { _phase = newValue } }
        """,
    ])
    func computed(properties: String) {
        let source = Self.states + "class Job { \(properties); \(Self.step) }"
        #expect(initialStates(of: StateMachineExtractor.extract(from: source).first) == ["running"])
    }

    /// Both clauses store it in `_phase`, but only one in `preview` too.
    @Test("each clause of an #if is read on its own", arguments: [("running", ["running"]), ("idle", ["idle"])])
    func clausesWithSharedStore(start: String, expected: [String]) {
        let plain = "var phase: Phase { get { _phase } set { _phase = newValue } }"
        let preview = """
            var phase: Phase {
                get { isOn ? preview : _phase }
                set { if isOn { preview = newValue } else { _phase = newValue } }
            }
            """
        for (first, second) in [(plain, preview), (preview, plain)] {
            let source = Self.states + """
                class Job {
                    var _phase: Phase = .\(start); var preview: Phase = .paused
                    #if DEBUG
                    \(first)
                    #else
                    \(second)
                    #endif
                    \(Self.step)
                }
                """
            #expect(initialStates(of: StateMachineExtractor.extract(from: source).first) == expected)
        }
    }

    @Test("the enum is one that is only known by its name", arguments: [
        "var phase: Phase = .running",
        // `Mode` has a case with the name of one of `Phase`.
        """
        var _phase: Phase = .running; var mode: Mode = .paused
        var phase: Phase { get { mode == .on ? .done : _phase } set { _phase = newValue; mode = .init(newValue) } }
        """,
    ])
    func uncertainEnum(properties: String) {
        let source = """
            #if DEBUG
            \(Self.states)
            #endif
            class Job { \(properties); \(Self.step) }
            """
        #expect(initialStates(of: StateMachineExtractor.extract(from: source).first) == ["running"])
    }

    @Test("a type in several files starts as the case that any of them has")
    func severalFiles() {
        let files = ["var phase: Phase", "var phase: Phase = .running"].map {
            StateMachineExtractor.candidates(in: Self.states + "class Job { \($0); \(Self.step) }")
        }
        let machines = StateMachineCandidate.models(of: files.flatMap(\.self))
        #expect(machines.map(initialStates) == [["running"]])
    }

    @Test("the start marker has an arrow to each initial state", arguments: [
        """
        #if DEBUG
        var phase: Phase = .paused
        #else
        var phase: Phase = .running
        #endif
        """,
        """
        var one: Phase = .paused; var two: Phase = .running
        #if DEBUG
        var phase: Phase { get { one } set { one = newValue } }
        #else
        var phase: Phase { get { two } set { two = newValue } }
        #endif
        """,
    ], [DiagramFormat.mermaid, .plantuml])
    func severalArrows(properties: String, format: DiagramFormat) throws {
        let machine = try #require(StateMachineExtractor.extract(from: Self.states + """
            class Job {
                \(properties)
                \(Self.step)
            }
            """).first)
        let text = StateScript(model: machine, configuration: Configuration(format: format)).text
        let arrows = text.split(separator: "\n").filter { $0.hasPrefix("[*]") }
        #expect(arrows == ["[*] --> running", "[*] --> paused"])
        // Every case has an arrow, so none is left out.
        #expect(machine.notes.isEmpty)
    }

    @Test("the first case is left out if neither a transition nor the start marker has it")
    func firstCaseNotDrawn() throws {
        let machine = try #require(StateMachineExtractor.extract(from: Self.states + """
            class Job {
                var phase: Phase = .running
                func stop() { switch phase { case .running: phase = .done; default: break } }
            }
            """).first)
        #expect(machine.notes == ["The diagram leaves out idle, paused, as none of its transitions uses them."])
        #expect(StateScript.transitionLines(model: machine) == [
            "[*] --> running", "running --> done : stop()", "done --> [*]",
        ])
    }
}
