import Foundation
import SwiftParser
import SwiftSyntax

internal extension String {
    mutating func appendAsNewLine(_ content: String) {
        append("\n\(content)")
    }
}

internal extension String {
    /// Escapes the XML special characters, and replaces the characters XML forbids, so the value
    /// is safe to embed in an SVG/XML text node.
    ///
    /// **Forbidden characters are replaced, not escaped.** XML 1.0's `Char` production admits
    /// TAB, LF and CR but no other C0 control, and neither U+FFFE nor U+FFFF, and a character
    /// reference to one (`&#x1;`) is rejected as well. So a C0 control becomes its Control
    /// Pictures glyph (U+0007 → `␇`), which keeps the label showing what was there, and U+FFFE
    /// and U+FFFF become U+FFFD. These used to pass through untouched, and a directory name
    /// holding an ESC, or a control character in a comment inside an `if` condition, made the
    /// whole SVG document malformed.
    ///
    /// **The walk is over Unicode scalars, not `Character`s.** The old chain of
    /// `replacingOccurrences` calls matched whole grapheme clusters, so a `<` or `&` followed by a
    /// combining mark (`<\u{301}`) did not match `"<"` and went out raw, which also broke the
    /// document.
    var xmlEscaped: String {
        var escaped = ""
        escaped.reserveCapacity(utf8.count)
        for scalar in unicodeScalars {
            switch scalar {
            case "&": escaped += "&amp;"
            case "<": escaped += "&lt;"
            case ">": escaped += "&gt;"
            case "\"": escaped += "&quot;"
            case "\t", "\n", "\r": escaped.unicodeScalars.append(scalar)
            case "\u{00}"..."\u{1F}": escaped.unicodeScalars.append(Unicode.Scalar(0x2400 + scalar.value) ?? "\u{FFFD}")
            case "\u{FFFE}", "\u{FFFF}": escaped.unicodeScalars.append("\u{FFFD}")
            default: escaped.unicodeScalars.append(scalar)
            }
        }
        return escaped
    }

    /// Replaces characters that conflict with nomnoml node syntax (`[`, `]`, `|`, `;`).
    var nomnomlEscaped: String {
        replacingOccurrences(of: "[", with: "(")
            .replacingOccurrences(of: "]", with: ")")
            .replacingOccurrences(of: "|", with: "/")
            .replacingOccurrences(of: ";", with: ",")
    }

    /// This string as a nomnoml node id, which a class diagram writes both as a declaration's
    /// `id=` and as an edge end `[…]` (#69). An ordinary Swift name comes back unchanged.
    ///
    /// nomnoml ends an `id=` value at a space or `>`, ends an edge end at `[`, `]`, `|`, `;` or a
    /// line break, takes `\` as an escape, trims an edge end, and reads one that starts with `<`
    /// as a classifier.
    ///
    /// - Whitespace around the name is dropped, as nomnoml drops it from an edge end.
    /// - A space inside it becomes a no-break space, which nomnoml keeps there and draws as a
    ///   space. An undeclared supertype has no declaration, so its box shows the id: a raw
    ///   identifier such as `` `Foo Bar` `` reads as written.
    /// - Each other such character, which only a raw identifier holds, becomes `%` and its UTF-8
    ///   bytes in hex, as in a URL: `` `a|b` `` is `` `a%7Cb` ``.
    /// - `%` and the no-break space are encoded too, so two names that differ by more than the
    ///   whitespace around them never share an id.
    var nomnomlIdentifier: String {
        var identifier = ""
        identifier.reserveCapacity(utf8.count)
        for scalar in trimmingCharacters(in: .whitespaces).unicodeScalars {
            if scalar == " " {
                identifier.unicodeScalars.append("\u{00A0}")
            } else if nomnomlIdentifierReserved.contains(scalar) {
                identifier += String(scalar).utf8.map { String(format: "%%%02X", $0) }.joined()
            } else {
                identifier.unicodeScalars.append(scalar)
            }
        }
        return identifier
    }
}

/// The characters `String.nomnomlIdentifier` encodes.
private let nomnomlIdentifierReserved = CharacterSet(charactersIn: "<>[]|;\\%")
    .union(.whitespacesAndNewlines)
    .union(.controlCharacters)

internal extension String {
    /// This type name without its generic arguments, wherever they stand in it: `Outer.Inner` for
    /// `Outer<Int>.Inner<String>`. The `>` of a `->` closes none, and what stands between backticks
    /// is part of a name. A name with a comment, or with whitespace left in it, is read by the parser. One
    /// with an unclosed `<` is left as it is.
    func removeAngleBracketsWithContent() -> String {
        guard contains("<") else { return self }
        var kept = ""
        var depth = 0
        var isInBackticks = false
        var previous: Character?
        for character in self {
            if character == "`" { isInBackticks.toggle() }
            if character == "<", !isInBackticks {
                depth += 1
            } else if character == ">", !isInBackticks, depth > 0, previous != "-" {
                depth -= 1
            } else if depth == 0 {
                kept.append(character)
            }
            previous = character
        }
        if contains("/*") || kept.contains(where: \.isWhitespace) {
            var parser = Parser(self)
            if let name = TypeSyntax.parse(from: &parser).extendedTypeName { return name }
        }
        return depth == 0 ? kept : self
    }

    func getAngleBracketsWithContent() -> String? {
        do {
            let regex = try NSRegularExpression(pattern: "\\<.*\\>")
            let results = regex.matches(in: self, range: NSRange(startIndex..., in: self))
            let result = results.compactMap { Range($0.range, in: self).map { String(self[$0]) } }
            return result.first
        } catch {
            print("invalid regex: \(error.localizedDescription)")
            return nil
        }
    }
}

internal extension String {
    /// Translate this glob pattern into an anchored regular-expression string
    /// (`^…$`): escape regex metacharacters, then expand `?`, `**/`, `**`, and `*`.
    ///
    /// **The escape happens before the anchors are added, and that ordering is the fix.** The
    /// class used to be `[.+(){\|]`, applied to the already-wrapped `^…$`, and it omitted
    /// `}`, `^` and `$` — every one of which is regex-special and glob-literal:
    ///
    /// | glob | old regex | |
    /// | --- | --- | --- |
    /// | `a}b` | `^a}b$` | **invalid** — ICU rejects a bare `}` |
    /// | `a^b` | `^a^b$` | valid, and **can never match**: two start anchors |
    /// | `a$b` | `^a$b$` | valid, and **can never match** |
    ///
    /// Adding them to the class is not enough on its own: applied after the wrap it would escape
    /// the anchors this function exists to add, and `\^…\$` matches a literal caret. So the
    /// escape now runs on `self` and the anchors are added to the escaped result.
    ///
    /// **`[` and `]` are deliberately still not escaped.** They are glob syntax, not accidents —
    /// `pathContainsGlobSyntax` lists `[` as one of the four characters that make a path a glob —
    /// and a glob character class `[abc]` is spelled the same way in a regex, so passing it
    /// through is what makes it work. An *unbalanced* `[` still produces an invalid pattern, and
    /// that is a malformed glob rather than a translation bug; `isMatching` below no longer
    /// treats one as a match.
    ///
    /// Known and unfixed: glob negation is `[!abc]` where regex wants `[^abc]`, so a negated
    /// class is read as a literal `!`. That is a semantic gap, not an invalid pattern, and it is
    /// left for its own change.
    ///
    /// Found by the SwiftInferProperties pipeline walk (subject 2), whose prediction for this
    /// function was written before the tool ran and named `[` — and explicitly guessed that `}`
    /// was harmless, which it is not.
    func globPatternToRegex() -> String {
        let escaped = replacingOccurrences(
            of: "[.+(){}^$\\\\|]",
            with: "\\\\$0",
            options: .regularExpression
        )
        return "^\(escaped)$"
            .replacingOccurrences(of: "?", with: "[^/]")
            .replacingOccurrences(of: "**/", with: "(.+/)?")
            .replacingOccurrences(of: "**", with: ".+")
            .replacingOccurrences(of: "*", with: "([^/]+)?")
    }

    /// Whether this string matches `searchPattern`, read as a glob.
    ///
    /// **A pattern that will not compile matches nothing, and used to match everything.** The
    /// guard read `else { return true }`, so a malformed glob — an unbalanced `[`, say — turned
    /// a filter the caller wrote to NARROW a set into one that admitted every candidate, with no
    /// diagnostic. Failing open is the wrong direction for a filter: the caller asked for less.
    ///
    /// It backs `elements.exclude`, the relationship excludes and `deps --exclude`, and already
    /// did when this was corrected (8fc0cde): a malformed pattern in any of them used to match
    /// every name, and now matches none.
    func isMatching(searchPattern: String) -> Bool {
        let pattern = searchPattern.globPatternToRegex()
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return false }
        return regex.firstMatch(in: self, options: [], range: NSRange(location: 0, length: utf16.count)) != nil
    }
}

internal extension String {
    mutating func addOrSkipMemberAccessLevelAttribute(
        for element: SyntaxStructure,
        basedOn configuration: Configuration
    ) {
        guard configuration.elements.showMemberAccessLevelAttribute == true else { return }
        guard let indicator = element.accessibility.indicator else { return }
        self += indicator
    }
}
