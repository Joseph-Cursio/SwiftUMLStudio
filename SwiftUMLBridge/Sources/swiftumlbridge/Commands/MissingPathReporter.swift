import Foundation
import SwiftUMLBridgeFramework

/// Says on stderr which of the paths given to `classdiagram` name nothing, so a mistyped one shows
/// even if another path has files (#343).
enum MissingPathReporter {
    /// The warning lines for `paths` as typed, read from `directory`, or `""` when each is there.
    static func warnings(for paths: [String], in directory: String) -> String {
        FileCollector().missingPaths(among: paths, in: directory)
            .map { "warning: \($0): no such file or directory\n" }
            .joined()
    }

    /// Writes the warnings for `paths`, if any, to `report`, stderr by default.
    static func report(
        _ paths: [String],
        in directory: String,
        to report: (String) -> Void = { FileHandle.standardError.write(Data($0.utf8)) }
    ) {
        let text = warnings(for: paths, in: directory)
        if !text.isEmpty { report(text) }
    }
}
