import Gherkin

/// The text of one activity diagram in both formats, read for the ways through it.
struct ActivityDiagramText {
    /// An arrow from one step to the next, by what the steps say.
    struct Way: Equatable {
        let from: String
        let next: String
        /// What the arrow says: when this way is taken.
        let condition: String
    }

    /// An arrow as the diagram writes it, from one id to another.
    struct Arrow: Equatable {
        let from: String
        let target: String
        let label: String
    }

    /// What one format writes. Both give a step the same id, but for the start and the end.
    struct Drawing {
        /// What each step says, by its id. A place where branches meet says nothing.
        var steps: [String: String] = [:]
        var arrows: [Arrow] = []
        /// Lines of a kind not known here.
        var unknown: [String] = []
    }

    private static let start = "start"
    private static let end = "end"

    let plantUML: Drawing
    let mermaid: Drawing

    init(plantUML: String, mermaid: String) {
        self.plantUML = Self.read(plantUML: plantUML)
        self.mermaid = Self.read(mermaid: mermaid)
    }

    /// Every way from one step to the next, in the order of the steps' ids, with the start first. That
    /// is the order of the source, but a join comes before what leads to it, and the condition of a
    /// `repeat` before its body. A place where branches meet is left out: what comes before it goes to
    /// what comes after. One that nothing leads to is listed, with nothing in `from`.
    /// Fails if the formats differ, or if either has a line of a kind not known here.
    func ways() throws -> [Way] {
        let unknown = plantUML.unknown + mermaid.unknown
        try expect(unknown.isEmpty, "The diagram has lines the step can't read: \(unknown.joined(separator: " / "))")
        // Mermaid draws a fork and a join alike.
        func rows(_ drawing: Drawing) -> [[String]] {
            let steps = drawing.steps.sorted { $0.key < $1.key }
            return steps.map { [$0.key, $0.value == "join" ? "fork" : $0.value] }
                + drawing.arrows.map { [$0.from, $0.target, $0.label] }
        }
        try expectEqual(rows: rows(mermaid), rows(plantUML), what: "The steps in Mermaid, beside PlantUML's")
        let reached = Set(plantUML.arrows.map(\.target))
        let ids = plantUML.steps.keys
            .filter { plantUML.steps[$0]?.isEmpty == false || !reached.contains($0) }
            .sorted { Self.isBefore($0, $1) }
        return try ids.flatMap { id in
            try plantUML.arrows.filter { $0.from == id }.flatMap { arrow in
                try ends(of: arrow, passing: []).map { target in
                    Way(from: plantUML.steps[id] ?? id, next: plantUML.steps[target] ?? target, condition: arrow.label)
                }
            }
        }
    }

    /// The step or steps that `arrow` leads to, past the places where branches meet.
    private func ends(of arrow: Arrow, passing passed: Set<String>) throws -> [String] {
        guard plantUML.steps[arrow.target]?.isEmpty == true else { return [arrow.target] }
        try expect(!passed.contains(arrow.target), "The diagram goes round in circles without a step.")
        return try plantUML.arrows.filter { $0.from == arrow.target }.flatMap { next in
            try expect(next.label.isEmpty, "A place where branches meet has a condition: \(next.label)")
            return try ends(of: next, passing: passed.union([arrow.target]))
        }
    }

    /// `N2` before `N10`, and the start before both.
    private static func isBefore(_ first: String, _ second: String) -> Bool {
        first == start || (second != start && (first.count, first) < (second.count, second))
    }

    // MARK: - PlantUML

    private static func read(plantUML text: String) -> Drawing {
        var drawing = Drawing(steps: [start: start, end: end])
        for line in text.split(separator: "\n").map(String.init) {
            if let match = line.wholeMatch(of: /state "(.*)" as (N\d+)(?: <<(.+)>>)?/) {
                let kind = match.3.map(String.init)
                let words = String(match.1).replacing("\\\"", with: "\"")
                drawing.steps[String(match.2)] = kind == "fork" || kind == "join"
                    ? kind : words.trimmingCharacters(in: .whitespaces)
            } else if let match = line.wholeMatch(of: /(\S+) --> (\S+)(?: : (.+))?/) {
                drawing.arrows.append(Arrow(
                    from: match.1 == "[*]" ? start : String(match.1),
                    target: match.2 == "[*]" ? end : String(match.2),
                    label: String(match.3 ?? "").replacing("\\\"", with: "\"")
                ))
            } else if !["@startuml", "@enduml"].contains(line), !line.hasPrefix("title ") {
                drawing.unknown.append(line)
            }
        }
        return drawing
    }

    // MARK: - Mermaid

    private static func read(mermaid text: String) -> Drawing {
        let edges = ["N0": start, "N1": end]
        var forks: Set<String> = []
        var drawing = Drawing()
        for line in text.split(separator: "\n").map(String.init) {
            if let match = line.wholeMatch(of: /(N\d+):::forkJoin/) {
                forks.insert(String(match.1))
            } else if let match = line.wholeMatch(of: /(N\d+)[\[{(]+"(.*)"[\]})]+/) {
                let id = edges[String(match.1)] ?? String(match.1)
                let words = plain(match.2).trimmingCharacters(in: .whitespaces)
                drawing.steps[id] = forks.contains(id) ? "fork" : words
            } else if let match = line.wholeMatch(of: /(N\d+) -->(?:\|"(.*)"\|)? (N\d+)/) {
                drawing.arrows.append(Arrow(
                    from: edges[String(match.1)] ?? String(match.1),
                    target: edges[String(match.3)] ?? String(match.3),
                    label: plain(match.2 ?? "")
                ))
            } else if line != "flowchart TD", !line.hasPrefix("%% title: "), !line.hasPrefix("classDef forkJoin ") {
                drawing.unknown.append(line)
            }
        }
        return drawing
    }

    /// Mermaid's entities, as the characters they stand for.
    private static func plain(_ text: Substring) -> String {
        [("&quot;", "\""), ("&lt;", "<"), ("&gt;", ">"), ("#124;", "|")].reduce(String(text)) { text, entity in
            text.replacing(entity.0, with: entity.1)
        }
    }
}
