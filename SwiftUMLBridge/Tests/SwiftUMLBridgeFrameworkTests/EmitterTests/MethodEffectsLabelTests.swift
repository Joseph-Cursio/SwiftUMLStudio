import Foundation
@testable import SwiftUMLBridgeFramework
import Testing

/// Every class diagram format shows a method's `async` and `throws` (#305). Only PlantUML did.
@Suite("Method effects in class diagrams")
struct MethodEffectsLabelTests {

    private static let source = """
        actor ImageCache {
            func plain() -> String { "async throws" }
            func warm() async {}
            func check() throws {}
            func load() async throws -> Int { 1 }
            func typed() throws(Failure) {}
            func each(_ body: () throws -> Void) rethrows {}
            static func make() async throws -> ImageCache { ImageCache() }
        }
        """

    /// The member lines of the one box in `text`, each without its indentation.
    private func members(_ text: String) -> [String] {
        text.split(separator: "\n").map { String($0.drop { $0 == " " }) }.filter { $0.hasPrefix("~") }
    }

    @Test("Mermaid writes them after the parentheses, and after the $ of a static method")
    func mermaid() {
        #expect(members(classDiagram(Self.source, .mermaid).text) == [
            "~plain()", "~warm() async", "~check() throws", "~load() async throws",
            "~typed() throws", "~each() throws", "~make()$ async throws",
        ])
    }

    @Test("Nomnoml writes them after the parentheses, and reads them back as part of the member")
    func nomnoml() throws {
        let graph = try NomnomlGraph(parsing: classDiagram(Self.source, .nomnoml).text)
        #expect(graph.nodes.first?.compartments.last == [
            "~plain()", "~warm() async", "~check() throws", "~load() async throws",
            "~typed() throws", "~each() throws", "~static make() async throws",
        ])
    }

    @Test("SVG and Studio's canvas write them after the parentheses")
    func layoutGraph() {
        let diagram = classDiagram(Self.source, .svg)
        #expect(diagram.layoutGraph?.nodes.first?.compartments.last?.items == [
            "~ plain()", "~ warm() async", "~ check() throws", "~ load() async throws",
            "~ typed() throws", "~ each() throws", "~ static make() async throws",
        ])
        #expect(diagram.text.contains(">~ load() async throws</text>"))
    }

    @Test("PlantUML writes them after the name, as before")
    func plantUML() {
        let lines = members(classDiagram(Self.source, .plantuml).text)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        #expect(lines == [
            "~plain", "~warm async", "~check throws", "~load async throws",
            "~typed throws", "~each throws", "~{static} make async throws",
        ])
    }

    /// `typename` holds a method's effects but a property's type, which may contain the same words.
    @Test("a property is not labelled", arguments: [DiagramFormat.mermaid, .nomnoml, .plantuml, .svg])
    func property(format: DiagramFormat) {
        let text = classDiagram("struct Job { var run: () async throws -> Void }", format).text
        #expect(text.components(separatedBy: "async throws").count == 2)
    }
}
