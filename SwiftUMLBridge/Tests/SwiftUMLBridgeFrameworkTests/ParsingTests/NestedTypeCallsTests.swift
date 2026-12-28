import Foundation
@testable import SwiftUMLBridgeFramework
import Testing

/// Calls into nested types, whose methods are in the type's own body or in an extension with its
/// whole name (#337).
@Suite("Sequence diagrams — calls into nested types")
struct NestedTypeCallsTests {
    /// The calls from `entry`, as `From -> To.call`, `~>` when asynchronous.
    private func calls(_ entry: String, in sources: String..., depth: Int = 5) throws -> [String] {
        let files = sources.enumerated().map { index, source in
            (file: URL(fileURLWithPath: "/work/File\(index).swift"), contents: source)
        }
        let aliases = TypeAliasResolver(items: files.flatMap {
            SyntaxStructure.declarations(in: $0.contents, file: $0.file)?.substructure ?? []
        })
        let extracted = files.map { CallGraphExtractor.extract(from: $0.contents, file: $0.file, aliases: aliases) }
        let bodies = extracted.flatMap(\.bodies)
        let dot = try #require(entry.lastIndex(of: "."))
        let type = String(entry[..<dot])
        let body = try #require(CallGraphExtractor.entryBody(
            named: type, among: aliases.entryTypes(of: type), method: String(entry[entry.index(after: dot)...]),
            in: bodies
        ))
        return CallGraph(edges: extracted.flatMap(\.edges), bodies: bodies).traverse(from: body, maxDepth: depth).map {
            "\($0.callerType) \($0.isAsync ? "~>" : "->") \($0.calleeType ?? "?").\($0.calleeMethod)"
        }
    }

    @Test("From the type's body into its extension, and back")
    func bodyAndExtension() throws {
        let body = "enum Shop { struct Order { func place() { pack() }; func seal() { Tape.cut() } } }"
        let anExtension = """
        extension Shop.Order { func pack() { seal(); Self.count(); Box.close() }; static func count() {} }
        """
        #expect(try calls("Shop.Order.place", in: body, anExtension) == [
            "Order -> Order.pack", "Order -> Order.seal", "Order -> Tape.cut", "Order -> Order.count",
            "Order -> Box.close",
        ])
        // The entry's type is named as its method is declared, as before.
        #expect(try calls("Shop.Order.pack", in: body, anExtension) == [
            "Shop.Order -> Shop.Order.seal", "Shop.Order -> Tape.cut", "Shop.Order -> Shop.Order.count",
            "Shop.Order -> Box.close",
        ])
    }

    @Test("A type nested in an extension, and one nested deeper")
    func deeper() throws {
        #expect(try calls("Run.go", in: """
        enum Shop {}
        extension Shop { struct Order { enum Line { static func add() { Shop.Order.sum() } } } }
        extension Shop.Order { static func sum() { Line.round() } }
        extension Shop.Order.Line { static func round() { Math.floor() } }
        struct Run { func go() { Shop.Order.Line.add() } }
        """) == [
            "Run -> Shop.Order.Line.add", "Shop.Order.Line -> Shop.Order.sum", "Shop.Order -> Line.round",
            "Line -> Math.floor",
        ])
    }

    @Test("An extension written through a typealias")
    func extensionThroughAlias() throws {
        let source = """
        typealias O = Shop
        enum Shop { struct Order { func place() { pack() }; func seal() { Tape.cut() } } }
        extension O.Order { func pack() { seal() } }
        """
        #expect(try calls("Shop.Order.place", in: source) == [
            "Order -> Order.pack", "Order -> Order.seal", "Order -> Tape.cut",
        ])
        #expect(try calls("O.Order.pack", in: source) == ["O.Order -> O.Order.seal", "O.Order -> Tape.cut"])
        // A name in the extension is looked up in the type that it extends.
        #expect(try calls("O.Order.go", in: """
        typealias O = Shop
        enum Shop { struct Order { enum Line {} } }
        extension Shop.Order.Line { static func add() { Tape.cut() } }
        extension O.Order { func go() { Line.add() } }
        """) == ["O.Order -> Line.add", "Line -> Tape.cut"])
    }

    @Test("A call through a typealias of the type around the callee")
    func callThroughAlias() throws {
        #expect(try calls("Run.go", in: """
        enum Shop { enum Order { static func pack() { Box.close() } } }
        typealias O = Shop
        struct Run { func go() { O.Order.pack() } }
        """) == ["Run -> O.Order.pack", "O.Order -> Box.close"])
    }

    @Test("Of same-named types, self is the one around the call")
    func sameNamedSelf() throws {
        #expect(try calls("Shop.Order.place", in: """
        struct Order { func pack() { Wrong.call() } }
        enum Mall { struct Order { func pack() { Wrong.call() } } }
        enum Shop { struct Order { func place() { pack() }; func pack() { Box.close() } } }
        """) == ["Order -> Order.pack", "Order -> Box.close"])
    }

    /// Each program was compiled and run: Swift calls `Right`.
    @Test("The method that Swift calls is followed, however it finds the type", arguments: [
        // A typealias of a type that a nested one hides, with one name and with two.
        """
        enum Order { static func log() { Right.call() } }
        typealias AppOrder = Order
        enum Shop { enum Order { static func log() {} }; static func go() { AppOrder.log() } }
        """,
        """
        enum Mall { enum Order { static func log() { Right.call() } } }
        typealias MallOrder = Mall.Order
        enum Shop { enum Mall { enum Order { static func log() { Wrong.call() } } }
            static func go() { MallOrder.log() } }
        """,
        // A nested type that hides a typealias.
        """
        typealias Order = Mall.Order
        enum Mall { enum Order { static func log() { Wrong.call() } } }
        enum Shop { enum Order { static func log() { Right.call() } }; static func go() { Order.log() } }
        """,
        // A type nested in the superclass.
        """
        enum Order { static func log() {} }
        class Store { enum Order { static func log() { Right.call() } } }
        final class Shop: Store { static func go() { Order.log() } }
        """,
        // A nested typealias.
        """
        enum Order { static func log() {} }
        enum Mall { enum Order { static func log() { Right.call() } } }
        enum Shop { typealias Order = Mall.Order; static func go() { Order.log() } }
        """,
        // The nearest type around the call, and one from an extension of the type around it.
        """
        enum Order { static func log() {} }
        enum Shop { static func go() { Order.log() } }
        extension Shop { enum Order {} }
        extension Shop.Order { static func log() { Right.call() } }
        """,
        // The nearest of two nested types.
        """
        enum Shop { enum Order {}; static func go() { Inner.go() }
            enum Inner { enum Order {}; static func go() { Order.log() } } }
        extension Shop.Order { static func log() { Wrong.call() } }
        extension Shop.Inner.Order { static func log() { Right.call() } }
        """,
        // The type that is expected there.
        """
        enum Mall { struct Order { static func make(id: Int) -> Order { Right.call(); return Order() } } }
        enum Shop {
            struct Order {
                static func make(id: Int) -> Order { Order() }
                func sent() -> Mall.Order { .make(id: 1) }
            }
            static func go() { _ = Shop.Order().sent() }
        }
        """,
        // The method of a superclass that has the type's own name, in a module Main.
        """
        class Order { func save() { Right.call() } }
        class Shop { class Order: Main.Order { func save(as name: String) { Wrong.call() }; func run() { save() } }
            static func go() { Shop.Order().run() } }
        """,
        """
        class Order { func save() { Right.call() } }
        class Shop { class Order: Main.Order { func save(as name: String) { Wrong.call() } }
            static func go() { Shop.Order().run() } }
        extension Shop.Order { func run() { again() } }
        extension Shop.Order { func again() { Order().save() } }
        """,
    ])
    func followsWhatSwiftCalls(source: String) throws {
        let drawn = try calls("Shop.go", in: source)
        #expect(drawn.contains { $0.hasSuffix("Right.call") }, "\(drawn)")
        #expect(!drawn.contains { $0.hasSuffix("Wrong.call") }, "\(drawn)")
    }

    @Test("A private type in another file doesn't take the call")
    func privateElsewhere() throws {
        #expect(try calls(
            "Shop.go", in: "struct Shop {}\nextension Shop { private enum Key { static func make() {} } }",
            "private enum Key { static func make() { Right.call() } }\nextension Shop { func go() { Key.make() } }"
        ) == ["Shop -> Key.make", "Key -> Right.call"])
    }

    @Test("A type nested in one from elsewhere isn't the project's own type of that name")
    func outsideType() throws {
        let source = """
        import Foundation
        struct Name { static func make() { Wrong.call() } }
        extension Notification.Name { static func make() { Right.call() }; func go() { Self.make() } }
        struct Run { func one() { Notification.Name.make() } }
        """
        #expect(try calls("Run.one", in: source).last == "Notification.Name -> Right.call")
        #expect(try calls("Run.one", in: source).count == 2)
        #expect(try calls("Notification.Name.go", in: source) == [
            "Notification.Name -> Notification.Name.make", "Notification.Name -> Right.call",
        ])
    }

    /// `seal()` is the protocol extension's, which isn't followed. How the method was reached
    /// doesn't change that.
    @Test("A method that the type doesn't have isn't looked for under the name it was reached by")
    func missingMethod() throws {
        #expect(try calls("Shop.Order.place", in: """
        struct Order { func seal() { Wrong.call() } }
        protocol Sealing {}
        extension Sealing { func seal() { Right.call() } }
        enum Shop { struct Order: Sealing { func place() { pack() } } }
        extension Shop.Order { func pack() { seal() } }
        """) == ["Order -> Order.pack", "Order -> Order.seal"])
    }

    /// `place()` calls the protocol extension's `seal()`, and is followed into `Order`'s, as before.
    @Test("A same-named type that a call to self is followed into keeps its own name")
    func anotherTypeKeepsItsName() throws {
        #expect(try calls("Run.go", in: """
        protocol Sealing {}
        extension Sealing { func seal() {} }
        struct Order { func other() { seal() }; func seal() { Right.call() } }
        enum Shop { struct Order: Sealing { func place() { seal() } } }
        enum Run { static func go() { Shop.Order().place(); Order().other() } }
        """) == [
            "Run -> Shop.Order.init", "Run -> Shop.Order.place", "Shop.Order -> Shop.Order.seal", "Order -> Right.call",
            "Run -> Order.init", "Run -> Order.other", "Order -> Order.seal",
        ])
    }

    @Test("The calls of a type local to the method keep its name")
    func localType() throws {
        #expect(try calls("Job.run", in: """
        final class Job { func run() {
            struct Step {
                static let first = Tape.one()
                init() { prepare() }
                var total: Int { measure() }
                func prepare() { Tape.cut() }
                func measure() -> Int { 0 }
            }
        } }
        """) == ["Step -> Tape.one", "Step -> Step.prepare", "Step -> Tape.cut", "Step -> Step.measure"])
    }

    @Test("A method reached by two names is followed once, under the first")
    func twoNames() throws {
        #expect(try calls("Shop.Order.place", in: """
        enum Shop { enum Order {
            static func place() { log(); Shop.Order.log() }
            static func log() { Till.print() }
        } }
        """) == ["Order -> Order.log", "Order -> Till.print", "Order -> Shop.Order.log"])
    }

    @Test("Whether a method in an extension is async decides for a call that an await covers")
    func asynchronous() throws {
        #expect(try calls("Shop.Order.place", in: """
        enum Shop { struct Order { func place() async { await save(total(), count(), Shop.Order.sum()) } } }
        extension Shop.Order {
            func save(_: Int, _: Int, _: Int) async {}
            func total() async -> Int { 0 }
            func count() -> Int { 0 }
            static func sum() -> Int { 0 }
        }
        """) == ["Order ~> Order.total", "Order -> Order.count", "Order -> Shop.Order.sum", "Order ~> Order.save"])
    }
}
