import ArgumentParser
import SwiftUMLBridgeFramework

enum CLIError: Error, CustomStringConvertible {
    case invalidEntry
    case stateCandidateNotFound(identifier: String)
    case stateCandidateAmbiguous(identifier: String, candidates: [String])
    case erModelNotFound
    case componentModelNotFound
    case noSwiftFiles
    case packageDirectoryNotFound(path: String)
    /// The directory `--package path` names holds no `Package.swift`, or `swift package describe`
    /// could not read it.
    case packageNotRead(path: String, reason: String)
    case invalidConfiguration(path: String, reason: String)

    var description: String {
        switch self {
        case .invalidEntry:
            return "Entry must be in the form 'TypeName.methodName', a nested type by its whole name "
                + "('Outer.Inner.methodName')"

        case .stateCandidateNotFound(let identifier):
            return "No state machine candidate '\(identifier)' was found in the sources."

        case let .stateCandidateAmbiguous(identifier, candidates):
            return "'\(identifier)' names \(candidates.count) state machines. "
                + "Use one of: \(candidates.joined(separator: ", "))."

        case .erModelNotFound:
            return "No persisted models (SwiftData @Model, Core Data, GRDB, SQLite.swift) were found in the sources."

        case .componentModelNotFound:
            return "No components were extracted from the SPM package. "
                + "Make sure `swift package describe` succeeds in the package directory."

        case .noSwiftFiles:
            return "No Swift files were found in the given paths or package, "
                + "or the files.include / files.exclude (--exclude) filters left none."

        case .packageDirectoryNotFound(let path):
            return "--package \(path): no such directory"

        case let .packageNotRead(path, reason):
            return "--package \(path): \(reason)"

        case let .invalidConfiguration(path, reason):
            return "--config \(path): \(reason)"
        }
    }
}

extension SwiftUMLBridgeCLI {
    struct SequenceCommand: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "sequence",
            abstract: "Generate a sequence diagram from a Swift entry point",
            discussion: HelpNotes.mermaidForNomnoml,
            helpNames: [.short, .long]
        )

        @Argument(help: "Paths to Swift source files or directories")
        var paths: [String] = []

        @Option(help: "Entry point as Type.method (e.g. MyClass.myMethod)")
        var entry: String

        @Option(help: "Max call depth (default: 3)")
        var depth: Int = 3

        @Option(help: "Reserved: accepted and ignored")
        // swiftlint:disable:next unused_declaration - declared so `--sdk` parses; it is ignored
        var sdk: String?

        @OptionGroup var common: CommonDiagramOptions

        mutating func run() async throws {
            let bridgeConfig = try common.resolvedConfiguration()

            let (entryType, entryMethod) = try entry.parsedEntryPoint()

            let sourcePaths = paths.isEmpty ? ["."] : paths
            let script = SequenceDiagramGenerator().generateScript(
                for: sourcePaths,
                entryType: entryType,
                entryMethod: entryMethod,
                depth: depth,
                with: bridgeConfig
            )

            await common.output.present(script)
            EntryNotFoundReporter.report(entry: entry, found: script.foundEntry)
        }
    }
}
