import ArgumentParser
import Foundation
import SwiftUMLBridgeFramework

enum ExtensionVisualizationFlag: EnumerableFlag {
    case hideExtensions
    case mergeExtensions
    case showExtensions
}

extension SwiftUMLBridgeCLI {
    struct ClassDiagramCommand: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "classdiagram",
            abstract: "Generate a class diagram from Swift sources",
            helpNames: [.short, .long]
        )

        @Option(
            help: """
                Path to custom configuration file \
                (otherwise searches for '.swiftumlbridge.yml' in current directory)
                """
        )
        var config: String?

        @Option(help: "Paths to source files to exclude. Takes precedence over arguments.")
        var exclude = [String]()

        @Option(help: "Output destination.")
        var output: ClassDiagramOutput?

        @Option(help: "Diagram format.")
        var format: DiagramFormat?

        @Option(help: "macOS SDK path, to show the types Swift infers (e.g. `$(xcrun --show-sdk-path -sdk macosx)`)")
        var sdk: String?

        @Option(help: """
            Path to a Package.swift directory. Activates module-aware mode: \
            each type is tagged with its SPM target and rendered with a \
            module stereotype. Overrides any positional `paths` arguments; \
            `--exclude` and the config file's `files` choose among its files.
            """)
        var package: String?

        /// Overrides `elements.showExtensions`, as `--format` overrides `format`; the last of
        /// several wins. With none, the config file decides, and without one too, extensions
        /// are drawn as their own boxes (#156).
        @Flag(
            exclusivity: .chooseLast,
            help: "Decide if/how Swift extensions appear in the diagram (overrides the config file)"
        )
        var extensionVisualization: ExtensionVisualizationFlag?

        @Flag(help: "Print what the run does on stderr, such as which config file it reads")
        var verbose: Bool = false

        @Argument(help: "Paths to Swift source files or directories")
        var paths = [String]()

        mutating func run() async throws {
            if verbose {
                BridgeLogger.shared.echo { FileHandle.standardError.write(Data(($0 + "\n").utf8)) }
            }
            var bridgeConfig = try ConfigurationLoader().load(config)

            if !exclude.isEmpty {
                bridgeConfig.files.exclude = exclude
            }

            switch extensionVisualization {
            case .hideExtensions:
                bridgeConfig.elements.showExtensions = ExtensionVisualization.hidden

            case .mergeExtensions:
                bridgeConfig.elements.showExtensions = .merged

            case .showExtensions:
                bridgeConfig.elements.showExtensions = .all

            case nil:
                break
            }

            if let format {
                bridgeConfig.format = format
            }

            BridgeLogger.shared.info("SDK: \(sdk ?? "no SDK path provided")")

            let presenter = output.reportingPresenter
            if let package {
                await presenter.present(script: try packageScript(at: package, with: bridgeConfig))
                return
            }
            await ClassDiagramGenerator().generate(
                for: try chosenFiles(honoring: bridgeConfig.files).map(\.path), with: bridgeConfig,
                presentedBy: presenter, sdkPath: sdk
            )
        }

        /// The diagram of the package at `path`, of the files in its targets that `configuration`
        /// chooses (#343).
        private func packageScript(at path: String, with configuration: Configuration) throws -> DiagramScript {
            let (root, description) = try path.loadedPackage()
            let chosen = description.choosingSources(
                honoring: configuration.files, packageRoot: root,
                in: FileManager.default.currentDirectoryPath
            )
            if configuration.files.include?.isEmpty == false || configuration.files.exclude?.isEmpty == false {
                BridgeLogger.shared.info("files of the package chosen by \(configuration.files.description)")
            }
            // A target in C has sources too.
            guard chosen.sourceFileToModuleMap(packageRoot: root).keys.contains(where: { $0.hasSuffix(".swift") })
            else { throw CLIError.noSwiftFiles }
            return ClassDiagramGenerator().generateScript(
                forPackage: chosen, packageRoot: root, with: configuration, sdkPath: sdk
            )
        }

        /// The files that `paths` and `fileOptions` choose, with a warning for each path to nothing.
        private func chosenFiles(honoring fileOptions: FileOptions) throws -> [URL] {
            let directory = FileManager.default.currentDirectoryPath
            // With includes, the paths aren't read.
            if fileOptions.include?.isEmpty != false { MissingPathReporter.report(paths, in: directory) }
            let files = FileCollector().getFiles(for: paths, in: directory, honoring: fileOptions)
            // The generator collects these paths again, and an empty list
            // means "the current directory" there — handing it one would
            // diagram every Swift file the paths and filters just ruled out.
            guard !files.isEmpty else { throw CLIError.noSwiftFiles }
            return files
        }
    }
}

extension ClassDiagramOutput: ExpressibleByArgument {}

extension DiagramFormat: ExpressibleByArgument {}
