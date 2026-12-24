import Foundation
import Gherkin
import SwiftParser
import SwiftSyntax
import SwiftUMLBridgeFramework

/// What one scenario has set up and found. Each scenario gets its own, and nothing in it is
/// shared, so scenarios can run in parallel.
final class BridgeWorld {
    private struct SourceFile {
        let name: String
        let text: String
    }

    /// The file `Given the Swift source:` writes, which the scenario has no need to name.
    private static let unnamedFile = "Source.swift"

    /// The files the `Given` steps wrote, in the order of the scenario.
    private var files: [SourceFile] = []
    /// What the generator found in `files`, once a step has asked.
    private var foundCandidates: [StateMachineModel]?
    /// The identifier of the candidate `its` means: the one a step named last.
    private var namedCandidate: String?

    /// `Given the Swift source:`.
    func write(_ text: String) throws {
        try write(text, to: Self.unnamedFile)
    }

    /// `Given the Swift file {string}:`. Code that doesn't parse fails the step: the parser would
    /// repair it, and the scenario would be about the repaired code, not the code it shows.
    func write(_ text: String, to name: String) throws {
        try expect(
            name.hasSuffix(".swift") && !name.contains("/"),
            "\"\(name)\" isn't the name of a Swift file, such as \"Job.swift\"."
        )
        try expect(!files.contains { $0.name == name }, "The scenario writes \(name) twice.")
        try expect(foundCandidates == nil, "The files were read already: every Given comes before the first Then.")
        try expect(
            !Parser.parse(source: text).hasError,
            "The Swift code doesn't parse, so the scenario would be about a repaired version of it."
        )
        files.append(SourceFile(name: name, text: text))
    }

    /// Every candidate `StateMachineGenerator` finds in the scenario's files, sorted by identifier
    /// as `swiftumlbridge state --list` prints them. The files are read once, from a temporary
    /// folder, in the order of the scenario.
    func candidates() throws -> [StateMachineModel] {
        if let foundCandidates { return foundCandidates }
        try expect(!files.isEmpty, "No Swift code yet: a scenario starts with \"Given the Swift source:\".")

        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("SwiftUMLBridgeSpecs-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        var paths: [String] = []
        for file in files {
            let url = folder.appendingPathComponent(file.name)
            try file.text.write(to: url, atomically: true, encoding: .utf8)
            paths.append(url.path)
        }
        let found = StateMachineGenerator().findCandidates(for: paths)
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
}
