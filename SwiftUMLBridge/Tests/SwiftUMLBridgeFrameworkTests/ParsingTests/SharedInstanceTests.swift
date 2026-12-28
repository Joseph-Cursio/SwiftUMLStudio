@testable import SwiftUMLBridgeFramework
import Testing

/// Which type a call on a shared instance, as `Store.shared.save()`, goes to (#336).
@Suite("Call graph: which type a call on a shared instance goes to")
struct SharedInstanceTests: CallsFromOrder {
    /// `archive` is no name that a shared instance usually has, so only its declaration tells its type.
    @Test("a shared instance is of its property's type, and is followed", arguments: [
        "static let archive = Store()", "static let archive: Store = .init()", "static let archive = Store.init()",
        "static let archive = Self()", "static let shared = make()", "static var archive: Self { Self() }",
        "static var archive: Store!",
        "static let archive = make() as Storing as! Store", "static let archive = old ?? make() as Store",
        "static let archive = make() as Store", "static let archive = make() as! Store",
        "static var archive, old: Store",
        "static let archive = Store.first; static let first = Store()", "static let archive = try! Store()",
        "@MainActor static let archive: Store = { Store() }()",
    ])
    func shared(declaration: String) throws {
        let name = declaration.contains("shared") ? "shared" : "archive"
        let order = "struct Order { func place() { Store.\(name).save() } }"
        let store = "class Store { \(declaration) }\nextension Store { func save() { Disk.write() } }"
        #expect(try calls([order, store], depth: 2) == ["Store.save", "Disk.write"])
    }

    @Test("the type in front isn't taken for one that is written, or for a literal's", arguments: [
        "static let shared: Storing = make()", "static let shared: any Storing = Store()",
        "static let shared: some Storing = Store()", "static let shared: Both = Store()",
        "static var shared: Store?", "static let shared = 8.4", "static let shared: Storing & Sendable = Store()",
        "static let shared: Item = make()", "static let shared = Store() as Storing",
        "static let shared = try! Store() as any Storing", "static let shared = make() as? Store",
        "static var shared, other: Store?", "static let shared = -8.4", "static let shared = 60 * 60",
        "static let shared = old ?? make() as Storing", "static let shared = isOld ? make() as Storing : Store()",
    ])
    func untoldShared(declaration: String) throws {
        let others = """
            protocol Storing { func save() }
            typealias Both = Storing & Sendable
            class Store<Item> { \(declaration); func save() { Wrong.call() } }
            """
        #expect(try calls("Store.shared.save()", others: others) == ["?.save"])
    }

    @Test("a property that is declared twice is resolved if both have one type")
    func constrainedExtensions() throws {
        let boxes = """
            struct Box<Item> {}
            extension Box where Item == Int { static var shared: Lid { Lid() }; static var same: Lid { Lid() } }
            extension Box where Item == Bool { static var shared: Tape { Tape() }; static var same: Lid { Lid() } }
            """
        #expect(try calls("Box<Bool>.shared.go(); Box<Bool>.same.go()", others: boxes) == ["?.go", "Lid.go"])
    }

    @Test("Self in a superclass's property is the subclass that it is read from")
    func inheritedShared() throws {
        let source = """
            struct Order { func place() { Special.archive.pack(); Special.first.pack() } }
            class Store { class var archive: Self { Self() }; static let first = Store() }
            class Special: Store { func pack() { Disk.write() } }
            """
        #expect(try calls([source], depth: 2) == ["Special.pack", "Disk.write", "Store.pack"])
    }

    @Test("a path of properties is followed to the type of the last", arguments: [
        ("Store.main.save()", ["Queue.save"]), ("Store.shared.queue.save()", ["Queue.save"]),
        ("Store.shared.backup.queue.save()", ["Queue.save"]), ("Store.queues.save()", ["?.save"]),
        ("Store.shared.unknown.save()", ["?.save"]), ("Store.other.save()", ["?.save"]),
        ("Store.self.save()", ["Store.save"]), ("Store.maybe.map { }", ["?.map"]), ("Store.any.save()", ["?.save"]),
        ("Store.State.idle.save()", ["Store.State.save"]), ("Store.loop.save()", ["?.save"]),
        ("Store.queue.save()", ["?.save"]), ("Store.shared.done()", ["?.done"]),
    ])
    func paths(statement: String, expected: [String]) throws {
        #expect(try calls(statement, others: """
            protocol Storing { func save() }
            class Store {
                static let shared = Store(), main = Queue(), queues = [Queue()], maybe: Queue? = nil
                static let any: Storing = Store(), loop = Store.loop
                let queue: Queue, done = { }
                lazy var backup = Store()
                enum State { case idle }
            }
            struct Queue {}
            """) == expected)
    }

    @Test("a shared instance of a type that no source declares goes to that type", arguments: [
        ("FileManager.default.remove()", ["FileManager.remove"]), ("Bundle.main.url()", ["Bundle.url"]),
        ("UserDefaults.standard.set(1)", ["UserDefaults.set"]), ("Calendar.current.date()", ["Calendar.date"]),
        ("DispatchQueue.main.async { }", ["DispatchQueue.async"]), ("Logger.network.info()", ["?.info"]),
        ("Bundle.main.info.url()", ["?.url"]),
    ])
    func unknownShared(statement: String, expected: [String]) throws {
        #expect(try calls(statement) == expected)
    }

    @Test("a typealias in another type doesn't stand for a library's type")
    func nestedAlias() throws {
        #expect(try calls("FileManager.default.remove(); Fake.FileManager.default.remove()", others: """
            enum Fake { typealias FileManager = Storing & Sendable }
            """) == ["FileManager.remove", "?.remove"])
        let own = "typealias Files = FileManager; typealias Maybe = Store?; typealias Both = Storing & Sendable"
        #expect(try calls("Files.default.remove(); Maybe.shared.remove(); Both.shared.remove()", members: own)
            == ["FileManager.remove", "?.remove", "?.remove"])
    }

    @Test("what is private to a file or local to a function says nothing in other files", arguments: [
        "private typealias URLSession = Fake", "fileprivate typealias URLSession = Fake",
        "private struct URLSession { static let shared = Fake() }",
        "private struct URLSession {}\nextension URLSession { static let shared = Fake() }",
        "func start() { struct URLSession { static let shared = Fake() } }",
        "extension Order { private typealias URLSession = Fake }",
        "private extension Order { typealias URLSession = Fake }",
        "extension Order { private enum URLSession { static let shared = Fake() } }",
    ])
    func hiddenTypes(declaration: String) throws {
        let order = "struct Order { func place() { URLSession.shared.cancel() } }"
        let fake = "\nstruct Fake { static let shared = Fake(); func cancel() { Wrong.call() } }"
        #expect(try calls([order, declaration + fake], depth: 2) == ["URLSession.cancel"])
        if !declaration.contains("func") {
            #expect(try calls([order + "\n" + declaration + fake], depth: 2).last == "Wrong.call")
        }
    }

    @Test("a private type that isn't followed further is still known in its file")
    func privateComposition() throws {
        let order = "struct Order { func place() { Store.shared.save() } }"
        let store = "struct Store { private static let shared: Both = make() }"
        #expect(try calls([order + "\n" + store + "\nprivate typealias Both = Storing & Logging"]) == ["?.save"])
    }

    @Test("a type that a superclass has comes before one outside", arguments: [
        "typealias Store = Disk", "struct Store { static let shared = Disk() }",
    ])
    func inheritedType(declaration: String) throws {
        let source = """
            class Order: Middle { func place() { Store.shared.save() } }
            class Middle: Base {}
            class Base { \(declaration) }
            struct Disk { static let shared = Disk(); func save() { Right.call() } }
            struct Store { static let shared = Store(); func save() { Wrong.call() } }
            """
        #expect(try calls([source], depth: 2) == ["Disk.save", "Right.call"])
    }

    /// Each property has five ways to the next, and there are nine, so all of them would be two million.
    @Test("a chain of properties under many conditions doesn't take long")
    func conditionalChain() throws {
        var source = "struct Order {\nstatic let step9 = Order()\n"
        for step in 0..<9 {
            let property = "static let step\(step) = Order.step\(step + 1)\n"
            source += "#if ONE\n" + property
            for other in 0..<3 { source += "#elseif OTHER\(other)\n" + property }
            source += "#else\n" + property + "#endif\n"
        }
        #expect(try calls([source + "func place() { Order.step0.save(); Order.step6.save() } }"])
            == ["?.save", "Order.save"])
    }

    @Test("an extension tells what a library's type has")
    func extendedLibraryType() throws {
        #expect(try calls("Logger.network.info()", others: "extension Logger { static let network = Logger() }")
            == ["Logger.info"])
    }

    /// It has one argument without a label, which a call through a type can have for the instance.
    @Test("a call on a shared instance reaches the overload that it passes the arguments of")
    func overload() throws {
        let source = """
            struct Order { func place() { Store.shared.save(1) } }
            class Store {
                static let shared = Store()
                func save(as name: String) { Wrong.call() }
                func save(_ count: Int) { Right.call() }
            }
            """
        #expect(try calls([source], depth: 2) == ["Store.save", "Right.call"])
    }

    @Test("Self.shared keeps the name that the caller is reached by")
    func ownShared() throws {
        let source = """
            struct Order { func place() { Shop.Order.make() } }
            enum Shop { struct Order {
                static let shared = Order()
                static func make() { Self.shared.save(); Shop.Order.shared.save() }
                func save() {}
            } }
            """
        #expect(try calls([source], depth: 2) == ["Shop.Order.make", "Shop.Order.save", "Shop.Order.save"])
    }
}
