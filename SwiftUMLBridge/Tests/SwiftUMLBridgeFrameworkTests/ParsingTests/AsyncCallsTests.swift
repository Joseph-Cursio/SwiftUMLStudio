import Foundation
@testable import SwiftUMLBridgeFramework
import Testing

/// Which calls of a sequence diagram are asynchronous (#338).
@Suite("Asynchronous calls")
struct AsyncCallsTests {
    /// The calls of `Order.place` whose body is `body`, in a type with `members`, as `name` or
    /// `name async`, in the order they are drawn in.
    private func calls(_ body: String, members: String = "") throws -> [String] {
        let source = """
        struct Order {
            func place(_ flag: Bool) async throws {
                \(body)
            }
            \(members)
        }
        """
        let extracted = CallGraphExtractor.extract(from: source)
        let entry = try #require(extracted.bodies.first { $0.method == "place" })
        return CallGraph(edges: extracted.edges, bodies: extracted.bodies)
            .traverse(from: entry, maxDepth: 1)
            .map { $0.isAsync ? "\($0.calleeMethod) async" : $0.calleeMethod }
    }

    @Test("await is applied to the call it is in front of, through what doesn't call", arguments: [
        "await load()", "try await load()", "await (load())", "await ((load()))", "await load().count",
        "await load().first.count", "await load()[0]", "await load()!", "await load()?.count", "await !load()",
        "await try? load()", "await unsafe load()", "try await unsafe load()", "await (load()).count",
        "await load() == 2", "await load() as? Int", "x = await load()", "return await load()",
        "await (load() + 1)", "if await load().isEmpty {}", "while await load()[0] {}",
    ])
    func awaited(body: String) throws {
        #expect(try calls(body) == ["load async"])
    }

    @Test("An async let waits for its value", arguments: [
        "async let x = load()", "async let x: Int = load()", "async let x = try load()",
        "async let x = await load()", "async let x = try await load()", "async let x = load().count",
        "async let x = (load())", "async let _ = load()", "async let x = 1, y = load()",
        "async let x = if flag { load() } else { 1 }",
        "async let x = if flag { 1 } else if !flag { load() } else { 2 }",
        "async let x = switch flag { case true: load()\ndefault: 1 }",
        "async let x = if flag { if !flag { load() } else { 1 } } else { 2 }",
    ])
    func asyncLet(body: String) throws {
        #expect(try calls(body) == ["load async"])
    }

    @Test("Each value of a tuple or collection is waited for", arguments: [
        "await (load(), save())", "await [load(), save()]", "await [1: load(), 2: save()]",
        "async let (x, y) = (load(), save())", "async let x = load(), y = save()",
    ])
    func severalValues(body: String) throws {
        #expect(try calls(body) == ["load async", "save async"])
    }

    @Test("These calls are synchronous", arguments: [
        "load()", "let x = load()", "for await x in load() {}", "Task { load() }", "await x.value + load()",
        "await isReady ? load() : nil", "let x = 1, y = load()",
    ])
    func synchronous(body: String) throws {
        #expect(try !calls(body).contains("load async"))
    }

    @Test("An instance is made synchronously, and the property read from it is waited for", arguments: [
        ("await Task { 1 }.value", "Task"), ("await Task.detached { 1 }.value", "detached"),
        ("await Task<Int, Never> { 1 }.value", "Task<Int, Never>"), ("await Counter().total", "Counter"),
        ("await Counter.init().total", "init"), ("await (Task { 1 }).value", "Task"),
        ("async let x = Task { 1 }.value", "Task"), ("await (Counter() as Counter).total", "Counter"),
        ("await [Counter()][0].total", "Counter"), ("await [1: Counter()][1]!.total", "Counter"),
        ("await Counter()[0]", "Counter"), ("await (Counter())!.total", "Counter"),
    ])
    func instances(body: String, name: String) throws {
        #expect(try calls(body) == [name])
    }

    @Test("An initializer and a method of Task can be asynchronous themselves")
    func awaitedInstance() throws {
        #expect(try calls("await Counter()") == ["Counter async"])
        #expect(try calls("await Task.yield()") == ["yield async"])
    }

    // MARK: - Declared async

    private static let declared = """
        func load() async -> Int { 1 }
            func save(_ value: Int) async {}
            func size() -> Int { 1 }
        """

    @Test("await also covers a call elsewhere in the expression, if its method is async", arguments: [
        "await save(load())", "await size() + load()", "await size() == load()", "x = await size() + load()",
        "try await size() + load()", "await flag ? load() : 0", "await \"\\(load())\"", "async let x = size() + load()",
        "async let x = max(size(), load())", "await run { [x = load()] in x }", "await items[load()]",
        "await #expect(load() == 1)", "unsafe await size() + load()", "async let x = if load() == 1 { 1 } else { 2 }",
    ])
    func covered(body: String) throws {
        let drawn = try calls(body, members: Self.declared)
        #expect(drawn.contains("load async"))
        #expect(!drawn.contains("load"))
    }

    @Test("A synchronous method in an argument stays synchronous")
    func synchronousArgument() throws {
        #expect(try calls("await save(size())", members: Self.declared) == ["size", "save async"])
    }

    @Test("A synchronous method of the type stays synchronous beside what is waited for", arguments: [
        "await (size(), load())", "await [size(), load()]", "await (size() + load())", "await size()[load()]",
        "async let (x, y) = (size(), load())", "async let x = size() + load()",
    ])
    func synchronousBeside(body: String) throws {
        #expect(try calls(body, members: Self.declared) == ["size", "load async"])
    }

    @Test("The property is waited for if the method that gives the value is synchronous")
    func propertyOfSynchronous() throws {
        #expect(try calls("await size().value", members: Self.declared) == ["size"])
        #expect(try calls("await load().value", members: Self.declared) == ["load async"])
    }

    /// As one isolated to another actor is, or one that an `async let` runs beside the rest.
    @Test("A call that is all there is to wait for is asynchronous, however it is declared", arguments: [
        "await size()", "await (size())", "await size()!", "await size() == 1", "async let x = size()",
    ])
    func onlyCall(body: String) throws {
        #expect(try calls(body, members: Self.declared) == ["size async"])
    }

    @Test("A call into another type can be asynchronous without being declared so")
    func otherActor() throws {
        let source = """
            struct Order { func place() async { await Store.items().count } }
            @MainActor enum Store { static func items() -> [Int] { [] } }
            """
        let extracted = CallGraphExtractor.extract(from: source)
        let entry = try #require(extracted.bodies.first { $0.method == "place" })
        let edges = CallGraph(edges: extracted.edges, bodies: extracted.bodies).traverse(from: entry, maxDepth: 1)
        #expect(edges.map(\.isAsync) == [true])
    }

    /// Swift calls the synchronous overload where no `await` covers the call. Where one does, only
    /// the types tell: `close()` that gives a future, in `try await self.close().get()`.
    @Test("With a synchronous overload, a call isn't taken to be asynchronous", arguments: [
        "Task { load() }", "await run { load() }", "load() + (await save(1))", "flag ? await save(1) : load()",
        "try await self.load().get()", "try await load().get()",
    ])
    func overloads(body: String) throws {
        let drawn = try calls(body, members: Self.declared + "\nfunc load() -> Future { .init() }")
        #expect(drawn.contains("load"))
        #expect(!drawn.contains("load async"))
    }

    @Test("await outside a closure doesn't cover what is in it", arguments: [
        "await run { load() }", "async let x = run { load() }", "await Task { load() }.value",
    ])
    func closures(body: String) throws {
        #expect(try calls(body, members: Self.declared).contains("load"))
    }

    @Test("A rethrowing kind of async, reasync, says nothing")
    func reasync() throws {
        let members = "func load(_ body: () async -> Int) reasync -> Int { 1 }"
        #expect(try calls("await save(load(body))", members: members) == ["load", "save async"])
    }

    @Test("The overload that the arguments fit decides")
    func overloadByLabel() throws {
        let members = "func load() -> Int { 1 }\nfunc load(from place: Int) async -> Int { 2 }"
        #expect(try calls("await save(load())", members: members) == ["load", "save async"])
        #expect(try calls("await save(load(from: 1))", members: members) == ["load async", "save async"])
    }

    @Test("A function local to the body decides, not the member of its name")
    func localFunction() throws {
        let body = "func load() async -> Int { 1 }\nawait save(load())"
        #expect(try calls(body, members: "func load() -> Int { 2 }") == ["load async", "save async"])
    }

    @Test("A method declared in another file or an extension of another type is found")
    func otherFile() throws {
        let files = [
            "struct Order { func place() async { await save(Store.load()) } }",
            "extension Store { static func load() async -> Int { 1 } }",
        ].enumerated().map { CallGraphExtractor.extract(from: $1, file: URL(filePath: "/\($0).swift")) }
        let graph = CallGraph(edges: files.flatMap(\.edges), bodies: files.flatMap(\.bodies))
        let entry = try #require(graph.bodies.first { $0.method == "place" })
        #expect(graph.traverse(from: entry, maxDepth: 3).map(\.isAsync) == [true, true])
    }
}
