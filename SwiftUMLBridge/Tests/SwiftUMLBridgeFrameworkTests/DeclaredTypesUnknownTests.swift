@testable import SwiftUMLBridgeFramework
import Testing

/// Where a file doesn't say for certain what a name means, a property's enum is the last one in the file
/// with that name, as it was before names were looked up (#312). The enum that a lookup could mistake it for
/// is `other` in each.
@Suite("Declared types that a file doesn't tell")
struct DeclaredTypesUnknownTests {
    /// The machines in `source`, each as `Host.Enum: first case, …`.
    private func machines(_ source: String) -> [String] {
        StateMachineExtractor.extract(from: source).map { machine in
            "\(machine.identifier): \(machine.states.map(\.name).joined(separator: ", "))"
        }
    }

    private static let machine = "var state: State = .one; func run() { state = .two }"
    private static let property = "var state: State"
    private static let function = "func run() { state = .two }"
    private static let other = "enum State { case other }"
    private static let last = "enum Last { enum State { case one, two } }"

    private static let genericSources: [String] = [
        "class Job<State> { \(property) }; extension Job where State == Last.State { \(function) }",
        "class Job<State> { \(property) }; extension Job<Last.State> { \(function) }",
        "class Job<State> { \(property); func run() where State == Last.State { state = .two } }",
        "class Job<State> { \(property) }; enum First { \(other) }\n"
            + "extension Job where State == First.State { func read() {} }\n"
            + "extension Job where State == Last.State { func run() { state = Last.State.two } }",
        "class Job<Value> { typealias State = Value; \(property) }\n"
            + "extension Job where Value == Last.State { \(function) }",
        "struct Box<Value> { typealias State = Value }\n"
            + "struct Job { typealias State = Box<Last.State>.State; \(machine) }",
        "class Base<Value> { typealias State = Value }; class Job: Base<Last.State> { \(machine) }",
    ]

    private static let protocolSources: [String] = [
        "protocol Job { associatedtype State; \(property) { get set } }; extension Job { \(function) }",
        "protocol Job { associatedtype State = Empty; \(property) { get set } }; extension Job { \(function) }",
        "protocol Base { associatedtype State }; protocol Job: Base { \(property) { get set } }\n"
            + "extension Job { \(function) }",
        "extension Elsewhere { class Job { \(machine) } }",
    ]

    private static let typealiasSources: [String] = [
        "class Job { typealias State = Elsewhere.State; \(machine) }",
        "class Job { typealias State = App.Last.State; \(machine) }",
        "class Job { typealias State = Last.State?; \(machine) }",
        "class Job { typealias State = Array<Last.State>.Element; \(machine) }",
        "class Job { typealias State = Kind & Last.State; \(machine) }",
        "class Job { typealias State<Value> = Value; \(machine) }",
    ]

    private static let superclassSources: [String] = [
        "class Base { \(other) }; class Job: Elsewhere.Base { \(machine) }",
        "class Base { \(other) }; typealias Root = Elsewhere.Base; class Job: Root { \(machine) }",
        "class Base { \(other) }\n#if FAKE\nclass Middle: Base {}\n#else\nclass Middle: Elsewhere {}\n#endif\n"
            + "class Job: Middle { \(machine) }",
        "class Base { \(other) }\n#if FAKE\nclass Middle: Base {}\n#else\nclass Middle {}\n#endif\n"
            + "class Job: Middle { \(machine) }",
        "class Base { \(other) }; class Job: App.Base { \(machine) }; extension Job.State: Named {}",
        "#if FAKE\nclass Base { \(other) }\n#endif\nclass Job: Base { \(machine) }\nextension Job.State: Named {}",
        "class Base<Item> { \(other) }; typealias Root<Item> = Base<Item>; class Job: Root<Int> { \(machine) }\n"
            + "extension Job.State: Named {}",
    ]

    private static let conditionalSources: [String] = [
        "class Job {\n#if FAKE\ntypealias State = Fake\n#endif\n\(machine) }",
        "class Job {\n#if FAKE\nstruct State {}\n#endif\n\(machine) }",
        "class Job {\n#if FAKE\n\(other)\n#endif\n\(machine) }",
        "class Job {\n#if FAKE\nenum State { case one, two(Int) }\n#endif\n\(machine) }",
        "enum Mock { case one, two }; class Job {\n#if FAKE\ntypealias State = Mock\n#endif\n\(machine) }",
        "class Base {\n#if FAKE\nstruct State {}\n#endif\n}\nclass Job: Base { \(machine) }",
        "#if FAKE\nclass Job<State> {}\n#else\nclass Job { \(machine) }\n#endif",
        "#if FAKE\nclass Base { struct State {} }\n#else\nclass Base {}\n#endif\nclass Job: Base { \(machine) }",
        "enum Mock { case one, two }; class Job {\n#if FAKE\ntypealias State = Mock\n#else\n"
            + "typealias State = Last.State\n#endif\n\(machine) }",
    ]

    @Test(
        "the enum is the last with the name",
        arguments: genericSources + protocolSources + typealiasSources + superclassSources + conditionalSources
    )
    func unknown(source: String) {
        #expect(machines("\(Self.other)\n\(source)\n\(Self.last)") == ["Job.State: one, two"])
    }

    @Test("an extension of a type in a module or a generic type may see what the file doesn't tell", arguments: [
        "class Job { \(last) }; extension App.Job { static \(machine) }",
        "enum App<State> { struct Job {} }; \(last); extension App.Job where State == Last.State { static \(machine) }",
    ])
    func extended(source: String) {
        #expect(machines("\(Self.other)\n\(source)") == ["App.Job.State: one, two"])
    }

    /// None of these was a candidate before names were looked up.
    @Test("a name with others before it, or another name, isn't matched by its last part", arguments: [
        "class Job { var state: Elsewhere.State = .one; \(function) }",
        "class Job { var state = Elsewhere.State.one; \(function) }",
        "class Link { typealias State = Elsewhere.State }; class Job { var state: Link.State = .one; \(function) }",
        "typealias Task = Elsewhere.State; class Job { var state: Task = .one; \(function) }",
        "typealias Task = Elsewhere.State; class Job { var state = Task.one; \(function) }",
        "class Job { var state: State<Int> = .one; \(function) }",
        "typealias Of<State> = State; class Job { var state: Of<Last.State> = .one; \(function) }",
        "class Box<Value> { typealias State = Value }; extension Box where Value == Last.State {}\n"
            + "class Job { var state: Box<Last.State>.State = .one; \(function) }",
        "enum Theme {\n#if FAKE\nstruct State {}\n#endif\n}; class Job { var state: Theme.State = .one; \(function) }",
        "class Job<Value> { var state: Value }; extension Job where Value == Last.State { \(function) }",
        "class Job { var state: State? = State.one; \(function) }",
        "enum Theme { \(other); static let gap = 8.0 }; class Job { var state = Theme.State.gap; \(function) }",
        "class Job<State> { \(property) }; typealias Task = Job<Last.State>; extension Task { \(function) }",
        "enum Flow<State> { class Job { \(property) } }; extension Flow.Job where State == Last.State { \(function) }",
    ])
    func others(source: String) {
        #expect(machines("\(source)\n\(Self.last)").isEmpty)
    }

    @Test("a type inside the #if clause that declares the enum has it", arguments: [
        "#if FAKE\nenum Flow { enum State { case one, two }; class Job { \(machine) } }\n#endif",
        "#if FAKE\nenum State { case one, two }\n#if DEBUG\nclass Job { \(machine) }\n#endif\n#endif",
    ])
    func insideClause(source: String) {
        #expect(machines("\(source)\nenum Final { \(Self.other) }") == ["Job.State: one, two"])
    }

    private static let variableSources: [String] = [
        "class Job { \(machine); init() { let state: String } }",
        "class Job { \(machine); init() { let state = Last.State.other } }",
        "class Job { \(machine); var text: String { let state = Text.Job.state; return state } }",
        "class Job { \(machine); var text: String { let state: String; state = name; return state } }",
        "class Job { \(machine); lazy var text: String = { let state = Text.Job.state; return state }() }",
        "enum Flow { class Job { \(machine) } }\n"
            + "extension Flow.Job { var text: String { let state: Text = .init(self.state); return state.name } }",
    ]

    @Test("a variable inside an initializer or accessor isn't the property with its name", arguments: variableSources)
    func variable(source: String) {
        let file = "enum State { case one, two }; \(source); enum Last { \(Self.other) }"
        #expect(machines(file) == ["Job.State: one, two"])
    }

    @Test("a property with an unknown type may have the enum that an initializer's variable names", arguments: [
        "init() { let state: State = .one; self.state = state }",
        "init() { let state = State.one; self.state = state }",
    ])
    func aliasElsewhere(initializer: String) {
        let job = "class Job { var state: Alias; \(Self.function); \(initializer) }"
        #expect(machines("enum State { case one, two }; \(job)") == ["Job.State: one, two"])
    }

    /// Neither `make()` nor what is inherited says what the property's type is.
    @Test("a property without a readable type may have the enum that a variable elsewhere names", arguments: [
        "var state = make(); var text: String { let state: State = self.state; return state.name }",
        "lazy var state = { State.one }(); var next: State { let state: State; state = .one; return state }",
        "var state = make(); lazy var show = { let state: State = .one; print(state) }",
        "override init() { let state: State = .one; print(state); super.init() }",
        // What is written with the property goes first.
        "var state = State.start; init() { let state = Other.big; print(state) }",
    ])
    func variableElsewhere(members: String) {
        let types = "enum State { case one, two; static let start = State.one }; enum Other { case big, small }"
        #expect(machines("\(types); class Job: Base { \(members); \(Self.function) }") == ["Job.State: one, two"])
    }

    @Test("an enum that a variable's value names gives medium confidence")
    func inferredFromVariable() {
        let source = "enum State { case one, two }; class Job { var state = make(); "
            + "init() { let state = State.two; self.state = state }; "
            + "func go() { switch state { case .one: state = .two; case .two: state = .one } } }"
        #expect(StateMachineExtractor.extract(from: source).map(\.confidence) == [.medium])
    }

    @Test("one function that is in doubt doesn't change the enum of the others")
    func certainFirst() {
        let nested = "lazy var cancel = { let state = self.state; func reset() { self.state = .one }; reset() }"
        let upload = "class Upload { enum State { case one, two }; \(Self.machine); \(nested) }"
        #expect(machines("\(upload)\nclass Player { \(Self.other) }") == ["Upload.State: one, two"])
    }

    private static let scan = "var state = Scan.key\n"
        + "func go() { switch state { case .key: state = .value; case .value: state = .key } }"
    private static let optional = "var state: State?; func go() { if state == nil { state = .two } }"

    private static let nestedFunctionSources: [(String, [String])] = [
        // The variable is an optional, which isn't read.
        ("\(machine); init() { \(optional) }", ["Job.State: one, two"]),
        ("let state: State; init() { \(optional) }", []),
        ("var state: State = .one; var next: Int { \(optional); return 1 }", []),
        ("\(machine); init() { \(scan) }", ["Job.State: one, two"]),
        ("var state = 0; init() { \(scan) }", []),
        ("var state: Int; init() { \(scan) }", []),
        ("var state: Text; init() { \(scan) }", []),
        ("let state: State; init() { self.state = .one; func go() { self.state = .two } }", ["Job.State: one, two"]),
    ]

    /// A function in an initializer can mean the initializer's variable, which isn't a property (#308).
    @Test("a function inside an initializer or accessor can mean a variable of that", arguments: nestedFunctionSources)
    func nestedFunction(body: String, expected: [String]) {
        let types = "enum State { case one, two }; enum Scan { case key, value }; struct Text {}"
        #expect(machines("\(types)\nclass Job { \(body) }") == expected)
    }

    @Test("a static property that needn't have the same type leaves it as it was")
    func staticProperty() {
        let source = "class Job { \(Self.machine); static let state = Text.Job.state }"
        #expect(machines("\(Self.other)\n\(source)\n\(Self.last)") == ["Job.State: one, two"])
    }

    /// Before, the last `state` of a type called `Model` counted for all of them, and an `Int` is no enum.
    @Test("an enum in another file isn't guessed at where it wasn't before", arguments: ["Int", "State?"])
    func otherModel(type: String) {
        let source = "enum Login { class Model { \(Self.machine) } }\n"
            + "enum Player { enum State { case one, two }; class Model { var state: \(type) } }"
        #expect(machines(source).isEmpty)
    }
}
