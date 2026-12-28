import Foundation
@testable import SwiftUMLBridgeFramework
import Testing

/// Calls and types that a sequence diagram had and the code didn't, as each was told from how it is
/// spelled (#336).
@Suite("Call graph: calls and types that aren't in the code")
struct CallsNotInCodeTests {
    /// The calls in `statements`, written in a method of `Order`, each with the type it goes to.
    private func calls(in statements: String) -> [String] {
        let result = CallGraphExtractor.extract(from: """
            struct Order {
                func place() {
                    \(statements)
                }
            }
            """)
        return result.edges.map { "\($0.calleeType ?? "?").\($0.calleeMethod)" }
    }

    // MARK: - Receivers

    @Test("Self is the type around the call", arguments: [
        ("Self.log()", ["Order.log"]),
        ("`Self`.log()", ["Order.log"]),
        ("Self /* the type */ .log()", ["Order.log"]),
        ("Self().log()", ["Order.Self", "Order.log"]),
        ("Self.init().log()", ["Order.init", "Order.log"]),
        ("Self.Line.make()", ["Order.Line.make"]),
        ("Self.shared.log()", ["Order.shared.log"]),
        ("Self /* the type */ .shared.log()", ["Order.shared.log"]),
        ("Self.make().log()", ["Order.make", "?.log"]),
        ("SelfTest.log()", ["SelfTest.log"]),
    ])
    func selfType(statement: String, expected: [String]) {
        #expect(calls(in: statement) == expected)
    }

    @Test("Self in an extension of a typealias is the aliased type")
    func selfInAliasExtension() {
        let source = """
            struct Mailer {}
            typealias Post = Mailer
            extension Post { func send() { Self.log() } }
            """
        let file = URL(fileURLWithPath: "/project/Mailer.swift")
        let aliases = TypeAliasResolver(sources: [(file: file, contents: source)])
        let edges = CallGraphExtractor.extract(from: source, file: file, aliases: aliases).edges
        #expect(edges.map(\.calleeType) == ["Mailer"])
    }

    /// As with `self`: the method of the local `Box`, not that of the one outside.
    @Test("Self in a type local to a body is that type", arguments: ["self", "Self"])
    func selfInLocalType(receiver: String) throws {
        let result = CallGraphExtractor.extract(from: """
            struct Order {
                func place() {
                    struct Box {
                        static func pack() { \(receiver).seal() }
                        static func seal() { Tape.cut() }
                    }
                    Box.pack()
                }
            }
            struct Box { static func seal() { Wax.melt() } }
            """)
        let entry = try #require(CallGraphExtractor.entryBody(
            named: "Order", among: ["Order"], method: "place", in: result.bodies
        ))
        let edges = CallGraph(edges: result.edges, bodies: result.bodies).traverse(from: entry, maxDepth: 5)
        #expect(edges.map(\.calleeMethod) == ["pack", "seal", "cut"])
    }

    @Test("what a call or a subscript gives is not a type", arguments: [
        ("Store.make().save()", ["Store.make", "?.save"]),
        ("Store.make().queue.save()", ["Store.make", "?.save"]),
        ("Store.make()?.save()", ["Store.make", "?.save"]),
        ("Store.all[0].save()", ["?.save"]),
        ("Store.all[0].queue.save()", ["?.save"]),
        ("Store.shared?.save()", ["?.save"]),
        ("Store.shared!.save()", ["?.save"]),
        ("Store().queue.save()", ["Order.Store", "?.save"]),
        ("Task.detached { }.cancel()", ["Task.detached", "?.cancel"]),
        (".init().save()", ["Order.init", "?.save"]),
    ])
    func value(statement: String, expected: [String]) {
        #expect(calls(in: statement) == expected)
    }

    @Test("a type, and what its initializer gives, still are", arguments: [
        ("Store.save()", ["Store.save"]),
        ("Store().save()", ["Order.Store", "Store.save"]),
        ("Store.init().save()", ["Store.init", "Store.save"]),
        ("Store.Shelf.init().save()", ["Store.Shelf.init", "Store.Shelf.save"]),
        ("Box<Int>.init().save()", ["Box.init", "Box.save"]),
        ("Task { }.cancel()", ["Order.Task", "Task.cancel"]),
        ("[Int]().sorted()", ["?.[Int]", "Array.sorted"]),
        ("Store.shared.save()", ["Store.shared.save"]),
        ("Box<Int>.shared.save()", ["Box<Int>.shared.save"]),
    ])
    func type(statement: String, expected: [String]) {
        #expect(calls(in: statement) == expected)
    }

    // MARK: - Patterns

    /// Swift calls nothing for any of these.
    @Test("an enum case in a pattern is not a call", arguments: [
        ".failed(let code)", "let .failed(code)", ".failed(_)", ".failed(1)", ".failed(code: let code)",
        "State.failed(let code)", "let State.failed(code)", "State.failed(1)", "Self.failed(1)",
        "Shop.State.failed(1)", "Box<Int>.failed(1)", ".failed(let code)?", ".failed(let code) as State",
        "(.failed(let code), _)", "let (.failed(code), other)", ".pair(.failed(1), .failed(let code))",
        ".pair(let .failed(code), 1)", ".failed((let code, _))",
        ".success()", ".success(())", "Result.success()", ".wrap(.success())",
    ])
    func casePattern(pattern: String) {
        #expect(calls(in: "switch state { case \(pattern): show() \ndefault: break }") == ["Order.show"])
        #expect(calls(in: "if case \(pattern) = state { show() }") == ["Order.show"])
        #expect(calls(in: "guard case \(pattern) = state else { return }").isEmpty)
        #expect(calls(in: "while case \(pattern) = state { show() }") == ["Order.show"])
        #expect(calls(in: "for case \(pattern) in states { show() }") == ["Order.show"])
        #expect(calls(in: "do { } catch \(pattern) { show() }") == ["Order.show"])
    }

    /// Swift calls each of these for a value to compare with.
    @Test("a call in a pattern is one", arguments: [
        ("limit()", ["Order.limit"]),
        ("limit(1)", ["Order.limit"]),
        ("0..<limit()", ["Order.limit"]),
        (".init(rawValue: 1)", ["Order.init"]),
        ("State.init(rawValue: 1)", ["State.init"]),
        ("State.Code(1)", ["State.Code"]),
        ("store.limit(1)", ["?.limit"]),
        (".failed(limit())", ["Order.limit"]),
        (".pair(.failed(limit()), let code)", ["Order.limit"]),
    ])
    func callInPattern(pattern: String, expected: [String]) {
        #expect(calls(in: "switch state { case \(pattern): break \ndefault: break }") == expected)
    }

    @Test("what is matched, guarded and done is still read")
    func aroundPattern() {
        #expect(calls(in: """
            switch load() {
            case .failed(let code) where isFatal(code): state = .failed(code)
            default: break
            }
            """) == ["Order.load", "Order.isFatal", "Order.failed"])
    }

    // MARK: - #if

    @Test("the condition of an #if is not a call", arguments: [
        "os(macOS)", "canImport(UIKit)", "!os(iOS)", "DEBUG && (arch(arm64) || compiler(>=6.0))",
        "targetEnvironment(simulator)",
    ])
    func ifConfigCondition(condition: String) {
        #expect(calls(in: """
            #if \(condition)
            log()
            #elseif \(condition)
            charge()
            #else
            pack()
            #endif
            """) == ["Order.log", "Order.charge", "Order.pack"])
        #expect(calls(in: """
            switch state {
            #if \(condition)
            case 1: log()
            #endif
            default: charge()
            }
            """) == ["Order.log", "Order.charge"])
        #expect(calls(in: """
            store
            #if \(condition)
                .save()
            #endif
            """).count == 1)
    }

    @Test("a method declared in an #if is read, and its calls are its own")
    func methodInIfConfig() {
        let result = CallGraphExtractor.extract(from: """
            struct Order {
                #if os(macOS)
                func place() { log() }
                #endif
                func pack() { seal() }
            }
            """)
        #expect(result.methods == ["Order.pack", "Order.place"])
        #expect(result.edges.map { "\($0.callerMethod) \($0.calleeMethod)" } == ["place log", "pack seal"])
    }
}
