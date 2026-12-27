import Foundation
@testable import SwiftUMLBridgeFramework
import Testing

/// Paths that reach a file twice or reach nothing (#343).
@Suite("FileCollector — several paths")
struct FileCollectorPathsTests {
    /// A directory with `App/Main.swift`, `App/Sub/Home.swift` and `Tests/Tests.swift`, a link
    /// `Link` to `App`, a link `Main.swift` to `App/Main.swift` and a link `Broken` to nothing.
    private final class Project {
        let root: URL

        init() throws {
            let files = FileManager.default
            root = URL(fileURLWithPath: NSTemporaryDirectory())
                .appendingPathComponent("FileCollectorPaths-\(UUID().uuidString)")
            for path in ["App/Main.swift", "App/Sub/Home.swift", "Tests/Tests.swift"] {
                let file = root.appendingPathComponent(path)
                try files.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try "struct S {}".write(to: file, atomically: true, encoding: .utf8)
            }
            for (link, target) in [("Link", "App"), ("Main.swift", "App/Main.swift"), ("Broken", "Nothing")] {
                try files.createSymbolicLink(
                    atPath: root.appendingPathComponent(link).path, withDestinationPath: target
                )
            }
        }

        deinit { try? FileManager.default.removeItem(at: root) }

        func names(_ paths: [String]) -> [String] {
            FileCollector().getFiles(for: paths, in: root.path).map(\.lastPathComponent)
        }
    }

    @Test("A file that several paths reach comes back once", arguments: [
        ["App", "App/Main.swift"], ["App", "App/Sub"], ["App", "App"], ["App", "./App/"], ["App", "App/../App"],
        ["App", "Link"], ["App", "App/Sub", "App/Main.swift", "Link/Main.swift"],
    ])
    func overlapping(paths: [String]) throws {
        #expect(try Project().names(paths).sorted() == ["Home.swift", "Main.swift"])
    }

    @Test("It comes back where the first path has it, as that path spells it")
    func firstPathWins() throws {
        let project = try Project()
        #expect(project.names(["App/Main.swift", "Tests", "App"]) == ["Main.swift", "Tests.swift", "Home.swift"])
        let linked = FileCollector().getFiles(for: ["Link/Main.swift", "App"], in: project.root.path)
        #expect(linked.first?.path.hasSuffix("/Link/Main.swift") == true)
    }

    @Test("A link to a file is a file of its own, read once itself")
    func linkedFile() throws {
        let files = ["App/Main.swift", "Main.swift", "./Main.swift", "App"]
        #expect(try Project().names(files) == ["Main.swift", "Main.swift", "Home.swift"])
    }

    @Test("The working directory and a folder in it")
    func workingDirectory() throws {
        #expect(try Project().names([".", "App"]).sorted() == ["Home.swift", "Main.swift", "Tests.swift"])
    }

    @Test("A path to nothing has no files, and the others are read")
    func missing() throws {
        let project = try Project()
        #expect(project.names(["Nope"]).isEmpty)
        #expect(project.names(["Broken"]).isEmpty)
        #expect(project.names(["Nope", "Tests", "App/Nope.swift"]) == ["Tests.swift"])
    }

    @Test("The paths to nothing are named as written")
    func missingPaths() throws {
        let directory = try Project()
        let paths = ["App", "Nope", ".", "Link", "Main.swift", "Broken", "./App/Nope.swift", "/no/such/place", "/"]
        #expect(FileCollector().missingPaths(among: paths, in: directory.root.path)
            == ["Nope", "Broken", "./App/Nope.swift", "/no/such/place"])
    }

    @Test("Choosing a package's sources keeps all else about it")
    func choosingSources() {
        let core = SPMTargetDescription(
            name: "Core", kind: .library, path: "Sources/Core", sources: ["A.swift", "Sub/B.swift"],
            dependencies: ["Base"], enablesMemberImportVisibility: true
        )
        let package = SPMPackageDescription(name: "Pkg", targets: [core])
        let root = URL(fileURLWithPath: "/work/Pkg")
        func chosen(_ options: FileOptions?) -> SPMPackageDescription {
            package.choosingSources(honoring: options, packageRoot: root, in: "/work")
        }
        #expect(chosen(nil) == package)
        #expect(chosen(FileOptions()) == package)
        var filtered = SPMTargetDescription(
            name: "Core", kind: .library, path: "Sources/Core", sources: ["A.swift"],
            dependencies: ["Base"], enablesMemberImportVisibility: true
        )
        filtered.leftOutSources = ["Sub/B.swift"]
        #expect(chosen(FileOptions(exclude: ["Pkg/Sources/Core/Sub"]))
            == SPMPackageDescription(name: "Pkg", targets: [filtered]))
        #expect(chosen(FileOptions(include: ["**/B.swift"])).targets.map(\.sources) == [["Sub/B.swift"]])
    }
}
