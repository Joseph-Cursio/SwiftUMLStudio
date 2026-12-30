import Foundation
@testable import SwiftUMLBridgeFramework
import Testing

/// Past `ParsingStack.maximumNestingLevel` SwiftParser reads the rest of a file as unexpected
/// tokens, so every declaration after that point was missing from every diagram, and nothing said
/// so (#307). A notice now names the file and the place.
///
/// Each test binds a collector, so none adds to the process-wide list that `NestedSquareBracketTests`
/// checks.
@Suite("A file nested past the limit is named in a notice")
struct NestingLimitNoticeTests {
    private static func nested(_ open: String, _ inner: String, _ close: String, depth: Int = 300) -> String {
        String(repeating: open, count: depth) + inner + String(repeating: close, count: depth)
    }

    /// What `body` returns, and the notices of the parses it makes.
    private func collecting<Result>(_ body: () throws -> Result) rethrows -> (result: Result, notices: [String]) {
        let collector = SourceReadNoticeCollector()
        let result = try SourceReadNotices.$collector.withValue(collector, operation: body)
        return (result, collector.notices)
    }

    private func classDiagram(_ source: String) -> (result: String, notices: [String]) {
        collecting {
            ClassDiagramGenerator().generateScript(for: source, with: Configuration(format: .plantuml)).text
        }
    }

    private func withSourceFile(_ source: String, _ body: (URL) throws -> Void) throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("nesting-limit-\(UUID().uuidString).swift")
        try source.write(to: url, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: url) }
        try body(url)
    }

    /// The parser stops inside the 257th `(`, after `let x = ` and 257 `f(`.
    @Test("the notice names the file, and the line and column where the parser stopped")
    func place() throws {
        try withSourceFile("struct Before {}\nlet x = \(Self.nested("f(", "0", ")"))\nstruct After {}\n") { url in
            let (text, notices) = collecting {
                ClassDiagramGenerator().generateScript(for: [url.path], with: Configuration(format: .plantuml)).text
            }
            #expect(text.contains("as Before ") && !text.contains("as After "))
            #expect(notices.count == 1)
            let column = "let x = ".utf8.count + 257 * "f(".utf8.count + 1
            #expect(notices.first?.hasPrefix("\(url.path):2:\(column): code nested more than 256 levels deep") == true)
            #expect(notices.first.flatMap(SourceReadNotices.Kind.init(notice:)) == .restOfFileUnread)
        }
    }

    /// The parser gives up in a different place in its grammar for each of these.
    static let shapes: [(name: String, source: String)] = [
        ("call", "let x = " + nested("f(", "0", ")")),
        ("closure", "let x = " + nested("{ ", "0", " }")),
        ("tuple type", "let x: " + nested("(", "Int", ")")),
        ("tuple pattern", "let " + nested("(", "a", ")") + " = b"),
        ("type", nested("struct S { ", "let a = 1", " }")),
        ("function", nested("func f() { ", "g()", " }")),
        ("#if", nested("#if A\n", "let a = 1", "\n#endif\n")),
        ("tuple in generic arguments",
         "let x: " + nested("A<", nested("(", "Int", ")", depth: 10), ">", depth: 250)),
        ("interpolation", "let x = \"" + nested("\\(\"", "0", "\")") + "\""),
    ]

    @Test("whatever is nested, a file that loses what follows has one notice", arguments: shapes)
    func everyShape(name: String, source: String) {
        let (text, notices) = classDiagram(source + "\nstruct After {}\n")
        #expect(!text.contains("as After "), "\(name)")
        #expect(notices.map(SourceReadNotices.Kind.init(notice:)) == [.restOfFileUnread], "\(name)")
    }

    @Test("a file nested as deep as the limit has no notice, and one a level deeper has")
    func atTheLimit() {
        func notices(_ depth: Int) -> [String] {
            classDiagram("let x = \(Self.nested("f(", "0", ")", depth: depth))\nstruct After {}\n").notices
        }
        #expect(notices(256).isEmpty)
        #expect(notices(257).count == 1)
    }

    @Test("the line and column are right after lines that end in CRLF and hold multi-byte text")
    func multiByteText() {
        let notices = classDiagram("// é\r\nlet é = \(Self.nested("f(", "0", ")"))\r\n").notices
        let column = "let é = ".utf8.count + 257 * 2 + 1
        #expect(notices.first?.hasPrefix("2:\(column): ") == true, "\(notices)")
    }

    /// The cut `[` are written as spaces, which count as no level but keep every offset.
    @Test("a file with both a cut chain of [ and code past the limit has a notice for each")
    func bothKinds() {
        let chain = Self.nested("[", "1", "]", depth: 24)
        let (_, notices) = classDiagram("let y = \(chain)\nlet x = \(Self.nested("f(", "0", ")"))\nstruct After {}\n")
        #expect(notices.map(SourceReadNotices.Kind.init(notice:)) == [.bracketsReadAsSpaces, .restOfFileUnread])
        #expect(notices.last?.hasPrefix("2:\(8 + 257 * 2 + 1): ") == true, "\(notices)")
    }

    @Test("text that is no notice has no kind")
    func noKind() {
        #expect(SourceReadNotices.Kind(notice: "something else") == nil)
        #expect(SourceReadNotices.Kind(notice: "a.swift:1:2: something else") == nil)
    }

    @Test("every generator names the file")
    func everyGenerator() throws {
        let source = "struct S {\n    func run() { _ = \(Self.nested("f(", "0", ")")) }\n}\nstruct After {}\n"
        try withSourceFile(source) { url in
            let paths = [url.path]
            let generators: [(String, () -> Void)] = [
                ("sequence", { _ = SequenceDiagramGenerator().generateScript(
                    for: paths, entryType: "S", entryMethod: "run", with: .default
                )
                }),
                ("activity", { _ = ActivityDiagramGenerator().generateScript(
                    for: paths, entryType: "S", entryMethod: "run", with: .default
                )
                }),
                ("state", { _ = StateMachineGenerator().findCandidates(for: paths) }),
                ("er", { _ = ERDiagramGenerator().generateScript(for: paths) }),
                ("deps modules", { _ = DependencyGraphGenerator().generateScript(for: paths, mode: .modules) }),
                ("deps types", { _ = DependencyGraphGenerator().generateScript(for: paths, mode: .types) }),
            ]
            for (name, generate) in generators {
                let notices = collecting(generate).notices
                #expect(notices.count == 1 && notices.first?.hasPrefix(url.path + ":2:") == true, "\(name): \(notices)")
            }
        }
    }
}
