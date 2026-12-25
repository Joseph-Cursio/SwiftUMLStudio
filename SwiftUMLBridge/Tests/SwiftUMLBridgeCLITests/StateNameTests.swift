import Foundation
import Testing

/// `--state` with a name that two machines would have (#313).
@Suite("State machine names on the command line")
struct StateNameTests {
    private func run(_ name: String) throws -> (status: Int32, output: String) {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("swiftumlbridge-state-name-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = """
        enum Phase { case idle, done }
        final class Job {
            var upload: Phase = .idle
            var download: Phase = .idle
            func run() { upload = .done }
            func fetch() { download = .done }
        }
        """
        try source.write(to: directory.appendingPathComponent("Job.swift"), atomically: true, encoding: .utf8)
        return try runCLI(["state", ".", "--state", name, "--output", "consoleOnly"], in: directory)
    }

    @Test("a name of two machines is an error that lists them")
    func ambiguous() throws {
        let result = try run("Job.Phase")
        #expect(result.status != 0)
        #expect(result.output.contains(
            "'Job.Phase' names 2 state machines. Use one of: Job.Phase.download, Job.Phase.upload."
        ))
        #expect(!result.output.contains("@startuml"))
    }

    @Test("the whole name draws that machine alone")
    func whole() throws {
        let result = try run("Job.Phase.upload")
        #expect(result.status == 0)
        #expect(result.output.contains("run"))
        #expect(!result.output.contains("fetch"))
    }

    @Test("a name of no machine is still one that wasn't found")
    func unknown() throws {
        #expect(try run("Job.Mode").output.contains("No state machine candidate 'Job.Mode' was found"))
    }
}
