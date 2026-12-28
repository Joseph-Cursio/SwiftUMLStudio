import Foundation
@testable import SwiftUMLBridgeFramework

/// Files under a new directory that holds a `Package.swift` for each of `packages`. They are written
/// too, as what tells a module's folder from one that groups files is read from the disk.
struct PackageFiles {
    typealias File = NearestDirectoryFixture.File

    let root: String

    init(packages: [String]) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("folders-\(UUID().uuidString)")
        root = directory.path + "/"
        for package in packages {
            let folder = directory.appendingPathComponent(package)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data().write(to: folder.appendingPathComponent("Package.swift"))
        }
    }

    func remove() {
        try? FileManager.default.removeItem(atPath: root)
    }

    /// `files`, written in the directory, with their paths there.
    func placed(_ files: [File]) throws -> [File] {
        try files.map { file in
            let url = URL(fileURLWithPath: root + file.path)
            let folder = url.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data(file.source.utf8).write(to: url)
            return (root + file.path, file.source)
        }
    }

    /// The declarations of `files`, once written. One that declares nothing has none.
    func parsed(_ files: [File]) throws -> [SyntaxStructure] {
        try NearestDirectoryFixture.parsed(try placed(files).filter {
            SyntaxStructure.create(from: $0.source)?.substructure != nil
        })
    }

    /// Each edge of the class diagram as `Sub -> r/Sources/ModA/Foo.swift Foo`: its source's name,
    /// and its target's file and name.
    func edges(_ files: [File], _ elements: ElementOptions = ElementOptions()) throws -> [String] {
        let graph = LayoutGraphBuilder.buildClassDiagram(
            from: try parsed(files),
            configuration: Configuration(elements: elements, format: .svg)
        )
        let nodes = Dictionary(uniqueKeysWithValues: graph.nodes.map { ($0.id, $0) })
        return graph.edges.map { edge in
            let file = nodes[edge.targetId]?.sourceLocation?.filePath.dropFirst(root.count) ?? "?"
            return "\(nodes[edge.sourceId]?.label ?? "?") -> \(file) \(nodes[edge.targetId]?.label ?? "?")"
        }
    }

    func lines(
        _ files: [File], _ format: DiagramFormat, _ elements: ElementOptions = ElementOptions()
    ) throws -> [String] {
        DiagramScript(items: try parsed(files), configuration: Configuration(elements: elements, format: format))
            .text.split(separator: "\n").map(String.init)
    }
}
