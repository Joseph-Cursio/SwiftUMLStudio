import Foundation
import SwiftSyntax

/// Finds the state machines of a project, whose enum, property and code that assigns it may each be in a file
/// of their own (#320).
///
/// Each file is read on its own first, and leaves only outlines of what it declares. Then those with an
/// assignment to a property they can't tell the enum of are read again, each with the outlines of the types
/// that it needs (`StateMachineLookup`). So a project's files are never all in memory, and what one file tells
/// for certain doesn't change with what other files happen to have the same names.
enum StateMachineProject {
    /// What is kept of a file.
    struct File {
        let url: URL
        let scope: DeclarationScope
        /// The modules that it imports for the files that import its own.
        let reexports: Set<String>
        let found: [StateMachineAssignments]
        let open: [StateMachineOpenProperty]
        let outlines: [StateMachineOutline]
        /// The types that only the file itself sees.
        let hiddenTypes: Set<StateMachineOutline.Path>
        /// The outlines with what only the file itself sees. Empty if it has no `open` property.
        let ownOutlines: [StateMachineOutline]
    }

    /// The state machines in `files`, which are read in this order.
    static func candidates(in files: [URL]) -> [StateMachineCandidate] {
        let read = files.compactMap { url in
            (try? String(contentsOf: url, encoding: .utf8)).map { source in
                ParsingStack.run { file(at: url, with: source) }
            }
        }
        let lookup = StateMachineLookup(files: read)
        return StateMachineAssignments.candidates(of: read.indices.flatMap { index in
            assignments(in: index, of: read, with: lookup).map { home, assignments in
                (read[home].url.path, assignments)
            }
        })
    }

    /// What is kept of the file at `url`. Call it inside `ParsingStack.run`.
    static func file(at url: URL, with source: String) -> File {
        let tree = ParsingStack.parse(source, file: url)
        let (found, open) = StateMachineExtractor.assignments(in: tree)
        let outlines = StateMachineOutliner.outlines(of: tree)
        let ownOutlines = StateMachineOutliner.outlines(of: tree, includesHidden: true)
        return File(
            url: url,
            scope: DeclarationScope(
                filePath: url.path, module: nil, imports: ImportExtractor.importedModules(in: tree)
            ),
            reexports: ImportExtractor.reexportedModules(in: tree),
            found: found,
            open: open,
            outlines: outlines,
            hiddenTypes: Set(ownOutlines.flatMap(\.declared.keys)).subtracting(outlines.flatMap(\.declared.keys)),
            ownOutlines: open.isEmpty ? [] : ownOutlines
        )
    }

    /// The assignments in a file, read with what other files tell of the properties it leaves open, each with
    /// the file that declares the property. They are there once for each, if several do.
    private static func assignments(
        in index: Int, of files: [File], with lookup: StateMachineLookup
    ) -> [(home: Int, assignments: StateMachineAssignments)] {
        let file = files[index]
        let allNeeds = lookup.needs(of: index)
        var result = file.found.map { (home: index, assignments: $0) }
        guard !allNeeds.isEmpty, let source = try? String(contentsOf: file.url, encoding: .utf8) else {
            return result
        }
        // What the file tells for certain stays, but for where the machine starts. A guess doesn't.
        var replaced: [StateMachineOpenProperty] = []
        for needs in allNeeds {
            let read = ParsingStack.run {
                StateMachineExtractor.assignments(
                    in: ParsingStack.parse(source, file: file.url),
                    // The files that they are of were read before, and have given their notices.
                    with: needs.texts.map { ParsingStack.parse($0, recordsNotices: false) },
                    enums: needs.enums
                ).found
            }
            for need in needs.properties {
                let new = read.filter { $0.host == need.host && $0.property.name == need.property.name }
                // An enum with none of the assigned cases is another module's, with the name of the right one.
                if !new.isEmpty, !new.contains(where: \.hasCaseAssigned) { continue }
                let known = result.first { need.property.isAssigned(in: $0.assignments) }?.assignments
                if need.property.isCertain, !new.contains(where: { $0.cases == known?.cases }) { continue }
                if !replaced.contains(need.property) {
                    result.removeAll { need.property.isAssigned(in: $0.assignments) }
                    replaced.append(need.property)
                }
                result += new.map { (need.home, $0) }
            }
        }
        return result
    }
}

private extension StateMachineOpenProperty {
    func isAssigned(in assignments: StateMachineAssignments) -> Bool {
        assignments.host == host && assignments.property.name == name
    }
}
