import Foundation
@testable import SwiftUMLBridgeFramework
import Testing

/// Which declaration a name means beside a typealias of a composition, as `typealias Person = Named
/// & Aged` (#327), when several share the name. Every source builds with swiftc.
@Suite("Names beside a typealias of a composition")
struct CompositionTypealiasLookupTests {
    @Test("two modules' protocols of one name are two edges, through a typealias or not")
    func sameNamedParts() throws {
        let writer = """
        import ModA
        import ModB
        typealias Both = ModA.Named & ModB.Named
        struct User: Both {}
        struct Pet: ModA.Named, ModB.Named {}
        """
        let package = try TemporaryPackage([
            (name: "ModA", files: [(name: "A.swift", source: "public protocol Named {}")]),
            (name: "ModB", files: [(name: "B.swift", source: "public protocol Named {}")]),
            (name: "ModC", files: [(name: "C.swift", source: writer)]),
        ])
        defer { package.remove() }
        let script = DependencyGraphGenerator().generateScript(
            forPackage: package.description(), packageRoot: package.root, mode: .types, with: .default
        )
        let edges = script.text.split(separator: "\n").map(String.init).filter { $0.contains("-->") }
        #expect(edges == [
            "User --> ModA.Named : conforms", "User --> ModB.Named : conforms",
            "Pet --> ModA.Named : conforms", "Pet --> ModB.Named : conforms",
        ])
    }

    /// Only one clause of an `#if` is built, and a type comes before a typealias of its name.
    @Test("a type in another #if clause comes before the typealias, hidden or not", arguments: [true, false])
    func typeBesideTypealias(showsNestedTypes: Bool) {
        let source = """
        protocol Named {}
        protocol Aged {}
        struct Shop {
        #if FLAG
            protocol Known {}
        #else
            typealias Known = Named & Aged
        #endif
        }
        struct User: Shop.Known {}
        """
        let configuration = Configuration(elements: ElementOptions(showNestedTypes: showsNestedTypes))
        let text = ClassDiagramGenerator().generateScript(for: source, with: configuration).text
        #expect(text.contains("Shop.Known <|"))
        #expect(!text.contains("Named <|"))
    }

    /// The protocol `Foo0` is in a file the diagram doesn't read, so only the edge names it.
    @Test("no box takes the name of a part the source doesn't declare")
    func reservedPartName() {
        let source = """
        protocol Named {}
        struct Foo {}
        extension Foo { func run() {} }
        typealias Both = Foo0 & Named
        struct User: Both {}
        """
        let text = ClassDiagramGenerator().generateScript(for: source, with: .default).text
        #expect(text.contains("Foo0 <|-- User : inherits"))
        #expect(text.contains("Foo <.. Foo1 : ext"))
    }

    /// Swift extends no composition. Without `--package` nothing says that `Clerk`'s target sees
    /// only the struct, and the typealias is nearer by directory.
    @Test("an extension extends the type, not a nearer typealias of its name", arguments: [
        (ExtensionVisualization.all, "Foo <.. Foo0 : ext"), (.merged, "Bar <|.. Foo : conforms to"),
    ])
    func extensionBesideTypealias(extensions: ExtensionVisualization, edge: String) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let files = [
            "One/Sources/Alias/Alias.swift": "protocol Named {}\nprotocol Aged {}\ntypealias Foo = Named & Aged",
            "One/Sources/Clerk/Clerk.swift": "import Shop\nextension Foo: Bar { func run() {} }",
            "Two/Sources/Shop/Foo.swift": "public struct Foo {}\npublic protocol Bar {}",
        ]
        for (path, source) in files {
            let url = root.appendingPathComponent(path)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            try source.write(to: url, atomically: true, encoding: .utf8)
        }
        let configuration = Configuration(elements: ElementOptions(showExtensions: extensions))
        let text = ClassDiagramGenerator().generateScript(for: [root.path], with: configuration).text
        #expect(text.contains(edge), "\(text)")
    }
}
