import Gherkin

/// The text of one ER diagram in both formats, read for its entities and relationships.
struct EntityDiagramText {
    /// A row of an entity's box, or the one row of an entity with nothing in it.
    struct Column: Equatable {
        let entity: String
        let name: String
        let type: String
        /// `PK`, `UK` or `transient`, or empty.
        let marker: String
    }

    /// What one format writes.
    struct Drawing {
        var columns: [Column] = []
        /// Every line outside the boxes, but for those every diagram has, so a line of a kind not
        /// known here is listed too, and fails the scenario, rather than going unnoticed.
        var relationships: [String] = []
    }

    let plantUML: Drawing
    let mermaid: Drawing

    init(plantUML: String, mermaid: String) {
        self.plantUML = Self.read(plantUML, opening: /entity "(.+)" \{/, column: Self.plantUMLColumn)
        self.mermaid = Self.read(mermaid, opening: /(\S+) \{/, column: Self.mermaidColumn)
    }

    /// Every column, in the order of the source, which is Mermaid's, with its type as PlantUML
    /// writes it, since Mermaid can't write `[String]` or `String?`. PlantUML puts an entity's keys
    /// first. Fails if the two differ in anything else.
    func columns() throws -> [Column] {
        let entities = plantUML.columns.reduce(into: [String]()) { names, column in
            if names.last != column.entity { names.append(column.entity) }
        }
        let keysFirst = entities.flatMap { entity in
            let own = mermaid.columns.filter { $0.entity == entity }
            return own.filter { $0.marker == "PK" } + own.filter { $0.marker != "PK" }
        }
        func rows(_ columns: [Column]) -> [[String]] { columns.map { [$0.entity, $0.name, $0.marker] } }
        try expectEqual(
            rows: rows(plantUML.columns), rows(keysFirst), what: "The entities in PlantUML, beside Mermaid's"
        )
        try expect(keysFirst.count == mermaid.columns.count, "Mermaid has entities that PlantUML doesn't.")
        return mermaid.columns.map { column in
            plantUML.columns.first { $0.entity == column.entity && $0.name == column.name } ?? column
        }
    }

    private static func read(
        _ text: String,
        opening: Regex<(Substring, Substring)>,
        column: (Substring, String) -> Column
    ) -> Drawing {
        var drawing = Drawing()
        // The entity whose box is being read, and whether it has a column yet.
        var box: (entity: String, isEmpty: Bool)?
        for line in text.split(separator: "\n").map({ $0.drop { $0 == " " } }) {
            if let entity = box?.entity {
                if line != "}" {
                    if line != "--" { drawing.columns.append(column(line, entity)) }
                    box = (entity, false)
                    continue
                }
                if box?.isEmpty == true {
                    drawing.columns.append(Column(entity: entity, name: "", type: "", marker: ""))
                }
                box = nil
            } else if let match = line.wholeMatch(of: opening) {
                box = (String(match.1), true)
            } else if !["@startuml", "@enduml", "erDiagram"].contains(line) {
                drawing.relationships.append(String(line))
            }
        }
        return drawing
    }

    /// `* id : UUID`, `name : String?` or `cache : [Int] <<transient>>`.
    private static func plantUMLColumn(_ line: Substring, in entity: String) -> Column {
        guard let match = line.wholeMatch(of: /(\* )?(\S+) : (.+?)(?: <<(.+)>>)?/) else {
            return Column(entity: entity, name: String(line), type: "", marker: "")
        }
        let markers = [match.1.map { _ in "PK" }, match.4.map(String.init)].compactMap(\.self)
        return Column(
            entity: entity, name: String(match.2), type: String(match.3), marker: markers.joined(separator: ", ")
        )
    }

    /// `UUID id PK`, `String name` or `_Int_ cache "transient"`.
    private static func mermaidColumn(_ line: Substring, in entity: String) -> Column {
        guard let match = line.wholeMatch(of: /(\S+) (\S+)(?: (PK|UK))?(?: "(.+)")?/) else {
            return Column(entity: entity, name: String(line), type: "", marker: "")
        }
        let markers = [match.3, match.4].compactMap { $0.map(String.init) }
        return Column(
            entity: entity, name: String(match.2), type: String(match.1), marker: markers.joined(separator: ", ")
        )
    }
}
