import Foundation
import Testing

/// What follows code nested more than 256 levels deep is in no diagram, and nothing said so. The CLI
/// now warns on stderr, naming the file, whatever the subcommand (#307).
@Suite("Code nested past the limit in the CLI")
struct NestingLimitCLITests {
    private func run(_ arguments: [String]) throws -> (status: Int32, output: String) {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("swiftumlbridge-nesting-limit-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = "struct Before {}\nlet x = " + String(repeating: "f(", count: 300) + "0"
            + String(repeating: ")", count: 300) + "\nstruct After {}\n"
        try source.write(to: directory.appendingPathComponent("Deep.swift"), atomically: true, encoding: .utf8)
        let result = try runCLI(arguments + ["--output", "consoleOnly"], in: directory)
        return (result.status, result.output)
    }

    private func warnings(in output: String) -> [Substring] {
        output.split(separator: "\n").filter { $0.hasPrefix("warning: ") }
    }

    @Test("a class diagram draws what came before, and warns once, naming the file")
    func classDiagram() throws {
        let result = try run(["classdiagram", ".", "--format", "plantuml"])
        #expect(result.status == 0)
        #expect(result.output.contains("as Before ") && !result.output.contains("as After "))
        let warnings = warnings(in: result.output)
        #expect(warnings.count == 1)
        #expect(warnings.first?.contains("Deep.swift:2:523: code nested more than 256 levels deep") == true)
    }

    @Test("a subcommand that finds nothing still warns")
    func warnsOnFailure() throws {
        let result = try run(["er", "."])
        #expect(result.status == 1)
        #expect(warnings(in: result.output).contains { $0.contains("Deep.swift:2:523: ") })
    }
}
