import Foundation
@testable import SwiftUMLBridgeFramework
import Testing

@Suite("ERDiagramGenerator dispatches .xcdatamodeld to CoreDataModelExtractor")
struct ERDiagramGeneratorCoreDataDispatchTests {

    private func bundlePath(_ name: String) -> String {
        let testFile = URL(fileURLWithPath: #filePath)
        return testFile
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("TestFixtures/SampleProject/CoreData")
            .appendingPathComponent(name)
            .path
    }

    @Test("generateScript with a .xcdatamodeld path produces non-empty script")
    func dispatchToCoreData() throws {
        let path = bundlePath("Bookstore.xcdatamodeld")
        let script = ERDiagramGenerator().generateScript(for: [path], with: .default)
        #expect(script.text.isEmpty == false)
        #expect(script.text.contains("Author"))
        #expect(script.text.contains("Book"))
    }

    /// Core Data's `books`, which comes first, doesn't say that `author` is its inverse. SwiftData's does.
    @Test("a relationship that both Core Data and SwiftData have is drawn once, also from the other side")
    func relationshipInBoth() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("er341-\(UUID().uuidString)")
        let version = folder.appendingPathComponent("Shop.xcdatamodeld/Shop.xcdatamodel")
        try FileManager.default.createDirectory(at: version, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try """
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <model type="com.apple.IDECoreDataModeler.DataModel" documentVersion="1.0">
                <entity name="Author" representedClassName="Author">
                    <relationship name="books" toMany="YES" destinationEntity="Book"/>
                </entity>
                <entity name="Book" representedClassName="Book"/>
            </model>
            """.write(to: version.appendingPathComponent("contents"), atomically: true, encoding: .utf8)
        let file = folder.appendingPathComponent("Models.swift")
        try """
            @Model final class Book { @Relationship(inverse: \\Author.books) var author: Author? }
            @Model final class Author { var books: [Book] }
            """.write(to: file, atomically: true, encoding: .utf8)
        var configuration = Configuration.default
        configuration.format = .mermaid
        let paths = [folder.appendingPathComponent("Shop.xcdatamodeld").path, file.path]
        let text = ERDiagramGenerator().generateScript(for: paths, with: configuration).text
        let lines = text.components(separatedBy: "\n").filter { $0.contains("--") }
        #expect(lines.count == 1, "\(lines)")
        #expect(lines.first?.hasSuffix(": books") == true, "\(lines)")
    }

    @Test("generateScript renders Mermaid erDiagram for Core Data input")
    func mermaidForCoreData() throws {
        let path = bundlePath("Bookstore.xcdatamodeld")
        var configuration = Configuration.default
        configuration.format = .mermaid
        let script = ERDiagramGenerator().generateScript(for: [path], with: configuration)
        #expect(script.text.contains("erDiagram"))
        #expect(script.text.contains("Author"))
        #expect(script.text.contains("Book"))
    }
}
