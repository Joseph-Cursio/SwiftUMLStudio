@testable import SwiftUMLBridgeFramework
import Testing

/// Once one transition has a known source, those without one aren't drawn, and a note names them (#315).
@Suite("Transitions a state diagram leaves out")
struct StateMachineOmittedTransitionsTests {
    private static let states = "enum Phase { case idle, running, paused, done }; "
    private static let known = "func step() { switch phase { case .idle: phase = .done; default: break } }"

    private func machine(_ members: String) throws -> StateMachineModel {
        let source = Self.states + "class Job { var phase: Phase = .idle; \(members) }"
        return try #require(StateMachineExtractor.extract(from: source).first)
    }

    private func omissions(of machine: StateMachineModel) -> [String] {
        machine.notes.filter { $0.contains("they start from") || $0.contains("it starts from") }
    }

    @Test("a note names each transition left out once", arguments: [
        ("func reset() { phase = .idle }", "a transition, as the state it starts from is unknown: to idle in reset()."),
        (
            "func reset(_ now: Bool) { if now { phase = .idle } else { phase = .idle } }",
            "a transition, as the state it starts from is unknown: to idle in reset()."
        ),
        (
            "func reset() { phase = .idle }; func pause() { phase = .paused }",
            "2 transitions, as the state they start from is unknown: to idle in reset(), to paused in pause()."
        ),
    ])
    func note(members: String, note: String) throws {
        let machine = try machine(Self.known + "; " + members)
        #expect(omissions(of: machine) == ["The diagram leaves out " + note])
        #expect(machine.confidence == .high)
        #expect(machine.transitions == [StateTransition(from: "idle", toState: "done", trigger: "step")])
    }

    @Test("nothing is left out when every source is known, or none is", arguments: [
        known, "func reset() { phase = .idle }",
    ])
    func noNote(members: String) throws {
        #expect(try omissions(of: machine(members)).isEmpty)
    }

    @Test("an assignment is left out though another in the same function goes to the same state")
    func sameFunctionAndState() throws {
        let machine = try machine(
            "func go() { switch phase { case .idle: phase = .running; default: phase = .running } }"
        )
        #expect(machine.transitions == [StateTransition(from: "idle", toState: "running", trigger: "go")])
        #expect(omissions(of: machine) == [
            "The diagram leaves out a transition, as the state it starts from is unknown: to running in go().",
        ])
    }

    /// A loop's body is read twice, as it can start in other states the second time.
    @Test("an assignment in a loop that is drawn from a known state isn't left out", arguments: [
        ("while isOn { phase = .running; phase = .done }", ["done running", "running done"]),
        ("for item in items { if item { phase = .running } else { phase = .paused } }", [
            "running running", "paused running", "running paused", "paused paused",
        ]),
    ])
    func loop(code: String, drawn: [String]) throws {
        let machine = try machine("func go() { switch phase { case .idle: phase = next(); \(code); default: break } }")
        #expect(omissions(of: machine).isEmpty)
        #expect(Set(machine.transitions.map { "\($0.from) \($0.toState)" }) == Set(drawn))
    }

    @Test("an assignment in a loop with no known source is left out once")
    func loopWithoutSource() throws {
        let machine = try machine(Self.known + "; func go() { while isOn { phase = .paused } }")
        #expect(omissions(of: machine) == [
            "The diagram leaves out a transition, as the state it starts from is unknown: to paused in go().",
        ])
    }

    @Test("a loop's assignment that is drawn doesn't keep another state from being final")
    func loopFinalState() throws {
        let loop = "case .paused: phase = saved; repeat { phase = .running } while isOn"
        let machine = try machine("func go() { switch phase { case .idle: phase = .done; \(loop); default: break } }")
        #expect(omissions(of: machine).isEmpty)
        #expect(machine.states.filter(\.isFinal).map(\.name) == ["done"])
    }

    @Test("the transitions that several files leave out are in one note, each once")
    func severalFiles() {
        let reset = "func reset() { phase = .idle }"
        let start = "func start() { switch phase { case .idle: phase = .running; default: break } }"
        let members = ["\(start); \(reset); func pause() { phase = .paused }", "\(Self.known); \(reset)"]
        let machines = StateMachineCandidate.models(of: members.flatMap {
            StateMachineExtractor.candidates(in: Self.states + "class Job { var phase: Phase = .idle; \($0) }")
        })
        let transitions = "to idle in reset(), to paused in pause()"
        #expect(machines.map(omissions) == [
            ["The diagram leaves out 2 transitions, as the state they start from is unknown: \(transitions)."],
        ])
        #expect(machines.first?.states.contains(where: \.isFinal) == false)
    }

    @Test("a state is final only if no transition left out may leave it", arguments: [
        ("func reset() { phase = .idle }", false), ("func finish() { phase = .done }", true), ("", true),
    ])
    func finalState(members: String, isFinal: Bool) throws {
        let machine = try machine(Self.known + "; " + members)
        #expect(machine.states.filter(\.isFinal).map(\.name) == (isFinal ? ["done"] : []))
    }

    @Test("a transition that one file leaves out and another has drawn isn't left out")
    func otherFile() {
        let host = "class Job { var phase: Phase = .idle; "
        let reset = "func reset() { phase = .idle }"
        let stop = "func stop() { phase = .paused }"
        let candidates = ["\(Self.known); \(reset); \(stop)", reset].flatMap {
            StateMachineExtractor.candidates(in: Self.states + host + $0 + " }")
        }
        let machines = StateMachineCandidate.models(of: candidates)
        #expect(machines.map(omissions) == [
            ["The diagram leaves out a transition, as the state it starts from is unknown: to paused in stop()."],
        ])
        #expect(machines.first?.transitions.contains { $0.from == "*" && $0.toState == "idle" } == true)
    }
}
