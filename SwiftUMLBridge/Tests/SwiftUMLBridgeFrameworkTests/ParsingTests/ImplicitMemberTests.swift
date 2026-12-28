@testable import SwiftUMLBridgeFramework
import Testing

/// Which type a call by a name with only a dot in front goes to (#336).
@Suite("Call graph: which type the call of a name that starts with a dot goes to")
struct ImplicitMemberTests: CallsFromOrder {
    @Test("a name that starts with a dot is of the type that is expected", arguments: [
        "state = .failed(1)", "self.state = .failed(1)", "let next: State = .failed(1)",
        "let next: State? = .failed(1)",
        "var next: State\nnext = .failed(1)", "var next = State.idle\nnext = .failed(1)", "idle = .failed(1)",
        "state = isDone ? .failed(1) : .idle", "state = isDone ? .idle : .failed(1)", "state = old ?? .failed(1)",
        "state = (.failed(1))", "state = try .failed(1)", "state = .failed(1).next", "made = .failed(1)",
        "let next: State = if isDone { .failed(1) } else { .idle }", "stored = .failed(1)",
        "state = switch old { case nil: .failed(1)\ndefault: .idle }", "if let next: State = .failed(1) { }",
        "let next = { () -> State in return .failed(1) }", "last = .failed(1)",
        "change { (next: inout State) in next = .failed(1) }",
    ])
    func expectedType(statement: String) throws {
        #expect(try calls(statement, members: """
            var state: State
            var idle = State.idle
            var made = State()
            var stored: State? { didSet { } }
            static var last: State!
            """, others: "enum State { case idle, failed(Int); init() { self = .idle } }").contains("State.failed"))
    }

    @Test("a function's result and parameters tell the type that is expected", arguments: [
        "func next() -> State { .failed(1) }", "func next() -> State { return .failed(1) }",
        "func next() -> State { if isDone { return .failed(1) }; return .idle }",
        "func next() -> State { if isDone { .failed(1) } else { .idle } }", "func next(_ from: State = .failed(1)) {}",
    ])
    func expectedByFunction(function: String) throws {
        let source = "struct Order { func place() { next() }\n\(function) }"
        let state = "enum State { case idle, failed(Int) }"
        #expect(try calls([source, state], depth: 2) == ["Order.next", "State.failed"])
    }

    @Test("a name that starts with a dot is unresolved if its type isn't written near it", arguments: [
        "show(.failed(1))", "view.state = .failed(1)", "states = [.failed(1)]", "if state == .failed(1) { }",
        "run { .failed(1) }", "run { return .failed(1) }", "unknown = .failed(1)", "view = .failed(1)",
        "state = .idle + .failed(1)", "isOld = state == old ?? .failed(1)", "both = .failed(1)",
        "let next: some View = .failed(1)", "states[0] = .failed(1)",
    ])
    func unexpectedType(statement: String) throws {
        let members = """
            var state: State; var states: [State]; let view = make(); var isOld: Bool
            static var both: State; var both: Store
            static func failed() {}
            """
        let made = try calls(statement, members: members)
        #expect(made.last { $0.hasSuffix("failed") } == "?.failed")
    }

    @Test("an outer type's property is seen in a nested type only if it is static", arguments: [
        ("state = .failed(1)", "Shop.State.failed"), ("self.state = .failed(1)", "?.failed"),
        ("font = .failed(1)", "?.failed"), ("self.font = .failed(1)", "?.failed"),
    ])
    func outerProperty(statement: String, expected: String) throws {
        let source = """
            enum Shop {
                enum State { case failed(Int) }
                static var state: Shop.State
                var font: Shop.State { get set }
                final class Order: NSTextField { func place() { \(statement) } }
            }
            """
        #expect(try calls([source]) == [expected])
    }

    @Test("a property of the values doesn't hide a case or a static method", arguments: [
        ("let next: Result<Int, Failed> = .success(1)", "Result.success"), ("Result.success(1)", "Result.success"),
        ("Result.failure()", "?.failure"), ("let next: Result<Int, Failed> = .failure()", "?.failure"),
        ("Result().success()", "?.success"),
    ])
    func propertyBesideCase(statement: String, expected: String) throws {
        let others = "extension Result { var success: Success? { nil }; static var failure: () -> Void { { } } }"
        #expect(try calls(statement, others: others).last == expected)
    }

    @Test("an optional's own case is told from those of the type in it", arguments: [
        ("let next: State? = .some(.idle)", "Optional.some"), ("stored = .some(.idle)", "Optional.some"),
        ("let next: Optional<State> = .failed(1)", "State.failed"), ("let next: Maybe = .failed(1)", "?.failed"),
    ])
    func optional(statement: String, expected: String) throws {
        let others = "enum State { case idle, failed(Int) }\ntypealias Maybe = State?"
        #expect(try calls(statement, members: "var stored: State?", others: others) == [expected])
    }

    @Test("a property of the values isn't what a static method calls", arguments: [
        ("static func place() { success(1) }", "Order.success"), ("func place() { Self.success(1) }", "Order.success"),
        ("static func place() { self.success(1) }", "Order.success"), ("func place() { self.success(1) }", "?.success"),
        ("func place() { success(1) }", "?.success"), ("static func place() { stopped() }", "?.stopped"),
        ("func place() { var next = Order.empty; next = .success(1) }", "Order.success"),
    ])
    func ownCaseBesideProperty(function: String, expected: String) throws {
        let members = "var success: () -> Void { { } }; static var stopped = { }; static var empty: Self { Self() }"
        #expect(try calls(["extension Order { \(function); \(members) }"]).last == expected)
    }

    @Test("a value of the own type is made by the own type")
    func ownCase() throws {
        let source = """
            enum Order {
                case failed(Int)
                mutating func place() { self = .failed(1); let next: Self = .make() }
                static func make() -> Self { Tape.cut() }
            }
            """
        #expect(try calls([source], depth: 2) == ["Order.failed", "Order.make", "Tape.cut"])
    }
}
