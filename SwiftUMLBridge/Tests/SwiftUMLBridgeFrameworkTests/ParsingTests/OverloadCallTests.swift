import Foundation
@testable import SwiftUMLBridgeFramework
import Testing

/// Which overload a call is followed into (#304). Each expectation is what the compiled code runs.
struct OverloadCallTests {
    /// The methods that `call`, in a member of a type with `overloads`, is followed into. Each of
    /// `overloads` is a parameter list, and is named by its place.
    private static func followed(
        _ call: String,
        _ overloads: [String],
        beside declarations: String = "",
        caller: String = "func start()"
    ) -> [Int] {
        let methods = overloads.enumerated().map { place, written in
            let keyword = ["static ", "class "].first { written.hasPrefix($0) } ?? ""
            return "    \(keyword)func load(\(written.dropFirst(keyword.count))) { reached\(place)() }"
        }
        let source = """
        \(declarations)
        struct Service {
            \(caller) { \(call) }
        \(methods.joined(separator: "\n"))
        }
        """
        let extracted = CallGraphExtractor.extract(from: source)
        guard let start = extracted.bodies.first(where: { $0.method == "start" }) else { return [] }
        let graph = CallGraph(
            edges: extracted.edges,
            bodies: extracted.bodies,
            closureless: ProjectTypeNames.closureless(in: [extracted.typeNames])
        )
        let called = Set(graph.traverse(from: start, maxDepth: 3).map(\.calleeMethod))
        return overloads.indices.filter { called.contains("reached\($0)") }
    }

    @Test("a trailing closure goes to the overload that can take one there", arguments: [
        ("_ done: () -> Void", "_ count: Int"),
        ("_ done: @escaping @Sendable () -> Void", "_ count: Int.Type"),
        ("_ done: (() -> Void)? = nil", "_ count: Int"),
        ("_ done: (() -> Void)!", "_ size: (Int, Int)"),
        ("_ done: Optional<() -> Void>", "_ counts: [Int]"),
        ("done: () -> Void", "count: Int"),
        ("_ count: Int = 0, then done: () -> Void", "_ count: Int"),
        ("_ counts: Int..., done: () -> Void", "_ counts: Int..."),
        ("_ done: () -> Void...", "_ count: Int"),
        ("_ done: () -> Void", "_ service: Service"),
        ("_ done: () -> Void", "_ service: (any Hashable, [String: Int])"),
        ("_ done: () -> Void", "_ count: Swift.Int?"),
        ("_ done: () -> Void", "_ count: Int!"),
        ("_ done: () -> Void", "_ count: Optional<Int>"),
        ("_ done: Swift.Optional<() -> Void>", "_ counts: Set<Int>"),
        ("_ done: @autoclosure () -> () -> Void", "_ count: Int"),
        ("_ done: () -> Bool, _ count: Int = 1", "_ done: @autoclosure () -> Bool"),
        ("_ done: () -> Void", ""),
    ])
    func trailingClosure(called: String, other: String) {
        #expect(Self.followed("load { }", [called, other]) == [0])
        #expect(Self.followed("self.load { }", [other, called]) == [1])
    }

    @Test("what is in the parentheses tells which overload a trailing closure goes with", arguments: [
        ("load(1) { }", 0), ("load { }", 1), ("load() { }", 1), ("load(on: 1) { }", 2)
    ])
    func argumentsBeforeTrailingClosure(call: String, reached: Int) {
        let overloads = ["_ count: Int, then: () -> Void", "_ done: () -> Void", "on: Int, _ done: () -> Void"]
        #expect(Self.followed(call, overloads) == [reached])
    }

    @Test("the labels of the other trailing closures tell too", arguments: [
        ("load { }", 0), ("load { } end: { }", 1), ("load { } _: { }", 2)
    ])
    func labeledTrailingClosures(call: String, reached: Int) {
        let overloads = [
            "start: () -> Void", "start: () -> Void, end: () -> Void", "_ first: () -> Void, _ second: () -> Void"
        ]
        #expect(Self.followed(call, overloads) == [reached])
    }

    @Test("each closure can go to a variadic parameter", arguments: [
        "load { }", "load({ }) { }", "load({ }, { }) { }", "load { } _: { }", "load({ }) { } _: { }",
    ])
    func variadicClosures(call: String) {
        #expect(Self.followed(call, ["_ done: (() -> Void)...", "_ count: Int"]) == [0])
        #expect(Self.followed(call + " end: { }", ["_ done: (() -> Void)..., end: () -> Void", "_ count: Int"]) == [0])
    }

    @Test("a typealias is the type that it stands for, also through another typealias")
    func typealiases() {
        let declarations = "typealias Handler = (Int) -> Void\nenum API { typealias Done = Handler? }\n"
            + "typealias Count = Int\ntypealias Size = Count"
        for type in ["Handler", "API.Done", "@escaping Handler"] {
            #expect(Self.followed("load { _ in }", ["_ size: Size", "_ done: \(type)"], beside: declarations) == [1])
        }
    }

    @Test("types that the sources declare or extend, and typealiases of them, can't take a closure", arguments: [
        ("any Store", "protocol Store {}"), ("Chart", "extension Kit.Chart {}"),
        ("Five", "typealias Five = Four\ntypealias Four = Three\ntypealias Three = Two\ntypealias Two = Int"),
    ])
    func declaredTypes(type: String, declarations: String) {
        #expect(Self.followed("load { }", ["_ done: () -> Void", "_ value: \(type)"], beside: declarations) == [0])
    }

    /// Swift calls the last of these, which a visible function type must not hide.
    @Test("an overload that may take the closure is followed beside one that has a function's type", arguments: [
        ("load { _, _ in .orderedSame }", "_ order: Comparator", ""),
        ("load { }", "_ value: Any", ""),
        ("load { }", "_ value: some Any", ""),
        ("load { }", "_ handler: Handler", "typealias Handler = Core.Handler"),
        ("load { }", "_ item: Item", "struct Item {}\nstruct Box<Item> {}"),
        ("load { }", "_ item: Item", "struct Item {}\nprotocol Holder { associatedtype Item }"),
        ("load { }", "_ handler: Handler", "enum API { struct Handler {} }\ntypealias Handler = () -> Void"),
        ("load { }", "_ handler: Handler", "enum API { typealias Handler = Int }\ntypealias Handler = () -> Void"),
        ("load { }", "_ item: Item", "typealias Item = Int\nprotocol Holder { associatedtype Item }"),
        ("load { }", "_ value: Value", "enum API { struct Value {} }"),
    ])
    func mayTakeClosure(call: String, overload: String, declarations: String) {
        #expect(Self.followed(call, ["_ done: (Int) -> Void", overload], beside: declarations) == [0, 1])
    }

    @Test("a parameter before the closure's can be left out, and take one")
    func defaultsBeforeClosure() {
        #expect(Self.followed("load { }", ["_ count: Int = 0, _ done: () -> Void = {}", "_ count: Int = 0"]) == [0])
    }

    /// Swift 6 rejects this.
    @Test("in Swift 5, a trailing closure can go to a parameter before those in the parentheses")
    func closureBeforeArguments() {
        #expect(Self.followed("load(count: 1) { }", ["_ done: () -> Void, count: Int = 0", ""]) == [0])
        // Also beside one that fits by its labels, as the types of the other arguments aren't compared.
        let overloads = ["_ done: () -> Void, on: Bool = true", "on: String, done: () -> Void"]
        #expect(Self.followed("load(on: true) { }", overloads) == [0, 1])
    }

    @Test("a parameter pack takes any number of arguments", arguments: ["load()", "load(1)", "load(1, \"a\")"])
    func parameterPack(call: String) {
        #expect(Self.followed(call, ["_ values: repeat each Value", "key: String"]) == [0])
    }

    @Test("a keyword is the same label with and without backticks", arguments: [
        ("load(default: 1)", "`default`: Int"), ("load(`in`: 1)", "in count: Int"), ("load(self: 1)", "`self` me: Int"),
        ("load(`key`: 1)", "key: Int"), ("load(in:)(1)", "`in` count: Int"),
        ("load { } else: { }", "_ done: () -> Void, `else` other: () -> Void"), ("load($key: 1)", "@Checked key: Int"),
    ])
    func keywordLabels(call: String, overload: String) {
        #expect(Self.followed(call, [overload, "other: Int"]) == [0])
    }

    @Test("calls in a type local to a method reach the overload that fits")
    func localType() throws {
        let source = """
            struct Service {
                func start() {
                    struct Job {
                        func go() { load { } }
                        func load(_ done: () -> Void) { reached() }
                        func load(_ count: Int) { missed() }
                    }
                    Job().go()
                }
            }
            """
        let extracted = CallGraphExtractor.extract(from: source)
        let start = try #require(extracted.bodies.first)
        let called = CallGraph(edges: extracted.edges, bodies: extracted.bodies, closureless: ["Int"])
            .traverse(from: start, maxDepth: 5)
            .map(\.calleeMethod)
        #expect(called.contains("reached"))
        #expect(!called.contains("missed"))
    }

    @Test("the types in the other files count in a diagram")
    func otherFiles() throws {
        let (root, paths) = try EntryFixture.written([
            ("Pkg/Service.swift", """
            struct Service {
                func start() { load { } }
                func load(_ done: Handler) { reached() }
                func load(_ item: Item) { missed() }
            }
            """),
            ("Pkg/Types.swift", "typealias Handler = () -> Void\nstruct Item {}"),
        ])
        defer { try? FileManager.default.removeItem(at: root) }
        let text = EntryFixture.sequence(paths, "Service", "start")
        #expect(text.contains("reached()"), "\(text)")
        #expect(!text.contains("missed()"), "\(text)")
    }

    /// Swift then calls another method, as a superclass's or one in a protocol's extension.
    @Test("a call that no overload fits is followed into none", arguments: [
        "load(1, 2)", "load(other: 1)", "load(1) { }", "load { } end: { }", "load { }", "Service().load(1, 2)",
    ])
    func noneFits(call: String) {
        #expect(Self.followed(call, ["", "_ key: String"]).isEmpty)
        #expect(Self.followed(call, ["_ key: String"]).isEmpty)
    }

    @Test("a method called by its full name is told by the labels in the name", arguments: [
        ("load(_:)(1)", 0), ("self.load(key:)(\"x\")", 1), ("load(_:then:)(1) { }", 2)
    ])
    func fullName(call: String, reached: Int) {
        let overloads = ["_ count: Int", "key: String", "_ count: Int, then: () -> Void"]
        #expect(Self.followed(call, overloads) == [reached])
    }

    /// `Service.load(self)` is a function that takes the arguments of an instance's `load`.
    @Test("an instance method that is called through its type is followed", arguments: [
        "Service.load(self)(key: \"x\")", "Self.load(self)(key: \"x\")", "(Service.load(self))(key: \"x\")",
        "let run = Service.load(self); run(\"x\")", "[\"x\"].forEach(Service.load(self))",
        "`Service`.load(self)(key: \"x\")",
    ])
    func throughType(call: String) {
        #expect(Self.followed(call, ["key: String"]) == [0])
    }

    @Test("an instance method that is called through an array's type is followed")
    func throughArrayType() throws {
        let source = """
            struct Service { func start() { let run = [Int].load([1]); run("x") } }
            extension Array { func load(key: String) { reached() } }
            """
        let extracted = CallGraphExtractor.extract(from: source)
        let start = try #require(extracted.bodies.first { $0.method == "start" })
        let called = CallGraph(edges: extracted.edges, bodies: extracted.bodies).traverse(from: start, maxDepth: 2)
        #expect(called.map(\.calleeMethod).contains("reached"))
    }

    /// The type needn't be written there.
    @Test("an instance method that a static method calls with a value is followed", arguments: [
        "load(one)(key: \"x\")", "(load(one))(key: \"x\")", "self.load(one)(key: \"x\")", "Self.load(one)(key: \"x\")",
        "let run = load(one); run(\"x\")", "[\"x\"].forEach(load(one))", "let make = { load(one) }; make()(\"x\")",
        "func inner() { load(one)(key: \"x\") }; inner()",
    ])
    func throughStaticMethod(call: String) {
        #expect(Self.followed(call, ["key: String"], caller: "static func start(_ one: Service)") == [0])
        #expect(Self.followed(call, ["key: String"], caller: "class func start(_ one: Service)") == [0])
    }

    @Test("a method of the value isn't called through the type", arguments: [
        "load(1)", "self.load(1)", "Service().load(1)", "self.load(1)(key: \"x\")", "Service.load(count: 1)",
        "Service.load(self, 1)",
    ])
    func notThroughType(call: String) {
        #expect(Self.followed(call, ["key: String"]).isEmpty)
    }

    @Test("what is passed after the value tells which overload is called through the type")
    func argumentsAfterValue() {
        let overloads = ["_ count: Int", "key: String", ""]
        #expect(Self.followed("Service.load(self)(key: \"x\")", overloads) == [1])
        #expect(Self.followed("Service.load(self)()", overloads) == [2])
        // Nothing tells which.
        #expect(Self.followed("let run = Service.load(self)", overloads) == [0, 1, 2])
        // A static method is called with the arguments themselves.
        #expect(Self.followed("Service.load(1)", ["static _ count: Int", "key: String"]) == [0])
        #expect(Self.followed("Service.load(1)", ["class _ count: Int", "key: String"]) == [0])
        // The first gives a function, which takes `key:` if it's the second. The value's type tells.
        let calledAtOnce = "Service.load(self)(key: \"x\")"
        #expect(Self.followed(calledAtOnce, ["static _ one: Any", "key: String", "static key: String"]) == [0, 1])
    }

    /// Each `load` gives a function.
    @Test("a call whose result is called at once reaches the overload that fits", arguments: [
        ("load(1)(2, 3)", ["_ count: Int", "key: String"]), ("self.load(1)(2)", ["_ count: Int", "key: String"]),
        ("load(count: 1)(2, 3)", ["count: Int", "key: String"]),
        ("load(1) { }(2)", ["_ count: Int, _ done: () -> Void", "_ count: Int"]),
    ])
    func resultCalled(call: String, overloads: [String]) {
        #expect(Self.followed(call, overloads) == [0])
    }
}
