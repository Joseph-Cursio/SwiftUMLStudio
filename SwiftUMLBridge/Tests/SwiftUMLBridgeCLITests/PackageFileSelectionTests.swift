import Foundation
import Testing

/// `classdiagram --package` with includes and excludes, which did nothing there (#343). Each run is
/// made by the built executable from a directory that holds the package `Pkg`, with a target `App`
/// of `Main` and `Mock`, a target `Core` of `Model`, a target `CLib` in C and a test target.
@Suite("CLI integration — file selection with --package")
struct PackageFileSelectionTests {
    /// A run, and the types it draws.
    struct Selection: CustomTestStringConvertible, Sendable {
        let testDescription: String
        /// Where it runs: `""` for the directory around the package.
        var directory = ""
        var config: String?
        let arguments: [String]
        let types: [String]
    }

    static let selections = [
        Selection(
            testDescription: "neither", arguments: ["--package", "Pkg"], types: ["Main", "Mock", "Model"]
        ),
        Selection(
            testDescription: "--exclude from inside the package", directory: "Pkg",
            arguments: ["--package", ".", "--exclude", "Sources/App/Mock.swift"], types: ["Main", "Model"]
        ),
        Selection(
            testDescription: "--exclude with a pattern",
            arguments: ["--package", "Pkg", "--exclude", "**/M??k.swift"], types: ["Main", "Model"]
        ),
        Selection(
            testDescription: "--exclude of a target's folder",
            arguments: ["--package", "Pkg", "--exclude", "Pkg/Sources/App"], types: ["Model"]
        ),
        Selection(
            testDescription: "files.exclude", config: "files:\n  exclude: [Pkg/Sources/Core]\n",
            arguments: ["--package", "Pkg"], types: ["Main", "Mock"]
        ),
        Selection(
            testDescription: "files.include", config: "files:\n  include: [Pkg/Sources/Core, \"**/Main.swift\"]\n",
            arguments: ["--package", "Pkg"], types: ["Main", "Model"]
        ),
        Selection(
            testDescription: "files.include with --exclude", config: "files:\n  include: [Pkg/Sources/App]\n",
            arguments: ["--package", "Pkg", "--exclude", "Pkg/Sources/App/Mock.swift"], types: ["Main"]
        ),
        Selection(
            testDescription: "a pattern that starts at the working directory, not the package",
            arguments: ["--package", "Pkg", "--exclude", "Sources/App"], types: ["Main", "Mock", "Model"]
        ),
    ]

    private static func makeProject() throws -> URL {
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("swiftumlbridge-package-files-\(UUID().uuidString)")
        let files = [
            "Package.swift": """
                // swift-tools-version:5.9
                import PackageDescription
                let package = Package(name: "Pkg", targets: [
                    .target(name: "App", dependencies: ["Core"]), .target(name: "Core"),
                    .target(name: "CLib"), .testTarget(name: "AppTests"),
                ])
                """,
            "Sources/App/Main.swift": "struct Main {}",
            "Sources/App/Mock.swift": "struct Mock {}",
            "Sources/Core/Model.swift": "public struct Model {}",
            "Sources/CLib/clib.c": "int answer(void) { return 42; }",
            "Sources/CLib/include/clib.h": "int answer(void);",
            "Tests/AppTests/AppTests.swift": "struct AppTests {}",
        ]
        for (path, contents) in files {
            let file = root.appendingPathComponent("Pkg").appendingPathComponent(path)
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            try contents.write(to: file, atomically: true, encoding: .utf8)
        }
        return root
    }

    private func run(_ selection: Selection) throws -> (status: Int32, output: String) {
        let root = try Self.makeProject()
        defer { try? FileManager.default.removeItem(at: root) }
        let directory = root.appendingPathComponent(selection.directory)
        if let config = selection.config {
            try config.write(
                to: directory.appendingPathComponent(".swiftumlbridge.yml"), atomically: true, encoding: .utf8
            )
        }
        return try runCLI(
            ["classdiagram"] + selection.arguments + ["--format", "mermaid", "--output", "consoleOnly"], in: directory
        )
    }

    @Test("Includes and excludes choose among the package's files", arguments: selections)
    func chosenTypes(selection: Selection) throws {
        let run = try run(selection)
        #expect(run.status == 0, "\(run.output)")
        let drawn = ["Main", "Mock", "Model"].filter { run.output.contains("class \($0)[") }
        #expect(drawn == selection.types, "\(run.output)")
    }

    @Test("Filters that leave no Swift file of the package are an error, whatever C or tests it has", arguments: [
        "Pkg/Sources", "**/*.swift",
    ])
    func nothingLeft(excluded: String) throws {
        let run = try run(Selection(
            testDescription: "", arguments: ["--package", "Pkg", "--exclude", excluded], types: []
        ))
        #expect(run.status != 0)
        #expect(run.output.contains("No Swift files"), "\(run.output)")
    }
}
