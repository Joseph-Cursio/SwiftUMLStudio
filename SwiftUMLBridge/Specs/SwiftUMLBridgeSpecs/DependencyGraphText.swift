import Foundation

/// The text of a dependency graph, in PlantUML or Mermaid, read for its arrows and cycles.
struct DependencyGraphText {
    struct Arrow: Equatable {
        let from: String
        let target: String
        /// `inherits`, `conforms` or `imports`, which only PlantUML writes.
        let kind: String
    }

    /// The lines every graph has around its arrows.
    private static let frame: Set<String> = [
        "@startuml", "@enduml", "set namespaceSeparator none", "graph TD", "note as CyclicDependencies", "end note",
    ]

    /// Every arrow, in order. A line of a kind not known here is listed as one from that line, and
    /// so fails the scenario, rather than going unnoticed.
    private(set) var arrows: [Arrow] = []
    /// Every type or module that the graph marks as part of a cycle, sorted.
    private(set) var cyclic: [String] = []

    init(text: String) {
        /// The names of Mermaid's nodes, by their ids, which can't hold a `.` or `<`.
        var names: [String: String] = [:]
        for line in text.split(separator: "\n").map({ $0.trimmingCharacters(in: .whitespaces) }) {
            if let match = line.wholeMatch(of: /Cyclic nodes: (.+)/) {
                cyclic = match.1.components(separatedBy: ", ")
            } else if let match = line.wholeMatch(of: /style (\S+) fill:#ffcccc,stroke:#cc0000/) {
                cyclic.append(names[String(match.1)] ?? String(match.1))
            } else if let match = line.wholeMatch(of: /(\S+)\["(.+)"\]/) {
                names[String(match.1)] = String(match.2)
            } else if let match = line.wholeMatch(of: /(.+?) --> (.+?)(?: : (\w+))?/) {
                let (from, target) = (String(match.1), String(match.2))
                arrows.append(Arrow(
                    from: names[from] ?? from, target: names[target] ?? target, kind: String(match.3 ?? "")
                ))
            } else if !line.isEmpty, !Self.frame.contains(line) {
                arrows.append(Arrow(from: line, target: "?", kind: ""))
            }
        }
        cyclic.sort()
    }
}
