import Foundation
@testable import SwiftUMLBridgeFramework

/// A project whose files are written where a test needs them, and the parts of a state machine to put in them.
enum StateMachineProjectSample {
    static let phase = "enum Phase { case idle, running, done }"
    static let property = "var phase: Phase = .idle"
    static let step = """
        func step() {
            switch phase { case .idle: phase = .running; case .running: phase = .done; case .done: break }
        }
        """
    static let job = "class Job { \(property); \(step) }"

    static let whole = "Job.Phase high: [idle] running done; idle-running running-done"

    /// The machines of a project with `files`, by path, given as one folder.
    static func machines(in files: [String: String]) throws -> [StateMachineModel] {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("state-project-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        for (path, source) in files {
            let url = directory.appendingPathComponent(path)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            try source.write(to: url, atomically: true, encoding: .utf8)
        }
        return StateMachineGenerator().findCandidates(for: [directory.path])
    }

    /// Each machine as `Job.Phase high: idle, running; idle-running step`.
    static func summaries(of files: [String: String]) throws -> [String] {
        try machines(in: files).map { machine in
            let states = machine.states.map { $0.isInitial ? "[\($0.name)]" : $0.name }.joined(separator: " ")
            let transitions = machine.transitions.map { "\($0.from)-\($0.toState)" }.joined(separator: " ")
            return "\(machine.identifier) \(machine.confidence): \(states); \(transitions)"
        }
    }
}
