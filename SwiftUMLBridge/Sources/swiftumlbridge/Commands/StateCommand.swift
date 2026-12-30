import ArgumentParser
import SwiftUMLBridgeFramework

extension SwiftUMLBridgeCLI {
    struct StateCommand: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "state",
            abstract: "Generate a state machine diagram from Swift enum state patterns",
            discussion: HelpNotes.mermaidForNomnomlAndSVG,
            helpNames: [.short, .long]
        )

        @Argument(help: "Paths to Swift source files or directories")
        var paths: [String] = []

        @Option(
            name: [.long, .customShort("s")],
            help: "State machine identifier as --list prints it, HostType.EnumType (e.g. TrafficLight.Color)"
        )
        var state: String?

        @Flag(
            name: [.long, .customShort("l")],
            help: "List candidate state machines and exit"
        )
        var list: Bool = false

        @OptionGroup var common: CommonDiagramOptions

        mutating func run() async throws {
            let bridgeConfig = try common.resolvedConfiguration()

            let sourcePaths = paths.isEmpty ? ["."] : paths
            let generator = StateMachineGenerator()

            if list || state == nil {
                printCandidates(generator.findCandidates(for: sourcePaths))
                return
            }

            guard let identifier = state else { return }

            let script = generator.generateScript(
                for: sourcePaths,
                stateIdentifier: identifier,
                with: bridgeConfig
            )

            if script.text.isEmpty {
                let matches = StateMachineGenerator.candidates(
                    named: identifier, in: generator.findCandidates(for: sourcePaths)
                )
                if matches.isEmpty { throw CLIError.stateCandidateNotFound(identifier: identifier) }
                throw CLIError.stateCandidateAmbiguous(
                    identifier: identifier, candidates: matches.map(\.identifier)
                )
            }

            try await common.output.present(script)
        }

        private func printCandidates(_ candidates: [StateMachineModel]) {
            if candidates.isEmpty {
                print("No state machine candidates found.")
                return
            }
            print("Candidate state machines:")
            for candidate in candidates {
                let transitions = candidate.transitions.count
                let plural = transitions == 1 ? "transition" : "transitions"
                print("  \(candidate.identifier) "
                    + "[\(candidate.confidence.rawValue), \(transitions) \(plural)]")
                for note in candidate.notes {
                    print("    ↳ \(note)")
                }
            }
            print("\nRun again with --state <identifier> to render one.")
        }
    }
}
