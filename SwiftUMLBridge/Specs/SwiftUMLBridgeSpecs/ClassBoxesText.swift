import Foundation
import Gherkin

/// The text of one class diagram in both formats, read for its boxes and what is in them.
struct ClassBoxesText {
    /// A member of a type, or the one row of a type with nothing in its box.
    struct Row: Equatable {
        let type: String
        /// `struct`, `class`, `extension` and so on.
        let kind: String
        /// As PlantUML writes it: `+total : Int`.
        let member: String
    }

    /// Each row, with what Mermaid writes for the member.
    private let plantUML: [Row]
    private let mermaid: [Row]

    init(plantUML: String, mermaid: String) {
        self.plantUML = Self.read(plantUML) { line in
            line.wholeMatch(of: /class "(.+)" as .+ << \(.+?\)(?: (\w+))? >>.* \{/).map { match in
                (String(match.1), String(match.2 ?? "class"))
            }
        }
        // The kind is on a line of its own.
        self.mermaid = Self.read(mermaid) { line in
            line.wholeMatch(of: /class .+\["(.+)"\] \{/).map { (String($0.1), "") }
        }
    }

    /// Every member of every type, in the order of the diagram. Fails if the formats differ in more
    /// than how they write a member and its type.
    func rows() throws -> [Row] {
        try expectEqual(
            rows: Self.names(mermaid.filter { !$0.member.hasPrefix("<<") }, in: Self.mermaidName),
            Self.names(plantUML.filter { !$0.member.isEmpty }, in: Self.plantUMLName),
            what: "The members in Mermaid, beside PlantUML's"
        )
        return plantUML
    }

    private static func names(_ rows: [Row], in name: (String) -> String) -> [[String]] {
        rows.filter { !$0.member.isEmpty }.map { row in
            // Mermaid writes the type parameters in the name.
            [row.type.components(separatedBy: "&lt;")[0], name(row.member)]
        }
    }

    /// `~{static} make async throws` is `~make`, and `-pin : String?` is `-pin`.
    private static func plantUMLName(_ member: String) -> String {
        let words = member.replacing("{static} ", with: "").split(separator: " ")
        return String(words.first ?? "")
    }

    /// `~make()$ async throws` is `~make`, and `-String? pin` is `-pin`.
    private static func mermaidName(_ member: String) -> String {
        if let method = member.firstMatch(of: /^(.)([^ ]+?)\(\)/) { return "\(method.1)\(method.2)" }
        let name = member.dropFirst().split(separator: " ").last ?? ""
        return "\(member.prefix(1))\(name.replacing("$", with: ""))"
    }

    private static func read(_ text: String, opened: (String) -> (name: String, kind: String)?) -> [Row] {
        var rows: [Row] = []
        var box: (name: String, kind: String)?
        var isEmpty = true
        for line in text.split(separator: "\n").map({ $0.trimmingCharacters(in: .whitespaces) }) {
            if let open = box {
                if line == "}" {
                    if isEmpty { rows.append(Row(type: open.name, kind: open.kind, member: "")) }
                    box = nil
                } else if !line.isEmpty {
                    rows.append(Row(type: open.name, kind: open.kind, member: line))
                    isEmpty = false
                }
            } else if let open = opened(line) {
                box = open
                isEmpty = true
            } else if line.hasSuffix("{") {
                // A box whose first line isn't known is listed by that line, and so fails the scenario.
                rows.append(Row(type: line, kind: "?", member: ""))
            }
        }
        return rows
    }
}
