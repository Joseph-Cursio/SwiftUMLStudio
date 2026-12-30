import Foundation
import Gherkin
import SwiftUMLBridgeFramework

extension BridgeWorld {
    // MARK: - Activity diagrams

    /// The activity diagram that `swiftumlbridge activity --entry` draws, in both formats. An entry it
    /// can't find has an empty diagram, which would read as a method that does nothing, so that fails.
    func activityDiagram(of entry: String) throws -> ActivityDiagramText {
        let scripts = try BridgeSteps.textFormats.map { _, format in try activityScript(of: entry, in: format) }
        try expect(scripts.allSatisfy(\.foundEntry), "\(entry) is not an entry point.")
        return ActivityDiagramText(plantUML: scripts[0].text, mermaid: scripts[1].text)
    }

    private func activityScript(of entry: String, in format: DiagramFormat) throws -> ActivityScript {
        guard let name = EntryPointName(entry) else {
            throw StepFailure("\"\(entry)\" isn't written as an entry point is, such as Job.start.")
        }
        var settings = Configuration.default
        settings.format = format
        return try readFiles { paths, _ in
            ActivityDiagramGenerator().generateScript(
                for: paths, entryType: name.type, entryMethod: name.method, with: settings
            )
        }
    }

    // MARK: - Dependency graphs

    /// The graph that `swiftumlbridge deps` draws in `format`, or `deps --modules`, under the
    /// scenario's configuration.
    func dependencyGraph(of mode: DepsMode, in format: DiagramFormat) throws -> DependencyGraphText {
        var settings = configuration ?? .default
        settings.format = format
        let text = try readFiles { paths, _ in
            DependencyGraphGenerator().generateScript(for: paths, mode: mode, with: settings).text
        }
        return DependencyGraphText(text: text)
    }

    // MARK: - Packages

    /// The diagram that `swiftumlbridge component --package` draws of the scenario's files, one of
    /// which is a Package.swift, in both formats. The files are read once, as each reading runs
    /// `swift package`, which takes a while and leaves files in the temporary folder.
    func componentDiagram() throws -> ComponentDiagramText {
        if let foundComponents { return foundComponents }
        let texts = try readPackage { package, folder in
            BridgeSteps.textFormats.map { _, format in
                var settings = Configuration.default
                settings.format = format
                return ComponentDiagramGenerator().generateScript(
                    forPackage: package, packageRoot: folder, with: settings
                ).text
            }
        }
        let diagram = ComponentDiagramText(plantUML: texts[0], mermaid: texts[1])
        foundComponents = diagram
        return diagram
    }

    /// What `read` makes of the package that the scenario's files are, and of its folder.
    private func readPackage<Result>(_ read: (SPMPackageDescription, URL) throws -> Result) throws -> Result {
        try readFiles { paths, folder in
            try expect(
                paths.contains(folder.appendingPathComponent("Package.swift").path),
                "The scenario has no \"Given the Swift file \"Package.swift\":\"."
            )
            return try read(SPMPackageReader.describe(at: folder), folder)
        }
    }
}
