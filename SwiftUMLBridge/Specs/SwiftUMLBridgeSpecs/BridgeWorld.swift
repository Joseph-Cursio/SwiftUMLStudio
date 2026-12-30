import Foundation
import Gherkin
import SwiftParser
import SwiftSyntax
import SwiftUMLBridgeFramework

/// What one scenario has set up and found. Each scenario gets its own, and nothing in it is
/// shared, so scenarios can run in parallel.
final class BridgeWorld {
    private struct SourceFile {
        /// Its path in the scenario's folder.
        let name: String
        let text: String
        /// What the command is given: the file, or the bundle that it is in.
        let path: String
    }

    /// The file `Given the Swift source:` writes, which the scenario has no need to name.
    private static let unnamedFile = "Source.swift"

    /// The files the `Given` steps wrote, in the order of the scenario.
    private var files: [SourceFile] = []
    /// The settings `Given the configuration:` gave, or `nil` for the defaults.
    private(set) var configuration: Configuration?
    /// Whether a step has read `files`, after which nothing can be added to what was read.
    var wereFilesRead = false
    /// What the generator found in `files`, once a step has asked.
    private var foundCandidates: [StateMachineModel]?
    /// The files `Given the files:` listed, by their paths in the working directory.
    var listedFiles: [String] = []
    /// The identifier of the candidate `its` means: the one a step named last.
    private var namedCandidate: String?
    /// The component diagram of `files`, once a step has asked.
    var foundComponents: ComponentDiagramText?

    /// Whether a `Given` step wrote Swift code.
    var hasSource: Bool { !files.isEmpty }

    /// `Given the Swift source:`.
    func write(_ text: String) throws {
        try write(text, to: Self.unnamedFile)
    }

    /// `Given the Swift file {string}:`. Code that doesn't parse fails the step: the parser would
    /// repair it, and the scenario would be about the repaired code, not the code it shows.
    func write(_ text: String, to name: String) throws {
        try expect(
            name.hasSuffix(".swift") && Self.isInside(name),
            "\"\(name)\" isn't the name of a Swift file, such as \"Job.swift\" or \"Jobs/Job.swift\"."
        )
        // Two names that differ only in their case are one file on a Mac.
        try expect(
            !files.contains { $0.name.lowercased() == name.lowercased() }, "The scenario writes \(name) twice."
        )
        try expectNoListedFiles()
        try expectNotRead()
        try expect(
            !Parser.parse(source: text).hasError,
            "The Swift code doesn't parse, so the scenario would be about a repaired version of it."
        )
        files.append(SourceFile(name: name, text: text, path: name))
    }

    /// `Given the Core Data model {string}:`. XML that isn't well formed fails the step, as the
    /// command would leave the model out without saying so.
    func write(model text: String, to name: String) throws {
        try expect(
            name.hasSuffix(".xcdatamodeld") && !name.contains("/"),
            "\"\(name)\" isn't the name of a Core Data model, such as \"School.xcdatamodeld\"."
        )
        try expect(
            !files.contains { $0.path.lowercased() == name.lowercased() }, "The scenario writes \(name) twice."
        )
        try expectNoListedFiles()
        try expectNotRead()
        try expect(XMLParser(data: Data(text.utf8)).parse(), "The model isn't well-formed XML.")
        let version = name.replacing(".xcdatamodeld", with: ".xcdatamodel")
        files.append(SourceFile(name: "\(name)/\(version)/contents", text: text, path: name))
    }

    private func expectNoListedFiles() throws {
        try expect(
            listedFiles.isEmpty, "The scenario has both Swift code and a list of files, and a step reads only one."
        )
    }

    /// Whether `path` is that of a file in the folder it starts from, written in the one plain way.
    static func isInside(_ path: String) -> Bool {
        !path.hasPrefix("/") && !path.isEmpty
            && Set(path.components(separatedBy: "/")).isDisjoint(with: [".", ".."])
    }

    /// `Given the configuration:`. It is read as `--config` reads a file, so YAML the CLI would
    /// refuse fails the step.
    func configure(_ yaml: String) throws {
        try expect(configuration == nil, "The scenario gives the configuration twice.")
        try expectNotRead()
        configuration = try withTemporaryFolder { folder in
            let url = folder.appendingPathComponent("configuration.yml")
            try yaml.write(to: url, atomically: true, encoding: .utf8)
            return try ConfigurationProvider().loadConfiguration(at: url)
        }
    }

    /// The class diagram of the scenario's files that `swiftumlbridge classdiagram` writes in
    /// `format`, under the scenario's configuration, which also chooses among the files as there.
    func classDiagram(in format: DiagramFormat) throws -> ClassDiagramText {
        var settings = configuration ?? .default
        settings.format = format
        let text = try readFiles { paths, folder in
            let chosen = FileCollector().getFiles(for: paths, in: folder.path, honoring: settings.files)
            // The generator would read the current directory instead.
            try expect(!chosen.isEmpty, "The configuration leaves out every file.")
            return ClassDiagramGenerator().generateScript(for: chosen.map(\.path), with: settings).text
        }
        return ClassDiagramText(text: text)
    }

    /// Every candidate `StateMachineGenerator` finds in the scenario's files, sorted by identifier
    /// as `swiftumlbridge state --list` prints them. The files are read once.
    func candidates() throws -> [StateMachineModel] {
        if let foundCandidates { return foundCandidates }
        let found = try readFiles { paths, _ in StateMachineGenerator().findCandidates(for: paths) }
        foundCandidates = found
        return found
    }

    /// The one candidate called `identifier`, which `its` means from here on.
    func nameCandidate(_ identifier: String) throws -> StateMachineModel {
        let found = try candidates()
        let matches = found.filter { $0.identifier == identifier }
        guard let candidate = matches.first, matches.count == 1 else {
            let list = found.map(\.identifier).joined(separator: ", ")
            throw StepFailure(
                "\(matches.isEmpty ? "No" : "More than one") candidate is called \(identifier). "
                    + "The candidates are: \(list.isEmpty ? "none" : list)."
            )
        }
        namedCandidate = identifier
        return candidate
    }

    /// The candidate a step named last, for a step that says `its`.
    func candidateNamedLast() throws -> StateMachineModel {
        guard let namedCandidate else {
            throw StepFailure(
                "\"its\" means no candidate yet: name one first, with \"the candidate … has … confidence\"."
            )
        }
        return try nameCandidate(namedCandidate)
    }

    func expectNotRead() throws {
        try expect(!wereFilesRead, "The files were read already: every Given comes before the first Then.")
    }

    /// What `read` makes of the scenario's files, given their paths, in the order of the scenario,
    /// and the temporary folder they are in.
    func readFiles<Result>(_ read: ([String], URL) throws -> Result) throws -> Result {
        try expect(!files.isEmpty, "No Swift code yet: a scenario starts with \"Given the Swift source:\".")
        wereFilesRead = true
        return try withTemporaryFolder { folder in
            let paths = try files.map { file in
                let url = folder.appendingPathComponent(file.name)
                try FileManager.default.createDirectory(
                    at: url.deletingLastPathComponent(), withIntermediateDirectories: true
                )
                try file.text.write(to: url, atomically: true, encoding: .utf8)
                return folder.appendingPathComponent(file.path).path
            }
            return try read(paths, folder)
        }
    }

    /// What `use` makes of a folder of its own, which is gone afterwards.
    func withTemporaryFolder<Result>(_ use: (URL) throws -> Result) throws -> Result {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("SwiftUMLBridgeSpecs-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        return try use(folder)
    }
}
