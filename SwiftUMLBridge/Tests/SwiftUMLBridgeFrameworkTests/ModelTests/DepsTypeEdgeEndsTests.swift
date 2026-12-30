import Foundation
@testable import SwiftUMLBridgeFramework
import Testing

/// `deps --types` drew no edge from a nested type, and a supertype with generic arguments as a node
/// of its own, `Box<Int>` beside `Box` and without a module's label (#303). In Mermaid, one such as
/// `Box<[String: Int]>` even made a diagram that Mermaid can't read.
@Suite("deps --types draws nested types' edges, and a generic supertype as its type")
struct DepsTypeEdgeEndsTests {

    /// The edges of `sources`, each a loose file of its own, as `from -> to`.
    private func edges(_ sources: String..., configuration: Configuration = .default) throws -> [String] {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        for (index, source) in sources.enumerated() {
            let file = directory.appendingPathComponent("File\(index).swift")
            try source.write(to: file, atomically: true, encoding: .utf8)
        }
        return DependencyGraphGenerator()
            .extractEdges(for: [directory.path], mode: .types, with: configuration)
            .map { "\($0.from) -> \($0.toNode)" }
    }

    private func excluding(_ patterns: String...) -> Configuration {
        Configuration(elements: ElementOptions(exclude: patterns))
    }

    // MARK: - Generic supertypes

    @Test("a supertype's generic arguments are left out")
    func genericSupertypes() throws {
        #expect(try edges("""
            class Box<Element> {}
            protocol Store<Item> { associatedtype Item }
            class IntBox: Box<Int> {}
            class MapBox: Box<[String: Int]> {}
            class ActionBox: Box<(Int) -> Void> {}
            protocol IntStore: Store<Int> {}
            """) == ["IntBox -> Box", "MapBox -> Box", "ActionBox -> Box", "IntStore -> Store"])
    }

    @Test("a member of a generic type keeps its whole name, also in class diagrams")
    func memberOfGenericType() throws {
        let source = """
            enum Outer<First> { class Inner<Second> {} }
            class Sub: Outer<Int>.Inner<String> {}
            """
        #expect(try edges(source) == ["Sub -> Outer.Inner"])
        #expect(classDiagram(source, .plantuml).text.contains("Outer.Inner <|-- Sub : inherits"))
    }

    @Test("a pattern matches a generic supertype with and without its arguments", arguments: ["Box", "Box<Int>"])
    func excludedGenericSupertype(pattern: String) throws {
        let source = "class Box<Element> {}\nclass IntBox: Box<Int> {}\nclass Other: Base {}"
        #expect(try edges(source, configuration: excluding(pattern)) == ["Other -> Base"])
    }

    @Test("Mermaid's identifiers hold nothing of a generic argument")
    func mermaidIdentifiers() throws {
        let source = "class Box<Element> {}\nclass MapBox: Box<[String: Int]> {}"
        let package = try TemporaryPackage([(name: "Core", files: [(name: "Box.swift", source: source)])])
        defer { package.remove() }
        let text = text(of: package, format: .mermaid)
        #expect(text.contains("    Box[\"Box<br/>«Core»\"]"), "\(text)")
        #expect(text.contains("    MapBox --> Box"), "\(text)")
    }

    // MARK: - Nested types

    @Test("a nested type's edges start at its name with the types around it")
    func nestedTypes() throws {
        let source = """
            protocol Printable {}
            enum Outer {
                class Base {}
                class Child: Base { struct Deep: Printable {} }
            }
            extension Outer { struct Added: Printable {} }
            class Sub: Outer.Child {}
            """
        #expect(try edges(source) == [
            "Outer.Child -> Outer.Base",
            "Outer.Child.Deep -> Printable",
            "Outer.Added -> Printable",
            "Sub -> Outer.Child",
        ])
    }

    /// Known limit, as in class diagrams: `Outer.Deep` isn't found, though it is the same type.
    @Test("a type in an extension written through a typealias is named as the extension writes it")
    func typeInAliasedExtension() throws {
        #expect(try edges("""
            enum Outer {}
            typealias Crate = Outer
            extension Crate { class Deep: Codable {} }
            class Alias: Crate.Deep {}
            class Real: Outer.Deep {}
            """) == ["Crate.Deep -> Codable", "Alias -> Crate.Deep", "Real -> Outer.Deep"])
    }

    /// The typealias can be another platform's, as SwiftNIO's `sockaddr_in` is on Windows.
    @Test("an extension written through a typealias keeps the name it writes")
    func aliasedExtension() throws {
        #expect(try edges("typealias Alias = Outside\nextension Alias: Printable {}") == ["Alias -> Printable"])
    }

    @Test("a nested type is excluded at both ends by its own or full name", arguments: ["Base", "Outer.Base"])
    func excludedNestedType(pattern: String) throws {
        let source = """
            enum Outer { class Base: Codable {}; class Child: Base {}; class Other: Root {} }
            class Sub: Outer.Base {}
            """
        #expect(try edges(source, configuration: excluding(pattern)) == ["Outer.Other -> Root"])
    }

    /// As class diagrams choose the types to draw: each by its own access level.
    @Test("--public-only takes a nested type by its own access level")
    func publicOnly() throws {
        let configuration = Configuration(elements: ElementOptions(havingAccessLevel: [.open, .public]))
        #expect(try edges(
            "public enum Outer { public struct Shown: Codable {}; struct Hidden: Codable {} }",
            configuration: configuration
        ) == ["Outer.Shown -> Codable"])
    }

    // MARK: - Packages

    private func text(of package: TemporaryPackage, format: DiagramFormat = .plantuml) -> String {
        DependencyGraphGenerator().generateScript(
            forPackage: package.description(), packageRoot: package.root, mode: .types,
            with: Configuration(format: format)
        ).text
    }

    /// The sources compile as two targets of one package.
    @Test("in a package, each type is one node with the label of the module that declares it")
    func packageNodes() throws {
        let modA = """
            open class Box<Element> { public init() {} }
            public protocol Printable {}
            public enum Outer {}
            extension Outer { open class Deep: Printable { public init() {} } }
            class Near: Outer.Deep {}
            """
        let modB = """
            import ModA
            class IntBox: ModA.Box<Int> {}
            extension ModA.Outer { class Added: Printable {} }
            class Far: Outer.Deep {}
            class Sub: Outer.Added {}
            """
        let package = try TemporaryPackage([
            (name: "ModA", files: [(name: "A.swift", source: modA)]),
            (name: "ModB", files: [(name: "B.swift", source: modB)]),
        ])
        defer { package.remove() }
        let lines = text(of: package).components(separatedBy: "\n")
        #expect(lines.filter { $0.contains(" --> ") } == [
            "Outer.Deep --> Printable : inherits",
            "Near --> Outer.Deep : inherits",
            "IntBox --> Box : inherits",
            "ModA.Outer.Added --> Printable : inherits",
            "Far --> Outer.Deep : inherits",
            "Sub --> ModA.Outer.Added : inherits",
        ])
        #expect(lines.contains("class \"Box\" as Box <<ModA>>"))
        #expect(lines.contains("class \"Outer.Deep\" as Outer.Deep <<ModA>>"))
        #expect(lines.contains("class \"ModA.Outer.Added\" as ModA.Outer.Added <<ModB>>"))
    }

    @Test("nested types of one name in two modules are two nodes, spelled with their modules")
    func sameNestedNameInTwoModules() throws {
        let source = "enum Outer { class Base {}; class Child: Base {} }"
        let package = try TemporaryPackage([
            (name: "ModA", files: [(name: "A.swift", source: source)]),
            (name: "ModB", files: [(name: "B.swift", source: source)]),
        ])
        defer { package.remove() }
        let text = text(of: package)
        #expect(text.contains("ModA.Outer.Child --> ModA.Outer.Base : inherits"), "\(text)")
        #expect(text.contains("ModB.Outer.Child --> ModB.Outer.Base : inherits"), "\(text)")
    }
    /// `Job`'s superclass is Foundation's `Operation`: ModC's `Outer` isn't the one ModB extends.
    @Test("a member another module adds to a type isn't one of a same-named type")
    func memberOfAnotherModulesType() throws {
        let modB = "import ModA\nextension ModA.Outer { open class Operation: Sendable {} }"
        let modC = "import Foundation\nimport ModA\nimport ModB\nenum Outer { class Job: Operation {} }"
        let package = try TemporaryPackage([
            (name: "ModA", files: [(name: "A.swift", source: "public enum Outer {}")]),
            (name: "ModB", files: [(name: "B.swift", source: modB)]),
            (name: "ModC", files: [(name: "C.swift", source: modC)]),
        ])
        defer { package.remove() }
        let text = text(of: package)
        #expect(text.contains("Outer.Operation --> Sendable : inherits"), "\(text)")
        #expect(text.contains("Outer.Job --> Operation : inherits"), "\(text)")
    }

    /// Respelled as `Outer`, the extension would mean ModB's own `Outer`.
    @Test("an extension keeps its module where its type's name alone means another type")
    func moduleQualifiedBesideOwnType() throws {
        let modB = """
            import ModA
            enum Outer { class Part: Codable {} }
            extension ModA.Outer { class Part: Sendable {} }
            class Own: Outer.Part {}
            class Other: ModA.Outer.Part {}
            """
        let package = try TemporaryPackage([
            (name: "ModA", files: [(name: "A.swift", source: "public enum Outer {}")]),
            (name: "ModB", files: [(name: "B.swift", source: modB)]),
        ])
        defer { package.remove() }
        let edges = text(of: package).components(separatedBy: "\n").filter { $0.contains(" --> ") }
        #expect(edges == [
            "Outer.Part --> Codable : inherits",
            "ModA.Outer.Part --> Sendable : inherits",
            "Own --> Outer.Part : inherits",
            "Other --> ModA.Outer.Part : inherits",
        ])
    }
}
