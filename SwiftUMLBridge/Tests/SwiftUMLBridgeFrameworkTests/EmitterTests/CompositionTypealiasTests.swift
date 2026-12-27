import Foundation
@testable import SwiftUMLBridgeFramework
import Testing

/// After `typealias Person = Named & Aged`, `struct User: Person` conforms to both. Every format
/// but SVG drew one `inherits` edge to an undeclared `Person`, and SVG none (#327). Each now draws
/// what the composition written in the clause itself gives. Every source builds with swiftc.
@Suite("Supertypes written through a typealias of a composition")
struct CompositionTypealiasTests {
    static let protocols = "protocol Named {}\nprotocol Aged {}\nprotocol Tall {}\nclass Base {}\n"

    struct Case: Sendable, CustomTestStringConvertible {
        let name: String
        /// Code with the typealias, and with its composition written out.
        let aliased: String
        let direct: String

        var testDescription: String { name }
    }

    static let cases = [
        Case(
            name: "protocols", aliased: "typealias Person = Named & Aged\nstruct User: Person {}",
            direct: "struct User: Named & Aged {}"
        ),
        Case(
            name: "a class, wherever it is written",
            aliased: "typealias Parent = Named & Base\nclass Sub: Parent, Tall {}",
            direct: "class Sub: Named & Base, Tall {}"
        ),
        Case(
            name: "types the source doesn't declare",
            aliased: "typealias Value = Named & Codable\nstruct User: Value {}",
            direct: "struct User: Named, Codable {}"
        ),
        Case(
            name: "a composition of one, and a typealias of that",
            aliased: """
            typealias Everything = All
            typealias All = Tall & Person
            typealias Person = (Named) & (Aged)
            struct User: Everything {}
            """,
            direct: "struct User: Tall, Named, Aged {}"
        ),
        Case(
            name: "a part that two compositions share",
            aliased: "typealias Person = Named & Aged\ntypealias Both = Person & Tall & Named\nstruct User: Both {}",
            direct: "struct User: Named, Aged, Tall {}"
        ),
        Case(
            name: "a generic part",
            aliased: """
            protocol Box<Item> { associatedtype Item }
            typealias NamedBox<Element> = Box<Element> & Named
            struct Crate: NamedBox<Int> { typealias Item = Int }
            """,
            direct: """
            protocol Box<Item> { associatedtype Item }
            struct Crate: Box, Named { typealias Item = Int }
            """
        ),
        Case(
            name: "a suppressed conformance, which is no supertype",
            aliased: """
            protocol Loose: ~Copyable {}
            typealias Unique = ~Copyable
            typealias LooseOnly = Loose & ~Copyable
            struct Token: Unique {}
            enum Mark: LooseOnly {}
            """,
            direct: """
            protocol Loose: ~Copyable {}
            struct Token: ~Copyable {}
            enum Mark: Loose & ~Copyable {}
            """
        ),
        Case(
            name: "a member, whose parts are read where it is declared",
            aliased: """
            enum Shop { protocol Named {}; typealias Person = Named & Aged }
            struct User: Shop.Person {}
            """,
            direct: "enum Shop { protocol Named {} }\nstruct User: Shop.Named, Aged {}"
        ),
        Case(
            name: "a protocol, an actor and an extension",
            aliased: """
            typealias Person = Named & Aged
            protocol Known: Person {}
            actor Clerk: Person {}
            struct User {}
            extension User: @MainActor Person {}
            """,
            direct: """
            protocol Known: Named, Aged {}
            actor Clerk: Named, Aged {}
            struct User {}
            extension User: Named, Aged {}
            """
        ),
        Case(
            name: "a superclass among the parts, whose typealiases are the subclass's",
            aliased: """
            class Parent { typealias Alias = Tall }
            typealias Known = Named & Parent
            class Sub: Known {}
            struct User: Sub.Alias {}
            """,
            direct: """
            class Parent { typealias Alias = Tall }
            class Sub: Parent, Named {}
            struct User: Tall {}
            """
        ),
        Case(
            name: "a superclass among the parts of a member",
            aliased: """
            enum Shop {
                class Parent { typealias Alias = Tall }
                typealias Known = Named & Parent
            }
            class Sub: Shop.Known {}
            struct User: Sub.Alias {}
            """,
            direct: """
            enum Shop { class Parent { typealias Alias = Tall } }
            class Sub: Shop.Parent, Named {}
            struct User: Tall {}
            """
        ),
    ]

    /// The relationships of a text format, sorted, or the ends of the SVG's edges.
    private func relationships(
        _ source: String,
        _ format: DiagramFormat,
        extensions: ExtensionVisualization = .all,
        excluding excluded: [String]? = nil
    ) -> [String] {
        let configuration = Configuration(
            elements: ElementOptions(showExtensions: extensions),
            relationships: RelationshipOptions(
                inheritance: Relationship(label: "inherits", exclude: excluded),
                realize: Relationship(label: "conforms to", exclude: excluded)
            ),
            format: format
        )
        if format == .svg {
            let items = SyntaxStructure.create(from: source)?.substructure ?? []
            let graph = LayoutGraphBuilder.buildClassDiagram(from: items, configuration: configuration)
            return graph.edges.map { "\($0.sourceId) \($0.style) \($0.targetId)" }.sorted()
        }
        let lines = ClassDiagramGenerator().generateScript(for: source, with: configuration).text.split(separator: "\n")
        return lines.map(String.init).filter { $0.contains("inherits") || $0.contains("conforms to") }.sorted()
    }

    /// The edges of `deps --types`.
    private func dependencies(_ source: String, excluding excluded: [String]? = nil) throws -> [String] {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).swift")
        try source.write(to: file, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: file) }
        let configuration = Configuration(elements: ElementOptions(exclude: excluded))
        let edges = DependencyGraphGenerator().extractEdges(for: [file.path], mode: .types, with: configuration)
        return edges.map { "\($0.from) \($0.kind) \($0.toNode)" }.sorted()
    }

    @Test("each part is drawn as when it is written in the clause", arguments: cases, DiagramFormat.allCases)
    func parts(_ testCase: Case, format: DiagramFormat) {
        for extensions in [ExtensionVisualization.all, .merged] {
            let direct = relationships(Self.protocols + testCase.direct, format, extensions: extensions)
            #expect(!direct.isEmpty)
            #expect(relationships(Self.protocols + testCase.aliased, format, extensions: extensions) == direct)
        }
    }

    @Test("deps --types has an edge to each part", arguments: cases)
    func dependencyParts(_ testCase: Case) throws {
        let direct = try dependencies(Self.protocols + testCase.direct)
        #expect(!direct.isEmpty)
        #expect(try dependencies(Self.protocols + testCase.aliased) == direct)
    }

    @Test("excluding the typealias hides every part, and excluding a part hides that one", arguments: [
        ("Person", ["Tall"]), ("Everything", []), ("Aged", ["Named", "Tall"]),
    ])
    func excludes(pattern: String, left: [String]) throws {
        let source = Self.protocols + """
        typealias Person = Named & Aged
        typealias Everything = Person & Tall
        struct User: Everything {}
        """
        #expect(relationships(source, .plantuml, excluding: [pattern]) == left.map { "\($0) <|.. User : conforms to" })
        #expect(relationships(source, .svg, excluding: [pattern]) == left.map { "User inheritance \($0)" })
        #expect(try dependencies(source, excluding: [pattern]) == left.map { "User conforms \($0)" })
    }

    @Test("the nearest typealias of the name is the one that is split")
    func nearest() {
        let source = Self.protocols + """
        typealias Person = Named & Aged
        enum Shop {
            typealias Person = Tall & Aged
            struct Clerk: Person {}
        }
        struct User: Person {}
        """
        #expect(relationships(source, .plantuml) == [
            "Aged <|.. Shop.Clerk : conforms to", "Aged <|.. User : conforms to",
            "Named <|.. User : conforms to", "Tall <|.. Shop.Clerk : conforms to",
        ])
    }

    @Test("with a package, the typealias and its parts are those of the module that declares them")
    func package() throws {
        let modA = "public protocol Named {}\npublic protocol Aged {}\npublic typealias Person = Named & Aged"
        let modB = "import ModA\nprotocol Named {}\nstruct User: Person {}"
        let package = try TemporaryPackage([
            (name: "ModA", files: [(name: "A.swift", source: modA)]),
            (name: "ModB", files: [(name: "B.swift", source: modB)]),
            (name: "ModC", files: [(name: "C.swift", source: "import ModA\nstruct User: ModA.Person {}")]),
        ])
        defer { package.remove() }
        let script = DependencyGraphGenerator().generateScript(
            forPackage: package.description(), packageRoot: package.root, mode: .types, with: .default
        )
        let edges = script.text.split(separator: "\n").map(String.init).filter { $0.contains("-->") }
        #expect(edges == [
            "ModB.User --> Named : conforms", "ModB.User --> Aged : conforms",
            "ModC.User --> Named : conforms", "ModC.User --> Aged : conforms",
        ])
    }

    /// Swift rejects a cycle, but a diagram may be drawn of code that doesn't build.
    @Test("a cycle ends, and shared parts are not split again and again", .timeLimit(.minutes(1)))
    func cycleAndRepeats() {
        let cycle = "typealias One = Two & Named\ntypealias Two = One & Aged\nstruct User: One {}"
        #expect(relationships(Self.protocols + cycle, .plantuml) == [
            "Aged <|.. User : conforms to", "Named <|.. User : conforms to",
        ])
        let doubled = (1...60).map { "typealias A\($0) = A\($0 - 1) & A\($0 - 1)" }.joined(separator: "\n")
        let source = Self.protocols + "typealias A0 = Named & Aged\n\(doubled)\nstruct User: A60 {}"
        #expect(relationships(source, .svg) == ["User inheritance Aged", "User inheritance Named"])
    }
}
