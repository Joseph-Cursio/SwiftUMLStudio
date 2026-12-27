/// The text of a sequence diagram, in PlantUML or Mermaid, read for the calls it draws.
struct SequenceDiagramText {
    struct Call {
        let from: String
        /// The participant it goes to, or `nil` if the diagram has a note that it is unresolved.
        let target: String?
        let call: String
        let isAsync: Bool

        var row: [String] { [from, target ?? "?", call, isAsync ? "yes" : ""] }
    }

    /// The lines every diagram has around its calls.
    private static let frame: Set<String> = ["", "@startuml", "@enduml", "sequenceDiagram"]

    /// Every call and note, in order. A line of a kind not known here is listed as a call from that
    /// line, and so fails the scenario, rather than going unnoticed.
    let calls: [Call]

    init(text: String) {
        calls = text.split(separator: "\n").map(String.init).filter { !Self.isAroundCalls($0) }.map { line in
            Self.note(line) ?? Self.arrow(line) ?? Call(from: line, target: nil, call: "", isAsync: false)
        }
    }

    private static func isAroundCalls(_ line: String) -> Bool {
        frame.contains(line) || ["title ", "%% title: ", "participant "].contains(where: line.hasPrefix)
    }

    private static func note(_ line: String) -> Call? {
        guard let match = line.wholeMatch(of: /[Nn]ote right of (\S+): Unresolved: (.+)/) else { return nil }
        return Call(from: String(match.1), target: nil, call: String(match.2), isAsync: false)
    }

    /// PlantUML writes `A -> B : run()`, and `->>` if the call is asynchronous. Mermaid writes
    /// `A->>B: run()`, and `-->>`.
    private static func arrow(_ line: String) -> Call? {
        if let match = line.wholeMatch(of: /(\S+) (->>?) (\S+) : (.+)/) {
            let isAsync = match.2 == "->>"
            return Call(from: String(match.1), target: String(match.3), call: String(match.4), isAsync: isAsync)
        }
        guard let match = line.wholeMatch(of: /(\S+?)(-->>|->>)(\S+): (.+)/) else { return nil }
        let isAsync = match.2 == "-->>"
        return Call(from: String(match.1), target: String(match.3), call: String(match.4), isAsync: isAsync)
    }
}
