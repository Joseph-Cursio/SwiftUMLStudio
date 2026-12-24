@testable import SwiftUMLBridgeFramework
import Testing

/// Which of several types with one name a name means, as Swift looks it up (#312).
@Suite("Declared types")
struct DeclaredTypesTests {
    /// The machines in `source`, each as `Host.Enum: first case, …`.
    private func machines(_ source: String) -> [String] {
        StateMachineExtractor.extract(from: source).map { machine in
            "\(machine.identifier): \(machine.states.map(\.name).joined(separator: ", "))"
        }
    }

    /// A property and the function that changes it.
    private static let machine = "var state: State = .one; func run() { state = .two }"

    @Test("the enum nearest around a property is its type", arguments: [
        "final class Job { enum State { case one, two }; \(machine) }",
        "final class Job { \(machine); enum State { case one, two } }",
        "enum Flow { enum State { case one, two }; final class Job { \(machine) } }",
        "enum Flow { enum State { case one, two }; enum Part { final class Job { \(machine) } } }",
        "final class Job { \(machine) }; extension Job { enum State { case one, two } }",
        "extension Job { enum State { case one, two } }; final class Job { \(machine) }",
        "struct Job<Value> { \(machine) }; extension Job<Int> { enum State { case one, two } }",
        "final class `Job` { enum `State` { case one, two }; \(machine) }",
        "let make = { enum State { case one, two }; final class Job { \(machine) } }",
        "let make = { final class Job { \(machine) }; enum State { case one, two } }",
    ])
    func nearest(source: String) {
        let others = "enum State { case other }; enum Another { enum State { case another } }"
        #expect(machines("\(others)\n\(source)") == ["Job.State: one, two"])
        #expect(machines("\(source)\n\(others)") == ["Job.State: one, two"])
    }

    @Test("a superclass's enum is found, nearer than one outside", arguments: [
        "class Base { enum State { case one, two } }; final class Job: Base { \(machine) }",
        "final class Job: Base { \(machine) }; class Base { enum State { case one, two } }",
        "class Root { enum State { case one, two } }; class Base: Root {}; final class Job: Base { \(machine) }",
        "class Root { enum State { case one, two } }; typealias Base = Root; final class Job: Base { \(machine) }",
        "extension Elsewhere { enum State { case one, two } }; final class Job: Elsewhere { \(machine) }",
        "enum Kit { class Base { enum State { case one, two } } }; final class Job: Kit.Base { \(machine) }",
        "class Base<Value> { enum State { case one, two } }; final class Job: Base<Int>, Sendable { \(machine) }",
        "class Base { enum State { case one, two } }; class Outer: Base { struct Job { \(machine) } }",
    ])
    func inherited(source: String) {
        #expect(machines("enum State { case other }\n\(source)") == ["Job.State: one, two"])
    }

    @Test("a typealias means the enum it is for", arguments: [
        "enum Phase { case one, two }; final class Job { typealias State = Phase; \(machine) }",
        "enum Phase { case one, two }; typealias State = Phase; final class Job { \(machine) }",
        "enum Flow { enum Phase { case one, two } }; typealias State = Flow.Phase; final class Job { \(machine) }",
        "enum Phase { case one, two }; typealias Middle = Phase; typealias State = Middle; class Job { \(machine) }",
        "enum Flow { class Job { \(machine) } }; typealias Task = Flow.Job\n"
            + "extension Task { enum Phase { case one, two }; typealias State = Phase }",
    ])
    func typealiased(source: String) {
        #expect(machines(source) == ["Job.Phase: one, two"])
    }

    @Test("a name that means something else is not the enum with that name", arguments: [
        "final class Job { struct State {}; \(machine) }",
        "final class Job { enum State { case one, two(Int) }; \(machine) }",
        "class Base { enum State { case one, two(Int) } }; final class Job: Base { \(machine) }",
        "final class Job { var state: Elsewhere.State = .one; func run() { state = .two } }",
    ])
    func somethingElse(source: String) {
        #expect(machines("enum State { case one, two }\n\(source)").isEmpty)
    }

    private static let notFoundSources: [String] = [
        "enum Flow { enum State { case one, two } }; final class Job { \(machine) }",
        "enum Flow { enum State { case one, two }; final class Job {} }; extension Flow.Job { static \(machine) }",
        "func make() { enum State { case one, two } }; final class Job { \(machine) }",
        "protocol Base { typealias State = Flow.State }; enum Flow { enum State { case one, two } }\n"
            + "struct Job: Base { \(machine) }",
        "protocol Base { associatedtype State = Flow.State }; enum Flow { enum State { case one, two } }\n"
            + "struct Job: Equatable, Base { \(machine) }",
        "enum Flow { enum State { case other } }; enum Task { enum State { case one, two } }\n"
            + "enum Last { enum State { case one(Int) } }; final class Job { \(machine) }",
        "enum Flow { enum State { case other } }; final class Job { \(machine) }\n"
            + "extension Task { enum State { case one, two } }",
        "extension Task { enum State { case other } }; final class Job { \(machine) }\n"
            + "enum Flow { enum State { case one, two } }",
    ]

    /// Protocols aren't searched, nor other files, so in each of these the file doesn't tell.
    @Test("a name that isn't found is the last enum in the file called so", arguments: notFoundSources)
    func notFound(source: String) {
        let machines = StateMachineExtractor.extract(from: source)
        #expect(machines.map(\.enumType) == ["State"])
        #expect(machines.first?.states.map(\.name) == ["one", "two"])
    }

    private static let spelledSources: [String] = [
        "class Base { enum State { case one, two } }; final class Job: Base & Sendable { \(machine) }",
        "protocol Kind {}; class Base { enum State { case one, two } }; final class Job: Kind & Base { \(machine) }",
        "class Outer { class Base { enum State { case one, two } } }\n"
            + "class Job: Outer.Base { class Outer {}; \(machine) }",
    ]

    @Test("a superclass or typealias is found however it is written", arguments: spelledSources)
    func spelled(source: String) {
        #expect(machines("\(source)\nenum Last { enum State { case other } }") == ["Job.State: one, two"])
    }

    @Test("a typealias of a type in another module isn't an enum with that type's name", arguments: [
        "enum Flow { enum State { case one, two } }", "enum State { case one, two }",
    ])
    func typealiasElsewhere(source: String) {
        for property in ["var state: Task = .three", "var state = Task.three"] {
            let job = "final class Job { \(property); func run() { state = .four } }"
            #expect(machines("typealias Task = Elsewhere.State; \(job)\n\(source)").isEmpty)
        }
    }

    @Test("a payload in any clause of an #if rules the enum out", arguments: [
        "#if DEBUG\nenum State { case one, two }\n#else\nenum State { case one, two(Int) }\n#endif",
        "#if DEBUG\nenum State { case one, two(Int) }\n#else\nenum State { case one, two }\n#endif",
    ])
    func payloadInOneClause(source: String) {
        #expect(machines("\(source)\nfinal class Job { \(Self.machine) }").isEmpty)
    }

    @Test("a type is itself however an extension names it", arguments: [
        ("enum Flow { final class Job { var state: State = .one } }", "Flow.Job"),
        ("enum Flow { final class Job<Value> { var state: State = .one } }", "Flow.Job<Int>"),
        ("enum Flow { final class Job { var state: State = .one } }; typealias Task = Flow.Job", "Task"),
        ("enum Flow {}; extension Flow { final class Job { var state: State = .one } }", "Flow.Job"),
        ("typealias Task = Flow.Job; enum Flow {}; extension Flow { class Job { var state: State = .one } }", "Task"),
    ])
    func extended(declaration: String, name: String) {
        let run = "extension \(name) { func run() { state = .two } }"
        #expect(machines("enum State { case one, two }; \(declaration)\n\(run)") == ["Job.State: one, two"])
        #expect(machines("\(run)\nenum State { case one, two }; \(declaration)") == ["Job.State: one, two"])
    }

    @Test("a property doesn't take its enum from another type with the same name")
    func hosts() {
        let login = "enum Login { final class Model { enum State { case one, two }; var state: State = .one } }"
        let player = "final class Model { struct Kind {}; var state: Kind = .zero; func run() { state = .two } }"
        #expect(machines("\(login)\n\(player)").isEmpty)
        #expect(machines("\(player)\n\(login)").isEmpty)
    }

    /// Until they have a machine each (#313), the last one's states are shown, as they were.
    @Test("types with one name and property are one machine with the last one's states")
    func sameHosts() throws {
        let source = """
        struct Login { struct Model { enum State { case one, two }; \(Self.machine) } }
        struct Player { struct Model {
            enum State { case on, off }
            var state: State = .on
            func flip() { switch state { case .on: state = .off; case .off: state = .on } }
        } }
        """
        #expect(machines(source) == ["Model.State: on, off"])
        let model = try #require(StateMachineExtractor.extract(from: source).first)
        #expect(model.confidence == .high && model.transitions.map(\.trigger) == ["flip", "flip"])
    }

    @Test("a static property in an extension leaves the type its name")
    func staticInExtension() {
        let job = "enum Flow { enum State { case one, two }; class Job { \(Self.machine) } }"
        let source = "\(job); extension Flow.Job { static var state: Flow.State { .one } }"
        #expect(machines(source) == ["Job.State: one, two"])
        let named = "\(job); typealias Tab = Flow.Job; extension Tab { static var state: Flow.State { .one } }"
        #expect(machines(named) == ["Job.State: one, two"])
    }

    @Test("a type is called as the extension with the property is written", arguments: [
        ("extension Flow.Job", "Flow.Job.State"),
        ("extension Job", "Job.State"),
        ("struct Job {}; extension Job", "Job.State"),
        ("enum Flow { struct Job {} }; extension Flow.Job", "Flow.Job.State"),
        ("struct Job {}; typealias Task = Job; extension Task", "Task.State"),
        ("extension [Int]", "Array.State"),
    ])
    func shownName(declaration: String, name: String) {
        let members = "enum State { case one, two }; static \(Self.machine)"
        #expect(machines("\(declaration) { \(members) }") == ["\(name): one, two"])
    }

    @Test("a case is read with any name of the property's enum, and only that enum's", arguments: [
        ("State.two", true),
        ("Job.State.two", true),
        ("Self.State.two", true),
        ("Alias.two", true),
        ("App.Job.State.two", true),
        ("type(of: self).State.two", true),
        ("(Job).State.two", true),
        ("Job<Int>.State.two", true),
        ("Other.State.two", false),
        ("Other.two", false),
        ("State.missing", false),
    ])
    func writtenCase(value: String, isRead: Bool) {
        let source = """
        enum Other { case two; enum State { case one, two } }
        final class Job {
            enum State { case one, two }
            typealias Alias = State
            var state: State = .one
            func run() { state = \(value) }
        }
        """
        #expect(machines(source).isEmpty == !isRead)
    }

    @Test("a type inferred from the first value can have the type around it", arguments: [
        ("Flow.State.one", ["Job.State: one, two"]),
        ("Flow.State.one.next", []),
        ("Flow.shared.one", []),
    ])
    func inferred(value: String, expected: [String]) {
        let source = """
        enum Flow { enum State { case one, two } }
        final class Job { var state = \(value); func run() { state = .two } }
        """
        #expect(machines(source) == expected)
    }

    @Test("an enum declared in each clause of an #if has the cases of all")
    func everyClause() {
        let source = """
        #if DEBUG
        enum State { case one, two, three }
        #else
        enum State { case one, two, four }
        #endif
        final class Job { \(Self.machine) }
        """
        #expect(machines(source) == ["Job.State: one, two, three, four"])
    }

    @Test("names that lead back to themselves mean nothing", arguments: [
        "typealias State = State; final class Job { \(machine) }",
        "typealias State = Next; typealias Next = State; final class Job { \(machine) }",
        "class Base: Job {}; class Job: Base { \(machine) }",
        "class Job: Job { \(machine) }",
        "class Job: Job.Base { class Base: Job {}; \(machine) }",
    ])
    func cycles(source: String) {
        #expect(machines(source).isEmpty)
    }

    @Test("two properties with one identifier come out in the order of the source")
    func order() {
        let properties = (0..<20).map { "var state\($0): State = .one; func run\($0)() { state\($0) = .two }" }
        let source = "enum State { case one, two }; final class Job { \(properties.joined(separator: "; ")) }"
        let triggers = StateMachineExtractor.extract(from: source).flatMap(\.transitions).map(\.trigger)
        #expect(triggers == (0..<20).map { "run\($0)" })
    }
}
