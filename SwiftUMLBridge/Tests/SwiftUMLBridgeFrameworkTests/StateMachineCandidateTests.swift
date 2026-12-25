import Foundation
@testable import SwiftUMLBridgeFramework
import Testing

/// Which machines are one, and what each is called (#313).
@Suite("State machine names")
struct StateMachineCandidateTests {
    private static let phase = "enum Phase { case idle, running, done }\n"

    private func names(_ source: String) -> [String] {
        StateMachineExtractor.extract(from: source).map(\.identifier)
    }

    /// The machines of a project with `files`, by file name.
    private func machines(in files: [String: String], paths: [String]? = nil) throws -> [StateMachineModel] {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("state-names-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        for (name, source) in files {
            try source.write(to: directory.appendingPathComponent(name), atomically: true, encoding: .utf8)
        }
        let given = paths?.map { directory.appendingPathComponent($0).path } ?? [directory.path]
        return StateMachineGenerator().findCandidates(for: given)
    }

    @Test("a name is only as long as it has to be", arguments: [
        ("class Job { var one: Phase = .idle; func run() { one = .done } }", ["Job.Phase"]),
        (
            "class Job { var one: Phase = .idle; var two: Phase = .idle; func run() { one = .done; two = .done } }",
            ["Job.Phase.one", "Job.Phase.two"]
        ),
        ("enum Flow { class Job { var one: Phase = .idle; func run() { one = .done } } }", ["Job.Phase"]),
        (
            """
            enum Flow { class Job { var one: Phase = .idle; func run() { one = .done } } }
            class Job { var one: Phase = .idle; func run() { one = .done } }
            """,
            ["Flow.Job.Phase", "Job.Phase"]
        ),
        (
            """
            enum Flow {
                class Job { var one: Phase = .idle; var two: Phase = .idle; func run() { one = .done; two = .done } }
            }
            class Job { var one: Phase = .idle; func run() { one = .done } }
            """,
            ["Flow.Job.Phase.one", "Flow.Job.Phase.two", "Job.Phase"]
        ),
        (
            """
            enum Flow { enum Phase { case idle, done } }
            class Job {
                var one: Phase = .idle
                var two: Flow.Phase = .idle
                func run() { one = .done; two = .done }
            }
            """,
            ["Job.Phase.one", "Job.Phase.two"]
        ),
        (
            """
            enum Login { struct Model {} }
            enum Player { struct Model {} }
            extension Login.Model { static var one: Phase = .idle; static func run() { one = .done } }
            extension Player.Model { static var one: Phase = .idle; static func run() { one = .done } }
            """,
            ["Login.Model.Phase", "Player.Model.Phase"]
        ),
        (
            """
            enum Flow { class Job { var one: Phase = .idle; func run() { one = .done } } }
            extension Flow.Job { static var two: Phase = .idle; static func go() { two = .done } }
            class Job { var one: Phase = .idle; func run() { one = .done } }
            """,
            ["Flow.Job.Phase.one", "Flow.Job.Phase.two", "Job.Phase"]
        ),
    ])
    func names(source: String, expected: [String]) {
        #expect(names(Self.phase + source) == expected)
    }

    @Test("machines of one type each have their own transitions and final states")
    func ownTransitions() {
        let source = Self.phase + """
        class Job {
            var one: Phase = .idle
            var two: Phase = .idle
            func finish() { one = .done }
            func start() { two = .running }
        }
        """
        let machines = StateMachineExtractor.extract(from: source)
        #expect(machines.map { $0.transitions.map(\.trigger) } == [["finish"], ["start"]])
        #expect(machines.map { $0.states.filter(\.isFinal).map(\.name) } == [["done"], []])
        #expect(machines.map(\.hostType) == ["Job", "Job"])
        #expect(machines.map(\.enumType) == ["Phase", "Phase"])
    }

    @Test("types in two closures, which have no other name to tell them apart, are one machine")
    func localTypes() {
        let local = "class Job { var one: Phase = .idle; func run() { one = .done } }"
        #expect(names(Self.phase + "let first = { \(local) }\nlet second = { \(local) }") == ["Job.Phase"])
    }

    @Test("a type in several files is one machine, whichever file is given first")
    func filesInAnyOrder() throws {
        let files = [
            "A.swift": """
            enum Phase { case idle, done }
            class Job { var one: Phase = .idle; func run() { one = .done } }
            """,
            "B.swift": Self.phase + """
            class Job {
                var one: Phase = .idle
                func leave() { switch one { case .done: one = .idle; default: break } }
            }
            """,
        ]
        let first = try #require(try machines(in: files).first)
        let inOrder = try machines(in: files, paths: ["A.swift", "B.swift"])
        let reversed = try machines(in: files, paths: ["B.swift", "A.swift"])
        #expect(inOrder == [first])
        #expect(reversed == [first])
        #expect(first.identifier == "Job.Phase")
        #expect(first.states.map(\.name) == ["idle", "done", "running"])
        // `leave()` is in the other file, but `done` is left all the same.
        #expect(first.states.map(\.isFinal) == [false, false, false])
        #expect(first.notes.contains("Phase has different cases in different places; they are read as one enum."))
    }

    @Test("a type that one file only extends keeps its own name", arguments: [
        ["Body.swift", "Extension.swift"], ["Extension.swift", "Body.swift"],
    ])
    func extendedInOneFile(names: [String]) throws {
        let machines = try machines(in: [
            names[0]: Self.phase + "enum Flow { class Job { var one: Phase = .idle; func run() { one = .done } } }",
            names[1]: Self.phase + "enum Flow { class Job {} }\n"
                + "extension Flow.Job { static var one: Phase = .idle; static func go() { one = .running } }",
        ])
        #expect(machines.map(\.identifier) == ["Job.Phase"])
        for name in ["Job.Phase", "Flow.Job.Phase"] {
            #expect(StateMachineGenerator.candidates(named: name, in: machines) == machines)
        }
    }

    @Test("a name with a property isn't given to a machine whose enum has that name")
    func nameOfAnotherEnum() throws {
        let machines = StateMachineExtractor.extract(from: """
            final class Job {
                enum phase { case idle, done }
                var step: phase = .idle
                var other: phase = .idle
                func run() { step = .done; other = .done }
            }
            extension Job.phase {
                enum step { case one, two }
                static var current: step = .one
                static func go() { current = .two }
            }
            """)
        #expect(machines.map(\.identifier) == ["Job.phase.other", "Job.phase.step", "Job.phase.step.current"])
        #expect(machines.map { $0.states.first?.name } == ["idle", "idle", "one"])
        for machine in machines {
            #expect(StateMachineGenerator.candidates(named: machine.identifier, in: machines) == [machine])
        }
    }

    @Test("a host has its own name, whatever its machine is called")
    func hostType() {
        let model = "struct Model { var one: Phase = .idle; mutating func go() { one = .done } }"
        let machines = StateMachineExtractor.extract(
            from: Self.phase + "struct Login { \(model) }\nstruct Player { \(model) }"
        )
        #expect(machines.map(\.identifier) == ["Login.Model.Phase", "Player.Model.Phase"])
        #expect(machines.map(\.hostType) == ["Model", "Model"])
        #expect(machines.map(\.hostFullName) == ["Login.Model", "Player.Model"])
    }

    @Test("the same cases in another order are no difference to note")
    func caseOrder() throws {
        let job = "; class Job { var one: Phase = .idle; func run() { one = .done } }"
        let machines = try machines(in: [
            "A.swift": "enum Phase { case idle, done }" + job, "B.swift": "enum Phase { case done, idle }" + job,
        ])
        #expect(!machines.flatMap(\.notes).contains { $0.contains("different cases") })
    }

    @Test("a case that only one file has a transition for is in the diagram, so no note names it")
    func casesNotDrawn() throws {
        let states = "enum Phase { case idle, running, paused, failed }; "
        let machines = try machines(in: [
            "A.swift": states + "class Job { var one: Phase = .idle; func run() { one = .running } }",
            "B.swift": states + "extension Job { var one: Phase { .idle }; func pause() { one = .paused } }",
        ])
        let note = "The diagram leaves out idle, failed, as none of its transitions uses them."
        #expect(machines.map { $0.notes.filter { $0.contains("leaves out") } } == [[note]])
    }

    @Test("a name means the machine that is called so, or each that it could be the name of", arguments: [
        ("Job.Phase", ["Job.Phase.one", "Job.Phase.two"]),
        ("Job.Phase.two", ["Job.Phase.two"]),
        ("`Job`.Phase.`two`", ["Job.Phase.two"]),
        ("Work.Phase", ["Work.Phase"]),
        ("Flow.Work.Phase", ["Work.Phase"]),
        ("Work.Phase.state", ["Work.Phase"]),
        ("Flow.Work.Phase.state", ["Work.Phase"]),
        ("Model.Phase", ["Model.Phase"]),
        ("Flow.Model.Phase", ["Flow.Model.Phase"]),
        ("Work.Phase.other", []),
        ("Phase", []),
        ("", []),
    ])
    func named(name: String, expected: [String]) {
        let source = Self.phase + """
        class Job { var one: Phase = .idle; var two: Phase = .idle; func run() { one = .done; two = .done } }
        class Model { var state: Phase = .idle; func run() { state = .done } }
        enum Flow {
            class Work { var state: Phase = .idle; func run() { state = .done } }
            class Model { var state: Phase = .idle; func run() { state = .done } }
        }
        """
        let machines = StateMachineExtractor.extract(from: source)
        #expect(StateMachineGenerator.candidates(named: name, in: machines).map(\.identifier) == expected)
    }

    @Test("the diagram has the machine's name as its title", arguments: [DiagramFormat.mermaid, .plantuml])
    func title(format: DiagramFormat) throws {
        let source = Self.phase
            + "class Job { var one: Phase = .idle; var two: Phase = .idle; func run() { one = .done; two = .done } }"
        let model = try #require(StateMachineExtractor.extract(from: source).last)
        let script = StateScript(model: model, configuration: Configuration(format: format))
        #expect(script.text.contains("Job.Phase.two"))
    }
}
