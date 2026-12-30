@testable import SwiftUMLBridgeFramework
import Testing

private typealias Fixture = NearestDirectoryFixture

/// Read without `--package`, a type in a package's `Tests` is not meant by code in a `Sources`, as no
/// source target imports a test target (#302), unless its file imports the type's or a test framework.
@Suite("Without modules, source code does not mean a test's type")
struct TestFolderTests {

    struct Case: CustomTestStringConvertible, Sendable {
        let label: String
        /// The file that declares `class Base`, the only one there is.
        let base: String
        /// The file that declares `class Sub: Base`.
        let writer: String
        var imports: [String] = []
        /// Another file read, which shows where the package's sources are.
        var beside = "/r/Sources/App/Main.swift"
        /// Whether `Sub`'s edge ends on that `Base`.
        let isMeant: Bool
        var testDescription: String { label }
    }

    static let cases: [Case] = [
        Case(
            label: "not from the package's sources", base: "/r/Tests/AppTests/Base.swift",
            writer: "/r/Sources/App/Sub.swift", isMeant: false
        ),
        Case(
            label: "not on relative paths", base: "Tests/AppTests/Base.swift", writer: "Sources/App/Sub.swift",
            beside: "Sources/App/Main.swift", isMeant: false
        ),
        Case(
            label: "not from another package", base: "/co/crypto/Tests/CryptoTests/Base.swift",
            writer: "/co/certs/Sources/X509/Sub.swift", beside: "/co/crypto/Sources/Crypto/Main.swift", isMeant: false
        ),
        Case(
            label: "not from a Source folder", base: "/r/Tests/AppTests/Base.swift",
            writer: "/r/Source/App/Sub.swift", beside: "/r/Source/App/Main.swift", isMeant: false
        ),
        Case(
            label: "not from the sources of a package among a test's fixtures",
            base: "/r/Tests/AppTests/Fixtures/Pkg/Tests/PkgTests/Base.swift",
            writer: "/r/Tests/AppTests/Fixtures/Pkg/Sources/Pkg/Sub.swift", isMeant: false
        ),
        Case(
            label: "not from a src folder", base: "/r/Tests/AppTests/Base.swift",
            writer: "/r/src/App/Sub.swift", beside: "/r/src/App/Main.swift", isMeant: false
        ),
        Case(
            label: "not from a srcs folder", base: "/r/Tests/AppTests/Base.swift",
            writer: "/r/srcs/App/Sub.swift", beside: "/r/srcs/App/Main.swift", isMeant: false
        ),
        Case(
            label: "not for an import of an SDK module that a folder of the tests is named for",
            base: "/r/Tests/AppTests/SwiftUI/Base.swift", writer: "/r/Sources/App/Sub.swift",
            imports: ["SwiftUI"], isMeant: false
        ),
        Case(
            label: "from the same test target", base: "/r/Tests/AppTests/Base.swift",
            writer: "/r/Tests/AppTests/Deep/Sub.swift", isMeant: true
        ),
        Case(
            label: "from another folder of the tests, which may be of one target",
            base: "/r/Tests/ModelsTests/Base.swift", writer: "/r/Tests/ViewsTests/Sub.swift",
            beside: "/r/Sources/Models/Main.swift", isMeant: true
        ),
        Case(
            label: "from benchmarks, whose import may name a target by its path", base: "/r/Tests/Support/Base.swift",
            writer: "/r/Benchmarks/Bench/Sub.swift", imports: ["SupportKit"], isMeant: true
        ),
        Case(
            label: "from another package's tests, in a checkout under src", base: "/me/src/r/Tests/Support/Base.swift",
            writer: "/me/src/r/Packages/Feed/Tests/FeedTests/Sub.swift", beside: "/me/src/r/Sources/App/Main.swift",
            isMeant: true
        ),
        Case(
            label: "from an app's code in a checkout under src", base: "/me/src/r/Tests/AppTests/Base.swift",
            writer: "/me/src/r/Demo/Sub.swift", beside: "/me/src/r/Sources/App/Main.swift", isMeant: true
        ),
        Case(
            label: "from a test runner in the sources, as RxSwift's AllTestz", base: "/r/Tests/RxTests/Base.swift",
            writer: "/r/Sources/AllTestz/Sub.swift", imports: ["XCTest"], isMeant: true
        ),
        Case(
            label: "from a test runner that imports Testing", base: "/r/Tests/RxTests/Base.swift",
            writer: "/r/Sources/AllTestz/Sub.swift", imports: ["Testing"], isMeant: true
        ),
        Case(
            label: "from a file that imports a package among the tests",
            base: "/r/Tests/Support/Sources/Test-Kit/Base.swift", writer: "/r/Sources/App/Sub.swift",
            imports: ["Test_Kit"], isMeant: true
        ),
        Case(
            label: "from a file that imports its target", base: "/r/Tests/Test-Support/Base.swift",
            writer: "/r/Sources/App/Sub.swift", imports: ["Test_Support"], isMeant: true
        ),
        Case(
            label: "from a file that imports it alone", base: "/r/Tests/Support/Base.swift",
            writer: "/r/Sources/App/Sub.swift", imports: ["class Support.Base"], isMeant: true
        ),
        Case(
            label: "from an app whose own folder is named Tests", base: "/r/Sources/App/Lab/Tests/Base.swift",
            writer: "/r/Sources/App/Sub.swift", isMeant: true
        ),
        Case(
            label: "from a project outside SwiftPM's layout", base: "/r/Tests/Base.swift",
            writer: "/r/App/Sub.swift", beside: "/r/App/Main.swift", isMeant: true
        ),
        Case(
            label: "from sources, when the tests are a type's own", base: "/r/Sources/App/Base.swift",
            writer: "/r/Tests/AppTests/Sub.swift", isMeant: true
        ),
        Case(
            label: "in a checkout under a folder named Tests", base: "/me/Tests/r/Sources/Lib/Base.swift",
            writer: "/me/Tests/r/Sources/App/Sub.swift", beside: "/me/Sources/Main.swift", isMeant: true
        ),
    ]

    @Test("a type in a test folder is meant", arguments: cases, [false, true])
    func testFolder(_ layout: Case, reversed: Bool) throws {
        let imports = layout.imports.map { "import \($0)\n" }.joined()
        let files: [Fixture.File] = [
            (layout.base, "class Base {}"), (layout.writer, "\(imports)class Sub: Base {}"),
            (layout.beside, "struct Main {}"),
        ]
        let edges = try Fixture.edges(reversed ? files.reversed() : files)
        #expect(edges == (layout.isMeant ? ["Sub -> Base"] : []))
    }

    /// swift-crypto's: `ASN1` is swift-asn1's, which is not read, and a test has one of its own.
    @Test("an extension of an outside type is not of a test's type of its name", arguments: [
        ExtensionVisualization.all, .merged,
    ])
    func extensionOfOutsideType(extensions: ExtensionVisualization) throws {
        let files: [Fixture.File] = [
            ("/r/Tests/CryptoTests/ASN1.swift", "struct ASN1 {}"),
            ("/r/Sources/Crypto/ASN1+Ed.swift", "import SwiftASN1\nextension ASN1 { struct Ed {} }"),
            ("/r/Sources/Crypto/Key.swift", "import SwiftASN1\nstruct Key {}"),
        ]
        let elements = ElementOptions(showExtensions: extensions)
        let graph = LayoutGraphBuilder.buildClassDiagram(
            from: try Fixture.parsed(files), configuration: Configuration(elements: elements, format: .svg)
        )
        let test = try #require(graph.nodes.first { $0.sourceLocation?.filePath.contains("/Tests/") == true })
        #expect(!graph.edges.contains { $0.sourceId == test.id || $0.targetId == test.id })
    }

    /// The conformance is read in the merged extension's own file, which holds nothing else.
    @Test("a merged extension's supertype is not a test's type of its name", arguments: [
        ExtensionVisualization.all, .merged,
    ], [DiagramFormat.svg, .plantuml, .mermaid, .nomnoml])
    func mergedConformance(extensions: ExtensionVisualization, format: DiagramFormat) throws {
        let files: [Fixture.File] = [
            ("/r/Sources/App/Source.swift", "struct Source {}"),
            ("/r/Sources/App/Source+Base.swift", "extension Source: Base {}"),
            ("/r/Tests/AppTests/Base.swift", "protocol Base {}"),
        ]
        let elements = ElementOptions(showExtensions: extensions)
        guard format != .svg else {
            #expect(try !Fixture.edges(files, elements).contains { $0.contains("Base") })
            return
        }
        #expect(try arrows(files, format, elements).isEmpty)
    }

    /// A type of the project's own is still found, however near the test's.
    @Test("a dependency's type is meant, past a nearer test's", arguments: [false, true])
    func dependencyPastTests(reversed: Bool) throws {
        let bases: [Fixture.File] = [
            ("/co/app/Tests/AppTests/Base.swift", "class Base {}"),
            ("/co/lib/Sources/Lib/Base.swift", "open class Base {}"),
        ]
        let files = (reversed ? bases.reversed() : bases)
            + [("/co/app/Sources/App/Sub.swift", "import Lib\nclass Sub: Base {}")]
        #expect(try Fixture.edges(files) == [reversed ? "Sub -> Base" : "Sub -> Base_1"])
    }

    /// The text formats write an end by its name, and `Base` is the test's box.
    @Test("no format draws the edge", arguments: [DiagramFormat.plantuml, .mermaid, .nomnoml])
    func formats(format: DiagramFormat) throws {
        let files: [Fixture.File] = [
            ("/r/Tests/AppTests/Base.swift", "class Base {}"),
            ("/r/Sources/App/Sub.swift", "import Lib\nclass Sub: Base {}"),
        ]
        #expect(try arrows(files, format).isEmpty)
        // The filter does find an arrow of this format, where there is one.
        let withImport: [Fixture.File] = [files[0], ("/r/Sources/App/Sub.swift", "import AppTests\nclass Sub: Base {}")]
        #expect(try arrows(withImport, format).count == 1)
    }

    /// Writers of equal imports share a memo in the text formats, which must not give a test's writer
    /// the candidates of a source file's, or the reverse, whichever is read first.
    @Test("a test's writer and a source file's do not share an answer", arguments: [
        DiagramFormat.plantuml, .mermaid, .nomnoml,
    ], [false, true])
    func writersOfEqualImports(format: DiagramFormat, reversed: Bool) throws {
        let files: [Fixture.File] = [
            ("/r/Sources/App/Sub.swift", "import Foundation\nclass Source: Base {}"),
            ("/r/Tests/AppTests/Base.swift", "class Base {}"),
            ("/r/Tests/AppTests/Sub.swift", "import Foundation\nclass Double: Base {}"),
        ]
        let arrows = try arrows(reversed ? files.reversed() : files, format)
        #expect(arrows.count == 1)
        #expect(arrows.first?.contains("Double") == true)
    }

    /// The lines that draw an edge to `Base`, which name both its ends.
    private func arrows(
        _ files: [Fixture.File], _ format: DiagramFormat, _ elements: ElementOptions = ElementOptions()
    ) throws -> [String] {
        try Fixture.lines(files, format, elements).filter { line in
            line.contains("Base") && ["Sub", "Source", "Double"].contains { line.contains($0) }
        }
    }
}
