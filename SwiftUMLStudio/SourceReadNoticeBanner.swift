import SwiftUI
import SwiftUMLBridgeFramework

/// Shown above the diagram when a selected file was not read as written: the rest of it was left
/// out after code nested too deep to follow (#307), or its `[` nested too deep to parse in time were
/// read as spaces (#148). The diagram is still drawn, so without this nothing said so. Each kind of
/// notice has a banner of its own, as the two say opposite things about the rest of the file.
struct SourceReadNoticeBanner: View {
    let kind: SourceReadNotices.Kind
    /// Where each notice points, in the order the parsers found them.
    let places: [Place]

    /// The file, line and column a `SourceReadNotices` notice starts with,
    /// `<file>:<line>:<column>: <what was done>`.
    struct Place: Hashable {
        let file: String
        let line: Int
        let column: Int

        /// `nil` for a notice that does not start with a file, line and column.
        init?(notice: String) {
            guard let match = notice.prefixMatch(of: #/(?<file>.+):(?<line>\d+):(?<column>\d+): /#),
                  let lineNumber = Int(match.line), let columnNumber = Int(match.column) else { return nil }
            file = String(match.file)
            line = lineNumber
            column = columnNumber
        }

        /// `Grid.swift, line 2, column 25`.
        var label: String {
            "\(URL(fileURLWithPath: file).lastPathComponent), line \(line), column \(column)"
        }
    }

    var body: some View {
        NoticeBanner(systemImage: "text.badge.xmark", identifier: Self.identifier(for: kind)) {
            VStack(alignment: .leading, spacing: 4) {
                Text(Self.headline(for: kind)).font(.subheadline.bold())
                Text(Self.detail(for: kind))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ForEach(places, id: \.self) { place in
                    Text(place.label)
                        .font(.caption.monospaced())
                        .help(place.file)
                }
            }
            .textSelection(.enabled)
        }
    }

    static func identifier(for kind: SourceReadNotices.Kind) -> String {
        switch kind {
        case .restOfFileUnread: "unreadSourceNoticeBanner"
        case .bracketsReadAsSpaces: "sourceReadNoticeBanner"
        }
    }

    static func headline(for kind: SourceReadNotices.Kind) -> String {
        switch kind {
        case .restOfFileUnread: "Part of a file is missing from this diagram"
        case .bracketsReadAsSpaces: "Deeply nested brackets read as spaces"
        }
    }

    static func detail(for kind: SourceReadNotices.Kind) -> String {
        switch kind {
        case .restOfFileUnread:
            "Code is nested past the parser's limit at each place below. The rest of that file, from "
                + "there on, was not read as code, so the types, calls and imports in it are missing."

        case .bracketsReadAsSpaces:
            "Each [ nested past the parser's limit in other [, and the ] that closes it, "
                + "was read as a space, as each one doubles the time a parse takes. The code after "
                + "them is still read, but a type written that deep looks different, and a call "
                + "written that deep can be missing."
        }
    }

    /// The places to show for those of `notices` that are of `kind`, or `nil` when its banner should
    /// stay hidden: while a diagram is generating, and when no such notice names a place.
    static func places(
        for notices: [String], of kind: SourceReadNotices.Kind, isGenerating: Bool
    ) -> [Place]? {
        guard !isGenerating else { return nil }
        let named = notices.filter { SourceReadNotices.Kind(notice: $0) == kind }.compactMap(Place.init(notice:))
        return named.isEmpty ? nil : named
    }
}
