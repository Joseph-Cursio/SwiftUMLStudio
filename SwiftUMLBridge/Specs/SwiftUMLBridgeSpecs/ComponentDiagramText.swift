import Foundation
import Gherkin

/// The text of one component diagram in both formats, read for its components and arrows.
struct ComponentDiagramText {
    struct Box: Equatable {
        let name: String
        /// `library`, `executable` or `test`, which only PlantUML writes.
        var kind = ""
        var provided: [String] = []
    }

    /// What one format writes.
    struct Drawing {
        var boxes: [Box] = []
        /// Every line outside the boxes, but for those every diagram has, as `App > Net` if it is an
        /// arrow. One of a kind not known here is listed too, and fails every step on components.
        var arrows: [[String]] = []
    }

    let plantUML: Drawing
    let mermaid: Drawing

    init(plantUML: String, mermaid: String) {
        self.plantUML = Self.read(plantUML, closing: "}", type: /\[(.+)\]/, arrow: "..>") { line in
            line.wholeMatch(of: /component "(.+)" as \S+(?: <<(.+)>>)? \{/).map { match in
                Box(name: String(match.1), kind: String(match.2 ?? ""))
            }
        }
        self.mermaid = Self.read(mermaid, closing: "end", type: /\S+\["(.+)"\]/, arrow: "-.->") { line in
            line.wholeMatch(of: /subgraph \S+\["(.+)"\]/).map { Box(name: String($0.1)) }
        }
    }

    /// Every component, in the order of the diagram. Fails if the formats differ in more than the
    /// kinds, which Mermaid leaves out.
    func components() throws -> [Box] {
        let unknown = (plantUML.arrows + mermaid.arrows).filter { $0.count != 2 }.map { $0.joined() }
        try expect(unknown.isEmpty, "The diagram has lines the step can't read: \(unknown.joined(separator: " / "))")
        func rows(_ drawing: Drawing) -> [[String]] { drawing.boxes.map { [$0.name] + $0.provided } }
        try expectEqual(rows: rows(mermaid), rows(plantUML), what: "The components in Mermaid, beside PlantUML's")
        return plantUML.boxes
    }

    private static func read(
        _ text: String,
        closing: String,
        type: Regex<(Substring, Substring)>,
        arrow: String,
        opened: (String) -> Box?
    ) -> Drawing {
        var drawing = Drawing()
        var box: Box?
        for line in text.split(separator: "\n").map({ $0.trimmingCharacters(in: .whitespaces) }) {
            if var open = box {
                if line == closing {
                    drawing.boxes.append(open)
                    box = nil
                } else {
                    open.provided.append(line.wholeMatch(of: type).map { String($0.1) } ?? line)
                    box = open
                }
            } else if let open = opened(line) {
                box = open
            } else if !["@startuml", "@enduml", "flowchart TD"].contains(line) {
                drawing.arrows.append(line.components(separatedBy: " \(arrow) "))
            }
        }
        // A box that isn't closed is listed by its name.
        if let box { drawing.arrows.append([box.name]) }
        return drawing
    }
}
