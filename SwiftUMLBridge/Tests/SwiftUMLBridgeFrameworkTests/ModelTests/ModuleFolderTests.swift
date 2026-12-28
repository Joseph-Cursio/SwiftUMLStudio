@testable import SwiftUMLBridgeFramework
import Testing

/// `Foo` of three targets, one nearer the writer; the qualifier says which.
private let sameNamed: [PackageFiles.File] = [
    ("r/Sources/ModB/Foo.swift", "class Foo {}"),
    ("r/Sources/ModA/Foo.swift", "public class Foo { public class In {} }\npublic protocol Proto {}"),
    ("r/Sources/ModC/Foo.swift", "public class Foo { public class In {} }\npublic protocol Proto {}"),
    ("r/Sources/ModB/Sub.swift", """
        import ModA
        import ModC
        class SubA: ModA.Foo {}
        class SubC: ModC.Foo {}
        class DeepC: ModC.Foo.In {}
        struct Conforming: ModC.Proto {}
        extension ModC.Foo { func added() {} }
        """),
]

/// Read without `--package`, `ModA.Foo` means the `Foo` in the folder `ModA` of a package's
/// sources, where Swift could mean it.
@Suite("Without modules, a qualifier is read as a target's folder")
struct ModuleFolderTests {

    struct Case: CustomTestStringConvertible, Sendable {
        let label: String
        /// The file that declares `Foo`.
        var foo = "r/Sources/ModA/Foo.swift"
        var source = "public class Foo {}"
        /// The file that declares `class Sub: <written>`.
        var writer = "r/Sources/ModB/Sub.swift"
        var imports = "import ModA"
        var written = "ModA.Foo"
        /// Another file read.
        var beside: (path: String, source: String) = ("r/Sources/ModC/Main.swift", "struct Main {}")
        /// The folders with a `Package.swift`.
        var packages = ["r"]
        /// Whether `Sub`'s edge ends on that `Foo`.
        let isMeant: Bool
        var testDescription: String { label }
    }

    static let cases: [Case] = [
        Case(label: "in an imported target", isMeant: true),
        Case(label: "in a target's subfolder", foo: "r/Sources/ModA/Deep/Foo.swift", isMeant: true),
        Case(label: "in another package", foo: "co/Sources/ModA/Foo.swift", packages: ["r", "co"], isMeant: true),
        Case(label: "in src", foo: "r/src/ModA/Foo.swift", writer: "r/src/ModB/Sub.swift", isMeant: true),
        Case(label: "in a folder of its own named src", foo: "r/Sources/ModA/src/Foo.swift", isMeant: true),
        Case(
            label: "in a target spelled as Swift does not", foo: "r/Sources/my-lib/Foo.swift",
            imports: "import my_lib", written: "my_lib.Foo", isMeant: true
        ),
        Case(
            label: "in a target whose folder's accent is spelled apart", foo: "r/Sources/Cafe\u{301}/Foo.swift",
            imports: "import Caf\u{E9}", written: "Caf\u{E9}.Foo", isMeant: true
        ),
        Case(label: "from a scoped import", imports: "import class ModA.Foo", isMeant: true),
        Case(label: "of package access", source: "package class Foo {}", isMeant: true),
        Case(
            label: "internal, with @testable", source: "class Foo {}", writer: "r/Tests/ModATests/Sub.swift",
            imports: "@testable import ModA", isMeant: true
        ),
        Case(
            label: "from its own target, internal", source: "class Foo {}", writer: "r/Sources/ModA/Sub.swift",
            imports: "", isMeant: true
        ),
        Case(label: "not without the import", imports: "import ModC", isMeant: false),
        Case(label: "not internal to another target", source: "class Foo {}", isMeant: false),
        Case(
            label: "not private", source: "private class Foo {}", writer: "r/Sources/ModA/Sub.swift", imports: "",
            isMeant: false
        ),
        Case(label: "not in another target", foo: "r/Sources/ModD/Foo.swift", isMeant: false),
        Case(label: "not outside the sources", foo: "r/ModA/Foo.swift", isMeant: false),
        Case(label: "not in a deeper folder of the name", foo: "r/Sources/ModD/ModA/Foo.swift", isMeant: false),
        Case(
            label: "not in a folder named for an SDK module", foo: "r/Sources/Foundation/Foo.swift",
            imports: "import Foundation", written: "Foundation.Foo", isMeant: false
        ),
        Case(
            label: "not past a type named like the module",
            beside: ("r/Sources/ModB/ModA.swift", "enum ModA {}"), isMeant: false
        ),
        Case(label: "not in a project with no package", packages: [], isMeant: false),
        Case(
            label: "not in a checkout under src", foo: "src/MyApp/Core/Foo.swift",
            writer: "src/MyApp/UITests/Sub.swift", imports: "import MyApp", written: "MyApp.Foo", packages: [],
            isMeant: false
        ),
        Case(
            label: "not where Sources is one target's own folder",
            beside: ("r/Sources/main.swift", "struct Main {}"), isMeant: false
        ),
        Case(
            label: "not in a folder that imports its own name",
            beside: ("r/Sources/ModA/Bar.swift", "import ModA\nstruct Bar {}"), isMeant: false
        ),
        Case(
            label: "not where Sources holds a file with no type",
            beside: ("r/Sources/main.swift", "print(1)"), isMeant: false
        ),
        Case(
            label: "not in a folder with no type in the file that imports its name",
            beside: ("r/Sources/ModA/Exports.swift", "@_exported import ModA"), isMeant: false
        ),
        Case(
            label: "in a module whose file imports a type of its own",
            beside: ("r/Sources/ModA/Bar.swift", "import class ModA.Foo\nstruct Bar {}"), isMeant: true
        ),
        Case(
            label: "in a module whose documentation has samples",
            beside: ("r/Sources/ModA/Docs.docc/Sample.swift", "import ModA\nstruct Sample {}"), isMeant: true
        ),
        Case(
            label: "not in the writer's folder, named for a package it imports", source: "class Foo {}",
            writer: "r/Sources/ModA/Sub.swift", isMeant: false
        ),
        Case(
            label: "not in another package's target of the writer's own name", foo: "co/Sources/ModA/Foo.swift",
            writer: "r/Sources/ModA/Sub.swift", imports: "", packages: ["r", "co"],
            isMeant: false
        ),
        Case(
            label: "private, in the writer's own file", source: "enum Other {}", writer: "r/Sources/ModA/Foo.swift",
            imports: "private class Foo {}", isMeant: true
        ),
        Case(
            label: "not a test's type", foo: "r/Tests/ModA/Foo.swift", source: "class Foo {}",
            writer: "r/Sources/ModA/Sub.swift", imports: "", isMeant: false
        ),
    ]

    @Test("the type a qualified name means", arguments: cases, [false, true])
    func qualifiedName(_ layout: Case, reversed: Bool) throws {
        let package = try PackageFiles(packages: layout.packages)
        defer { package.remove() }
        let files: [PackageFiles.File] = [
            (layout.foo, layout.source), (layout.writer, "\(layout.imports)\nclass Sub: \(layout.written) {}"),
            layout.beside,
        ]
        let edges = try package.edges(reversed ? files.reversed() : files)
        #expect(edges == (layout.isMeant ? ["Sub -> \(layout.foo) Foo"] : []))
    }

    /// The same files, each of its module, as `--package` reads them, draw the same edges.
    @Test("the edges are those the package draws", arguments: [
        DiagramFormat.plantuml, .mermaid, .nomnoml,
    ])
    func sameAsWithPackage(format: DiagramFormat) throws {
        let package = try PackageFiles(packages: ["r"])
        defer { package.remove() }
        for files in [sameNamed, sameNamed.reversed()] {
            let packaged = try package.parsed(files)
            for item in packaged { item.setModule() }
            let configuration = Configuration(format: format)
            let withPackage = DiagramScript(items: packaged, configuration: configuration).text
                .split(separator: "\n").map(String.init).filter(isEdge)
            #expect(withPackage.count >= 5)
            #expect(try package.lines(files, format).filter(isEdge) == withPackage)
        }
    }

    /// Writers of equal imports share a memo in the text formats, but only one in ModA itself may
    /// name its internal type.
    @Test("a target's own writer and another's do not share an answer", arguments: [
        DiagramFormat.plantuml, .mermaid, .nomnoml,
    ], [false, true])
    func writersOfEqualImports(format: DiagramFormat, reversed: Bool) throws {
        let package = try PackageFiles(packages: ["r"])
        defer { package.remove() }
        var files: [PackageFiles.File] = [
            ("r/Sources/ModA/Foo.swift", "class Foo {}"),
            ("r/Sources/ModA/Own.swift", "class Own: ModA.Foo {}"),
            ("r/Sources/ModB/Other.swift", "class Other: ModA.Foo {}"),
        ]
        if reversed { files.reverse() }
        #expect(try package.edges(files) == ["Own -> r/Sources/ModA/Foo.swift Foo"])
        let lines = try package.lines(files, format).filter(isEdge)
        #expect(!lines.contains { $0.contains("ModA.Foo") && $0.contains("Own") })
        #expect(lines.contains { $0.contains("ModA.Foo") && $0.contains("Other") })
    }
}

/// Whether a line of any format draws an edge.
private func isEdge(_ line: String) -> Bool {
    ["<|", "<..", "+-", "-:>", "-->"].contains { line.contains($0) }
}

private extension SyntaxStructure {
    /// The module its file's folder is named for, as reading the package sets it.
    func setModule() {
        let parts = sourceLocation?.filePath.split(separator: "/") ?? []
        module = parts.lastIndex(of: "Sources").map { String(parts[$0 + 1]) }
        substructure?.forEach { $0.setModule() }
    }
}
