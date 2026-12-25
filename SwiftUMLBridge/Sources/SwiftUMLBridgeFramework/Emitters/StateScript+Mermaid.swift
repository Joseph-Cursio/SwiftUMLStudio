// MARK: - Mermaid

extension StateScript {
    static func buildMermaidText(model: StateMachineModel) -> String {
        var lines = ["stateDiagram-v2", "%% title: \(model.identifier)"]
        lines += transitionLines(model: model)
        return lines.joined(separator: "\n")
    }
}
