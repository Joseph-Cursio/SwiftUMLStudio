/// The text of a class diagram, in PlantUML or Mermaid, read for the relationships it draws.
struct ClassDiagramText {
    /// The lines every diagram has around its boxes and relationships.
    private static let frame: Set<String> = [
        "@startuml", "@enduml", "set namespaceSeparator none", "classDiagram",
    ]

    /// Every relationship, as the diagram writes it, in order. These are the lines left once the
    /// boxes, PlantUML's styling block and the lines of `frame` are taken out, so a line of a kind
    /// not known here is listed as well, and fails the scenario, rather than going unnoticed. A block
    /// that isn't closed is listed by its first line.
    let relationships: [String]
    /// The whole text.
    let text: String

    init(text: String) {
        self.text = text
        var found: [String] = []
        /// The first line of the block being skipped, and the line that ends it.
        var block: (start: String, end: String)?
        for line in text.split(whereSeparator: \.isNewline).map(String.init) {
            if let end = block?.end {
                if line == end { block = nil }
            } else if line == "' STYLE START" {
                block = (line, "' STYLE END")
            } else if Self.opensBox(line) {
                block = (line, "}")
            } else if !Self.frame.contains(line) {
                found.append(line)
            }
        }
        relationships = found + [block?.start].compactMap(\.self)
    }

    /// Whether `line` is the first of a box: `class Dog["Dog"] {`. A relationship can start with
    /// `class` too, as `class <|.. Pet : inherits` does for `protocol Pet: class {}`.
    private static func opensBox(_ line: String) -> Bool {
        line.hasPrefix("class ") && line.last { $0 != " " } == "{"
    }
}
