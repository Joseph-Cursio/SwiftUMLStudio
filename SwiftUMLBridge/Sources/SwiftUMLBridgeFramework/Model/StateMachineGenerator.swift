import Foundation

/// Generates state machine diagram scripts from Swift source files.
public struct StateMachineGenerator: StateMachineGenerating, Sendable {
    public init() {
        // Public because a struct's implicit initializer is internal; there is no state to set.
    }

    /// Find all candidate state machines across the given source files.
    ///
    /// - Parameter paths: Paths to Swift source files or directories.
    /// - Returns: `StateMachineModel`s sorted by `identifier`, which no two share.
    public func findCandidates(for paths: [String]) -> [StateMachineModel] {
        // A folder's files come in the order of the disk, which would show in the diagrams.
        let files = FileCollector().getFiles(for: paths).sorted { $0.path < $1.path }
        let candidates = files.flatMap { file in
            (try? String(contentsOf: file, encoding: .utf8)).map {
                StateMachineExtractor.candidates(in: $0, file: file)
            } ?? []
        }
        return StateMachineCandidate.models(of: candidates)
    }

    /// Generate a `StateScript` for a specific candidate.
    ///
    /// - Parameters:
    ///   - paths: Source paths to scan.
    ///   - stateIdentifier: What the candidate is called: see `candidates(named:in:)`.
    ///   - configuration: Diagram configuration (format, etc.).
    /// - Returns: A rendered `StateScript`, or `StateScript.empty` when none or several match.
    public func generateScript(
        for paths: [String],
        stateIdentifier: String,
        with configuration: Configuration = .default
    ) -> StateScript {
        let matches = Self.candidates(named: stateIdentifier, in: findCandidates(for: paths))
        guard let model = matches.first, matches.count == 1 else { return .empty }
        return StateScript(model: model, configuration: configuration)
    }

    /// The candidates that `name`, typed in or saved earlier, can mean: the one with that `identifier`,
    /// or else each that it could be the name of next to other machines. So `Job.Phase` means both
    /// `Job.Phase.download` and `Job.Phase.upload`, and a name saved when it had to be longer, or
    /// could be shorter, still finds its machine (#313). Names are matched as Swift reads them, so
    /// `` Lamp.`Light` `` finds `Lamp.Light` (#123).
    public static func candidates(named name: String, in candidates: [StateMachineModel]) -> [StateMachineModel] {
        let listed = listedIdentifier(name)
        if let exact = candidates.first(where: { $0.identifier == listed }) { return [exact] }
        return candidates.filter { $0.otherNames.contains(listed) }
    }

    /// `identifier`, a `"HostType.EnumType"` typed in or saved before names were read as Swift
    /// reads them, spelt as `findCandidates(for:)` lists it: `` `Lamp`.Light `` is `Lamp.Light` (#123).
    public static func listedIdentifier(_ identifier: String) -> String {
        identifier.canonicalDottedName
    }
}
