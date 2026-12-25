@testable import SwiftUMLBridgeFramework
import Testing

/// The cases a note says are left out have to be the ones that no line of the diagram names (#314).
@Suite("Which cases a state diagram has")
struct StateMachineDrawnStatesTests {
    private static let sources: [(String, [String])] = [
        ("switch phase { case .idle: phase = .running; default: break }", ["paused", "done"]),
        ("switch phase { case .running: phase = .paused; default: break }", ["done"]),
        ("switch phase { case .running: phase = .done; default: break }", ["paused"]),
        ("switch phase { case .paused: phase = .paused; default: break }", ["running", "done"]),
        ("phase = .running", ["idle", "paused", "done"]),
        ("phase = .idle", ["running", "paused", "done"]),
        // The last one isn't in the diagram, as its source is unknown (#315): the note before says so.
        (
            "switch phase { case .idle: phase = .running; case .running: phase = .paused; default: phase = .done }",
            ["done"]
        ),
    ]

    @Test("a note names the cases that no line of the diagram does", arguments: sources, [
        DiagramFormat.mermaid, .plantuml,
    ])
    func notDrawn(source: (code: String, missing: [String]), format: DiagramFormat) throws {
        let machine = try #require(StateMachineExtractor.extract(from: """
            enum Phase { case idle, running, paused, done }
            class Job { var phase: Phase = .idle; func go() { \(source.code) } }
            """).first)
        let text = StateScript(model: machine, configuration: Configuration(format: format)).text
        let words = Set(text.split { !$0.isLetter }.map(String.init))
        #expect(machine.states.map(\.name).filter { !words.contains($0) } == source.missing)
        let start = "The diagram leaves out \(source.missing.joined(separator: ", ")), as none"
        #expect(machine.notes.last?.hasPrefix(start) == true)
    }

    @Test("a final state is drawn even if no transition goes to it")
    func finalState() {
        let model = StateMachineModel(
            hostType: "Job", enumType: "Phase",
            states: [.init(name: "idle", isInitial: true), .init(name: "paused"), .init(name: "done", isFinal: true)],
            transitions: []
        )
        #expect(model.drawnStates.map(\.name) == ["idle", "done"])
        #expect(StateScript.transitionLines(model: model) == ["[*] --> idle", "done --> [*]"])
    }

    @Test("a diagram with every case has no note")
    func allDrawn() {
        let machines = StateMachineExtractor.extract(from: """
            enum Phase { case idle, running }
            class Job {
                var phase: Phase = .idle
                func go() { switch phase { case .idle: phase = .running; default: break } }
            }
            """)
        #expect(machines.map(\.notes) == [[]])
    }
}
