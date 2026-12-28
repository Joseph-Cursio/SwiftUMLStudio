import Foundation
@testable import SwiftUMLBridgeFramework
import Testing

/// Which of several types a name means once its qualifier is read as a target's folder, and which
/// names keep the type they meant before.
@Suite("Without modules, a target's folder tells same-named types apart")
struct ModuleFolderChoiceTests {

    struct Layout: CustomTestStringConvertible, Sendable {
        let label: String
        let files: [(path: String, source: String)]
        var packages = ["r"]
        /// The edges expected from `Sub`.
        let edges: Set<String>
        var testDescription: String { label }
    }

    @Test("the type a name means among several", arguments: layouts, [false, true])
    func amongSeveral(_ layout: Layout, reversed: Bool) throws {
        let package = try PackageFiles(packages: layout.packages)
        defer { package.remove() }
        let files = reversed ? layout.files.reversed() : layout.files
        for extensions in [ExtensionVisualization.all, .merged] {
            let edges = try package.edges(files, ElementOptions(showExtensions: extensions))
            #expect(Set(edges.filter { $0.hasPrefix("Sub -> ") }) == layout.edges, "\(extensions)")
        }
    }

    /// `deps --types` without a package tells types apart by name alone, so the name stays as
    /// written: `Foo --> Foo` would be a cycle.
    @Test("a dependency graph keeps the qualifier")
    func dependencyGraph() throws {
        let package = try PackageFiles(packages: ["r"])
        defer { package.remove() }
        _ = try package.placed([
            ("r/Sources/ModA/Foo.swift", "open class Foo {}"),
            ("r/Sources/ModB/Foo.swift", "import ModA\nclass Foo: ModA.Foo {}"),
        ])
        let text = DependencyGraphGenerator().generateScript(for: [package.root], mode: .types, with: .default).text
        #expect(text.contains("Foo --> ModA.Foo"))
        #expect(!text.contains("Cyclic"))
    }

    /// With a package, a module is the target's, never a folder's: here `Sources/ModA` is another's.
    @Test("no folder is read with a package")
    func packaged() throws {
        let package = try PackageFiles(packages: ["r"])
        defer { package.remove() }
        let items = try package.parsed([
            ("r/Sources/ModA/Foo.swift", "open class Foo {}"),
            ("r/Sources/ModB/Sub.swift", "import ModA\nclass Sub: ModA.Foo {}"),
        ])
        for item in items { item.module = item.name == "Foo" ? "Core" : "App" }
        #expect(LayoutGraphBuilder.buildClassDiagram(from: items, configuration: .default).edges.isEmpty)
    }

    /// Two packages' extensions share one box once merged, so the types nested in it stay on it.
    @Test("a type nested in an extension hangs off that extension's box", arguments: [
        (ExtensionVisualization.all, "two/Sources/ModB/Row.swift"), (.merged, "one/Sources/ModB/Cell.swift"),
    ])
    func nested(extensions: ExtensionVisualization, file: String) throws {
        let package = try PackageFiles(packages: ["one", "two"])
        defer { package.remove() }
        let graph = LayoutGraphBuilder.buildClassDiagram(from: try package.parsed([
            ("one/Sources/ModA/Foo.swift", "open class Foo {}"),
            ("one/Sources/ModB/Cell.swift", "import ModA\nextension ModA.Foo { struct Cell {} }"),
            ("two/Sources/ModA/Foo.swift", "open class Foo {}"),
            ("two/Sources/ModB/Row.swift", "import ModA\nextension ModA.Foo { struct Row {} }"),
        ]), configuration: Configuration(elements: ElementOptions(showExtensions: extensions), format: .svg))
        let row = try #require(graph.nodes.first { $0.label == "Row" })
        let source = try #require(graph.edges.first { $0.targetId == row.id }).sourceId
        #expect(graph.nodes.first { $0.id == source }?.sourceLocation?.filePath == package.root + file)
    }

    /// Excluding a type hides the edge that ends on it, however the supertype is spelled.
    @Test("a type is excluded by its own name", arguments: [
        DiagramFormat.plantuml, .mermaid, .nomnoml,
    ], [("ModA.Foo", "Foo"), ("FA", "Foo"), ("ModA.Named", "Named")])
    func excluded(format: DiagramFormat, names: (written: String, excluded: String)) throws {
        let package = try PackageFiles(packages: ["r"])
        defer { package.remove() }
        let items = try package.parsed([
            ("r/Sources/ModA/Foo.swift", "open class Foo {}\npublic typealias Named = Foo"),
            ("r/Sources/ModB/Sub.swift", "import ModA\ntypealias FA = ModA.Foo\nclass Sub: \(names.written) {}"),
        ])
        var configuration = Configuration(format: format)
        #expect(DiagramScript(items: items, configuration: configuration).text.contains("inherits"))
        configuration.relationships.inheritance?.exclude = [names.excluded]
        #expect(!DiagramScript(items: items, configuration: configuration).text.contains("inherits"))
    }

    /// Which type an extension merges into goes by no folder: it keeps its box, with an edge to
    /// its type, and what its members mean stays as it was.
    @Test("an extension is not merged by a folder")
    func merged() throws {
        let package = try PackageFiles(packages: ["r"])
        defer { package.remove() }
        let edges = try package.edges([
            ("r/Sources/ModA/Foo.swift", "open class Foo {}"),
            ("r/Sources/ModB/Sub.swift", """
                import ModA
                typealias FA = ModA.Foo
                class Item {}
                extension ModA.Foo {}
                extension FA { typealias Entry = Item }
                class Sub: ModA.Foo.Entry {}
                """),
        ], ElementOptions(showExtensions: .merged))
        #expect(edges.contains("Sub -> r/Sources/ModB/Sub.swift Item"))
        #expect(edges.contains("Foo -> r/Sources/ModA/Foo.swift Foo"))
    }

    /// While nested types are hidden, one that goes by the whole name is still what it means.
    @Test("no folder is read for a name that a hidden nested type goes by", arguments: [true, false])
    func hiddenNested(isNested: Bool) throws {
        let package = try PackageFiles(packages: ["r"])
        defer { package.remove() }
        let anExtension = isNested ? "extension Logger { class Handler {} }" : ""
        let edges = try package.edges([
            ("r/Sources/Logger/Handler.swift", "public class Handler {}"),
            ("r/Sources/Logger/Sub.swift", "import OSLog\n\(anExtension)\nclass Sub: Logger.Handler {}"),
        ], ElementOptions(showNestedTypes: false))
        #expect(edges.contains("Sub -> r/Sources/Logger/Handler.swift Handler") == !isNested)
    }

    /// An edge to a type the diagram hides ends on an extension only when spelled as the edge
    /// spells it. No folder is read for another, which may extend a third module's type.
    @Test("a hidden type's edge ends on an extension spelled the same", arguments: [
        ("extension ModA.Foo {}", ["Sub -> r/Sources/ModB/Sub.swift Foo"]), ("", []),
    ])
    func hiddenType(anExtension: String, expected: [String]) throws {
        let package = try PackageFiles(packages: ["r"])
        defer { package.remove() }
        let edges = try package.edges([
            ("r/Sources/ModA/Foo.swift", "package class Foo {}\nextension Foo {}"),
            ("r/Sources/ModB/Sub.swift", "import ModA\n\(anExtension)\npublic struct Sub: ModA.Foo {}"),
        ], ElementOptions(havingAccessLevel: [.public, .open]))
        #expect(edges == expected)
    }

    @Test("an edge to a hidden protocol is a conformance")
    func hiddenProtocol() throws {
        let package = try PackageFiles(packages: ["r"])
        defer { package.remove() }
        let lines = try package.lines([
            ("r/Sources/ModA/Pro.swift", "public protocol Pro {}"),
            ("r/Sources/ModB/Sub.swift", "import ModA\nstruct Sub: ModA.Pro {}"),
        ], .plantuml, ElementOptions(exclude: ["Pro"]))
        #expect(lines.contains { $0.contains("ModA.Pro <|.. Sub") })
    }
}
