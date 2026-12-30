@testable import SwiftUMLBridgeFramework
import Testing

/// Calls are drawn in the order they run (#339). The order in one method is what the compiled code
/// prints when each function logs its name.
struct CallOrderTests {
    /// The names of the methods called from `Service.start`, in the order they are drawn.
    private static func order(_ members: String, depth: Int = 3) -> [String] {
        let extracted = CallGraphExtractor.extract(from: "struct Service {\n\(members)\n}")
        guard let start = extracted.bodies.first(where: { $0.method == "start" }) else { return [] }
        return CallGraph(edges: extracted.edges, bodies: extracted.bodies)
            .traverse(from: start, maxDepth: depth)
            .map(\.calleeMethod)
    }

    @Test("what a call is made on and passes comes before it", arguments: [
        ("items().sorted().first()", ["items", "sorted", "first"]),
        ("charge(total(items()), tax())", ["items", "total", "tax", "charge"]),
        ("items().add(one()).add(two())", ["items", "one", "add", "two", "add"]),
        ("find()?.pack(size())", ["find", "size", "pack"]),
        ("order().total = sum()", ["order", "sum"]),
        ("sum() + tax() * rate()", ["sum", "tax", "rate"]),
        ("log(\"\\(name()) \\(date())\")", ["name", "date", "log"]),
        ("maker()(size())", ["maker", "size", "maker()"]),
        ("try await save(try load())", ["load", "save"]),
    ])
    func argumentsFirst(code: String, expected: [String]) {
        #expect(Self.order("func start() { \(code) }") == expected)
    }

    @Test("the code of a closure comes after the call that it is passed to", arguments: [
        ("run(size()) { pack() }", ["size", "run", "pack"]),
        ("run({ pack() }, size())", ["size", "run", "pack"]),
        ("items().each { pack() }.add(size())", ["items", "each", "pack", "size", "add"]),
        ("run { one() } then: { two() }", ["run", "one", "two"]),
        ("run { [order = find()] in pack(order) }", ["find", "run", "pack"]),
        ("run { walk { look() }; pack() }", ["run", "walk", "look", "pack"]),
        ("run([{ pack() }])", ["run", "pack"]),
        ("run { let later = { pack() }; go() }", ["run", "pack", "go"]),
        ("give(find()[{ one() }, size()].count, two())", ["find", "size", "one", "two", "give"]),
        ("find()[size()] { one() }.run()", ["find", "size", "one", "run"]),
    ])
    func closuresAfter(code: String, expected: [String]) {
        #expect(Self.order("func start() { \(code) }") == expected)
    }

    @Test("a defer comes at the end of the code around it, the last one first", arguments: [
        ("defer { one() }; defer { two() }; work()", ["work", "two", "one"]),
        ("defer { close() }; return value()", ["value", "close"]),
        ("if isOpen() { defer { close() }; work() }; after()", ["isOpen", "work", "close", "after"]),
        ("run { defer { close() }; work() }; after()", ["run", "work", "close", "after"]),
        ("defer { defer { one() }; two() }; work()", ["work", "two", "one"]),
        ("open()\n#if DEBUG\ndefer { close() }\n#endif\nwork()", ["open", "work", "close"]),
        ("#if DEBUG\ndefer { one() }\nwork()\n#endif\ndefer { two() }\nafter()", ["work", "after", "two", "one"]),
    ])
    func deferLast(code: String, expected: [String]) {
        #expect(Self.order("func start() { \(code) }") == expected)
    }

    @Test("a defer finds what is declared in the code around it", arguments: [
        ("func clean() { wipe() }; defer { clean() }; work()", ["work", "clean", "wipe"]),
        ("struct Tmp { func go() { wipe() } }; defer { Tmp().go() }; work()", ["work", "init", "go", "wipe"]),
    ])
    func deferredLocal(code: String, expected: [String]) {
        #expect(Self.order("func start() { \(code) }\nfunc clean() { missed() }") == expected)
    }

    @Test("the other statements keep the order of the source", arguments: [
        ("repeat { work() } while isOpen()", ["work", "isOpen"]),
        ("for item in items() where isOpen() { pack(item) }", ["items", "isOpen", "pack"]),
        ("let later = { pack() }; work()", ["pack", "work"]),
    ])
    func sourceOrder(code: String, expected: [String]) {
        #expect(Self.order("func start() { \(code) }") == expected)
    }

    @Test("the calls of a method come right after the call to it")
    func followedMethodInPlace() {
        let members = """
            func start() { validate(); charge() }
            func validate() { check(); look() }
            func check() { read() }
            func charge() { pay() }
            """
        #expect(Self.order(members) == ["validate", "check", "read", "look", "charge", "pay"])
        #expect(Self.order(members, depth: 2) == ["validate", "check", "look", "charge", "pay"])
        #expect(Self.order(members, depth: 1) == ["validate", "charge"])
    }

    @Test("a chain of calls can be longer than the stack has room for")
    func longChain() {
        let count = 5_000
        let methods = (1...count).map { "func step\($0)() { step\($0 + 1)() }" }
        let members = "func start() { step1() }\n" + methods.joined(separator: "\n")
        #expect(Self.order(members, depth: .max) == (1...count + 1).map { "step\($0)" })
    }

    @Test("the code of a closure comes after the calls of the method that it is passed to")
    func closureAfterFollowedMethod() {
        let members = "func start() { run { pack() }; end() }\nfunc run(_ body: () -> Void) { open() }"
        #expect(Self.order(members) == ["run", "open", "pack", "end"])
    }

    /// `log()` is followed from `start`, where it is nearest, though `validate()` calls it earlier.
    @Test("a method is followed once, from the first of the calls nearest to the entry")
    func followedOnce() {
        let members = """
            func start() { validate(); log(); log() }
            func validate() { log() }
            func log() { write() }
            """
        #expect(Self.order(members) == ["validate", "log", "log", "write", "log"])
        #expect(Self.order("func start() { retry() }\nfunc retry() { start() }") == ["retry", "start"])
    }
}
