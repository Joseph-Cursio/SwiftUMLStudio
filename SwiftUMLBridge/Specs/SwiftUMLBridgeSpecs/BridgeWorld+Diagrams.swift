import Foundation
import Gherkin
import SwiftUMLBridgeFramework

extension BridgeWorld {
    // MARK: - Sequence diagrams

    /// The sequence diagram that `swiftumlbridge sequence --entry` draws, with `--depth` if there is
    /// a `depth`. An entry it can't find has an empty diagram, which would
    /// read as one that makes no calls, so that fails.
    func sequenceDiagram(from entry: String, in format: DiagramFormat, depth: Int? = nil) throws -> SequenceScript {
        let script = try sequenceScript(from: entry, in: format, depth: depth)
        try expect(script.foundEntry, "\(entry) is not an entry point.")
        return script
    }

    /// The text of that diagram in each format, by the format's name.
    func sequenceDiagrams(from entry: String, depth: Int? = nil) throws -> [(format: String, text: String)] {
        try BridgeSteps.textFormats.map { name, format in
            try (name, sequenceDiagram(from: entry, in: format, depth: depth).text)
        }
    }

    /// Whether `entry` names a method that a sequence diagram can start from.
    func findsEntry(_ entry: String) throws -> Bool {
        try sequenceScript(from: entry, in: .plantuml, depth: nil).foundEntry
    }

    /// Every entry point, as the app lists them.
    func entryPoints() throws -> [String] {
        try readFiles { paths, _ in SequenceDiagramGenerator().findEntryPoints(for: paths) }
    }

    private func sequenceScript(from entry: String, in format: DiagramFormat, depth: Int?) throws -> SequenceScript {
        guard let name = EntryPointName(entry) else {
            throw StepFailure("\"\(entry)\" isn't written as an entry point is, such as Job.start.")
        }
        var settings = Configuration.default
        settings.format = format
        return try readFiles { paths, _ in
            let generator = SequenceDiagramGenerator()
            guard let depth else {
                return generator.generateScript(
                    for: paths, entryType: name.type, entryMethod: name.method, with: settings
                )
            }
            return generator.generateScript(
                for: paths, entryType: name.type, entryMethod: name.method, depth: depth, with: settings
            )
        }
    }

    // MARK: - ER diagrams

    /// The text that `swiftumlbridge er` writes in `format`, which is empty if there are no entities.
    func entityDiagramText(in format: DiagramFormat) throws -> String {
        var settings = Configuration.default
        settings.format = format
        return try readFiles { paths, _ in ERDiagramGenerator().generateScript(for: paths, with: settings).text }
    }

    /// The ER diagram in both formats. Without entities there is none, which would read as one with no
    /// relationships, so that fails.
    func entityDiagram() throws -> EntityDiagramText {
        let plantUML = try entityDiagramText(in: .plantuml)
        try expect(!plantUML.isEmpty, "There are no entities.")
        return try EntityDiagramText(plantUML: plantUML, mermaid: entityDiagramText(in: .mermaid))
    }

    // MARK: - Files

    /// `Given the files:`.
    func list(_ paths: [String]) throws {
        try expectNotRead()
        try expect(listedFiles.isEmpty, "The scenario lists the files twice.")
        try expect(!hasSource, "The scenario has both Swift code and a list of files, and a step reads only one.")
        try expect(!paths.isEmpty, "The scenario lists no files.")
        try expect(Set(paths.map { $0.lowercased() }).count == paths.count, "The scenario lists a file twice.")
        for path in paths {
            let isInside = !path.hasPrefix("/") && !path.isEmpty && !path.components(separatedBy: "/").contains("..")
            try expect(isInside, "\"\(path)\" isn't the path of a file in the working directory.")
        }
        listedFiles = paths
    }

    /// The files that `swiftumlbridge classdiagram` reads when it is given `paths`, separated by
    /// spaces, under the scenario's configuration, sorted by path. A file that is read twice is
    /// listed twice.
    func filesRead(from paths: String) throws -> [String] {
        try expect(!listedFiles.isEmpty, "No files yet: a scenario starts with \"Given the files:\".")
        wereFilesRead = true
        return try withTemporaryFolder { folder in
            for path in listedFiles {
                let url = folder.appendingPathComponent(path)
                try FileManager.default.createDirectory(
                    at: url.deletingLastPathComponent(), withIntermediateDirectories: true
                )
                try Data().write(to: url)
            }
            let found = FileCollector().getFiles(
                for: paths.split(separator: " ").map(String.init), in: folder.path, honoring: configuration?.files
            )
            // A folder's files come back under its real path, and a file that was named as it was named.
            let names = found.map { url in
                let start = url.path.range(of: folder.lastPathComponent + "/")?.upperBound
                return start.map { String(url.path[$0...]) } ?? url.path
            }
            return names.sorted()
        }
    }
}
