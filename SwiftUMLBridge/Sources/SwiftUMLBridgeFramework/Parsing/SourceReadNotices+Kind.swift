import Foundation

extension SourceReadNotices {
    /// What a notice says was done with the source it names.
    public enum Kind: CaseIterable, Sendable {
        /// The parser reached `ParsingStack.maximumNestingLevel` and read nothing after it (#307).
        case restOfFileUnread
        /// Each `[` past `NestedSquareBrackets.limit` was read as a space, with its `]` (#148).
        case bracketsReadAsSpaces

        /// The kind of `notice`, one of a collector's or of `drain()`'s, or `nil` for other text.
        public init?(notice: String) {
            guard let kind = Self.allCases.first(where: { notice.hasSuffix(": \($0.message)") }) else { return nil }
            self = kind
        }

        /// What a notice of this kind says after its place.
        var message: String {
            switch self {
            case .restOfFileUnread:
                "code nested more than \(ParsingStack.maximumNestingLevel) levels deep, counting each `(`, `[`, `{`, "
                    + "generic `<` and `#if` around it. The rest of the file, from here on, was not read as "
                    + "code, so the types, calls and imports in it are missing from the diagram"

            case .bracketsReadAsSpaces:
                "a `[` nested more than \(NestedSquareBrackets.limit) deep in other `[`. It and each such `[` after "
                    + "it in the file were read as spaces, with their `]`, as each one doubles the time a parse takes"
            }
        }
    }

    /// Records a notice of `kind` about the UTF-8 `offset` in `source`, naming `file` when there is
    /// one: `<file>:<line>:<column>: <what was done>`.
    static func record(_ kind: Kind, file: URL?, source: String, offset: Int) {
        var line = 1
        var lineStart = 0
        for (position, byte) in source.utf8.prefix(offset).enumerated() where byte == UInt8(ascii: "\n") {
            line += 1
            lineStart = position + 1
        }
        // A column in UTF-8 bytes, as the compiler's diagnostics count it.
        let place = (file.map { "\($0.path):" } ?? "") + "\(line):\(offset - lineStart + 1)"
        record("\(place): \(kind.message)")
    }
}
