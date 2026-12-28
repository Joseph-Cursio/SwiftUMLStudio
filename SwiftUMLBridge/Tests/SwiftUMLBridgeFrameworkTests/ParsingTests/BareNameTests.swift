import Foundation
@testable import SwiftUMLBridgeFramework
import Testing

/// Which type a call by a bare name goes to: that of a method, or of an initializer, or none (#336).
@Suite("Call graph: which type a bare name's call goes to")
struct BareNameTests: CallsFromOrder {
    @Test("a type's name calls its initializer", arguments: [
        ("Mailer()", ["Mailer.init"]), ("Mailer().send()", ["Mailer.init", "Mailer.send"]),
        ("Box<Int>()", ["Box.init"]), ("[Int]()", ["Array.init"]), ("Post.Mailer()", ["Post.Mailer.init"]),
        ("Self()", ["Order.init"]), ("Self.Line()", ["Order.Line.init"]), ("Order()", ["Order.init"]),
        ("_Box<Int>()", ["_Box.init"]),
        ("_Box.make()", ["_Box.make"]), ("`Mailer`()", ["Mailer.init"]), ("Mailer { }", ["Mailer.init"]),
        ("Mail()", ["Mailer.init"]),
    ])
    func initializers(statement: String, expected: [String]) throws {
        #expect(try calls(statement, others: "struct Mailer {}\ntypealias Mail = Mailer") == expected)
    }

    @Test("a method, case or function with a capital first is no type", arguments: [
        ("Row()", "func Row() {}", "", ["Order.Row"]),
        ("List.Row()", "", "enum List { static func Row() {} }", ["List.Row"]),
        ("List.Row(1)", "", "enum List { case Row(Int) }", ["List.Row"]),
        ("Row()", "", "func Row() {}", ["?.Row"]),
        ("Row()", "", "func Row() {}\nstruct Row {}", ["Row.init"]), ("_Row()", "", "func _Row() {}", ["?._Row"]),
        ("NSLog(\"\"); XCTAssertTrue(true)", "", "", ["?.NSLog", "?.XCTAssertTrue"]),
        ("List.Row()", "", "enum List { struct Row {} }", ["List.Row.init"]),
    ])
    func capitals(statement: String, members: String, others: String, expected: [String]) throws {
        #expect(try calls(statement, members: members, others: others) == expected)
    }

    @Test("a closure is unresolved", arguments: [
        ("let done = { }\ndone()", ""), ("run { done in done() }", ""), ("run { (done: () -> Void) in done() }", ""),
        ("run { [done] in done() }", "let done: () -> Void"), ("done()", "let done: () -> Void"),
        ("self.done()", "var done = { }"), ("done()", "@Environment(\\.done) private var done"),
        ("Self.done()", "static let done = { }"), ("Order.done()", "static let done = { }"),
        ("if let done = find() { done() }", ""), ("guard let done else { return }\ndone()", "var done: (() -> Void)?"),
        ("#if DEBUG\nlet done = { }\ndone()\n#endif", ""),
    ])
    func closures(statement: String, members: String) throws {
        #expect(try calls(statement, members: members).last == "?.done")
    }

    @Test("$0 is a closure's parameter")
    func dollarName() throws {
        #expect(try calls("run { $0() }") == ["Order.run", "?.$0"])
    }

    /// Names are looked up only so often in one method, as each takes longer the longer it is.
    @Test("a closure is unresolved in a method with very many of them")
    func manyClosures() throws {
        let closures = (0..<230).map { "let done\($0) = { }\ndone\($0)()" }.joined(separator: "\n")
        #expect(try calls(closures + "\nlog()").filter { !$0.hasPrefix("?") } == ["Order.log"])
        // Neither is it the property of that name.
        let assigned = closures + "\nvar state = Tape()\nstate = .make()"
        #expect(try calls(assigned, members: "var state: State").last == "?.make")
    }

    @Test("a closure passed to the method or a function in it is unresolved")
    func closureParameters() throws {
        let source = """
            struct Order {
                func place(completion: () -> Void, then next: () -> Void) {
                    func finish(completion: () -> Void) { completion() }
                    completion()
                    next()
                    finish(completion: completion)
                }
                func completion() {}
            }
            """
        #expect(try calls([source]) == ["?.completion", "?.next", "Order.finish"])
    }

    @Test("a variable is seen only after its declaration and in its code", arguments: [
        "let total = total()", "if let total = total() { }", "do { let total = { } }\ntotal()",
        "total()\nlet total = 1", "run { total in }\ntotal()",
    ])
    func methodBesideVariable(statement: String) throws {
        #expect(try calls(statement, members: "func total() -> Int? { 1 }").contains("Order.total"))
    }

    @Test("a function outside any type is unresolved, also from another file")
    func functions() throws {
        let order = "struct Order { func place() { log(); print(1); max(1, 2); type(of: self) } }"
        #expect(try calls([order]) == ["Order.log", "?.print", "?.max", "?.type"])
        #expect(try calls([order, "func log() {}"]).first == "?.log")
        #expect(try calls([order, "#if DEBUG\nfunc log() {}\n#endif"]).first == "?.log")
        // One in a function can't be called from here.
        #expect(try calls([order, "func start() { func log() {} }"]).first == "Order.log")
    }

    @Test("a closure outside any type is unresolved", arguments: [
        "let log = { }", "var log: () -> Void = show", "let log: (@Sendable () -> Void)? = nil",
        "let log: Handler = { }\ntypealias Handler = () -> Void", "let log = ({ })",
    ])
    func outsideClosure(declaration: String) throws {
        #expect(try calls("log()", others: declaration) == ["?.log"])
        #expect(try calls(["struct Order { func place() { log() } }", "private " + declaration]) == ["Order.log"])
    }

    @Test("a variable outside any type that isn't a closure hides no method", arguments: [
        "let log = 3", "let log: Logger = make()", "func start() { let log = { } }",
    ])
    func outsideVariable(declaration: String) throws {
        #expect(try calls("log()", others: declaration) == ["Order.log"])
    }

    @Test("a function outside any type is one that the call can mean")
    func functionsThatFit() throws {
        let order = "class Order: Thread { func place() { start(); map { } } }"
        let others = "private func start() {}\nfunc map(contents: [Int]) {}"
        #expect(try calls([order, others]) == ["Order.start", "Order.map"])
        #expect(try calls([order, "func start() {}\nfunc map(_ body: () -> Void) {}"]) == ["?.start", "?.map"])
        #expect(try calls([order + "\nfileprivate func start() {}"]) == ["?.start", "Order.map"])
    }

    @Test("a method is told from one of Swift's functions by what it is passed", arguments: [
        ("round()", "Order.round"), ("round(1.5)", "?.round"), ("withUnsafeBytes { _ in }", "Order.withUnsafeBytes"),
        ("withUnsafeBytes(of: 1) { _ in }", "?.withUnsafeBytes"), ("zip(other)", "Order.zip"),
        ("zip(one, two)", "?.zip"), ("sleep(forTimeInterval: 1)", "Order.sleep"), ("max(by: <)", "Order.max"),
    ])
    func swiftFunctions(statement: String, expected: String) throws {
        #expect(try calls(statement) == [expected])
    }

    @Test("a library type's own method is told from one of Swift's functions", arguments: [
        ("Double", "round(.up)", "Double.round"), ("Just", "zip(one, two)", "Just.zip"),
        ("Array", "zip(self, other)", "?.zip"),
    ])
    func libraryMethods(type: String, statement: String, expected: String) throws {
        let source = """
            struct Order { func place() { \(type).go() } }
            extension \(type) { static func go() { \(statement) } }
            """
        #expect(try calls([source], depth: 2).last == expected)
    }

    /// `BODY` stands for `place()`, and `MAKE` for what is in it.
    @Test("a generic parameter is no type", arguments: [
        "struct Order<Item: Making> { BODY }",
        "struct Order { func place<Item: Making>(_: Item) { MAKE } }",
        "extension Order { BODY }; struct Order<Item: Making> {}",
        "protocol Order { associatedtype Item: Making }; extension Order { BODY }",
        "protocol Base { associatedtype Item }; protocol Next: Base {}; protocol Order: Next {}\n"
            + "extension Order { BODY }",
        "struct Order<Part: Making> { typealias Item = Part; BODY }",
        "protocol Base { associatedtype Item }; protocol Order {}; extension Order where Self: Base { BODY }",
        "protocol Base { associatedtype Item }; protocol Order where Self: Base {}; extension Order { BODY }",
    ])
    func genericParameter(source: String) throws {
        let filled = source
            .replacingOccurrences(of: "BODY", with: "func place() { MAKE }")
            .replacingOccurrences(of: "MAKE", with: "let next: Item = .make(); Item(); Item.make()")
        #expect(try calls([filled, "struct Item { static func make() { Wrong.call() } }"], depth: 2)
            == ["?.make", "?.Item", "?.make"])
    }

    @Test("a type that conforms to a protocol sees no associated type of it")
    func ownTypeForAssociated() throws {
        let source = """
            protocol Base { associatedtype Item }
            struct Order: Base { func place() { Item.make() }; func add(_ item: Item) {} }
            struct Item { static func make() {} }
            """
        #expect(try calls([source]) == ["Item.make"])
    }

    @Test("a library type's generic parameter is no type, unless the sources have a type of its name", arguments: [
        ("extension Array", "Element", "?"), ("extension RandomAccessCollection", "Element", "?"),
        ("func start() { struct Array {} }\nextension Array", "Element", "?"), ("extension Result", "Success", "?"),
        ("protocol Shelf: Collection {}\nextension Shelf", "Element", "?"),
        ("struct Collection", "Index", "Index"), ("enum Result", "Success", "Success"),
        ("extension Data", "Element", "Element"),
    ])
    func libraryGenericParameter(declaration: String, name: String, expected: String) throws {
        let source = """
            \(declaration) { static func go() { let next: \(name) = .make(); \(name).make() } }
            struct \(name) { static func make() {} }
            """
        let type = try #require(declaration.split(separator: " ").last)
        #expect(try calls(["struct Order { func place() { \(type).go() } }", source], depth: 2).dropFirst()
            == ["\(expected).make", "\(expected).make"])
    }

    @Test("typealiases that stand for each other end")
    func aliasCycle() throws {
        #expect(try calls("One.make()", members: "typealias One = Two; typealias Two = One").count == 1)
    }

    @Test("an enum has none of its raw type's methods")
    func rawType() throws {
        #expect(try calls([
            "enum Order: String { case one; func place() { log() } }",
            "extension String { func log() {} }\nfunc log() {}",
        ]) == ["?.log"])
    }

    @Test("a member comes before a function outside", arguments: [
        "extension Order { func log() {}; func print(_ x: Int) {} }",
        "extension Order: Logging {}\nprotocol Logging { func log(); func print(_ x: Int) }",
        """
        extension Order: Logging {}
        protocol Logging: Printing {}
        protocol Printing {}
        extension Printing { func log() {}; func print(_ x: Int) {} }
        """,
        "extension Order: Logs {}\ntypealias Logs = Logging\nprotocol Logging { func log(); func print(_ x: Int) }",
    ])
    func members(source: String) throws {
        #expect(try calls([
            "struct Order { func place() { log(); print(1) } }", "func log() {}", source,
        ]) == ["Order.log", "Order.print"])
    }

    @Test("a method that no source has stays the caller's, as it can be a superclass's")
    func unknownMethod() throws {
        #expect(try calls(["class Order: NSView { func place() { layout(); min(); self.layout() } }"])
            == ["Order.layout", "Order.min", "Order.layout"])
    }

    @Test("a nested type calls the static methods of the types around it")
    func outerType() throws {
        let nested = """
            enum Shop {
                static func log() { Disk.write() }
                static let done = { }
                func pack() {}
            }
            extension Shop { struct Order { func place() { log(); done(); pack() } } }
            """
        #expect(try calls([nested], depth: 2) == ["Shop.log", "Disk.write", "?.done", "Order.pack"])
    }
}
