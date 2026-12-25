import Foundation
@testable import SwiftUMLBridgeFramework
import Testing

/// Which of several files is meant when a function's file doesn't tell a property's enum (#320).
@Suite("State machine lookup across files")
struct StateMachineLookupTests {
    private typealias Sample = StateMachineProjectSample

    // MARK: - Which declaration is meant

    @Test("a type in a namespace that is declared once for each platform is one machine with all the cases")
    func nestedPlatforms() throws {
        let found = try Sample.machines(in: [
            "Feature.swift": "enum Feature {}",
            "Mac.swift": "extension Feature { \(Sample.job.dropLast()); \(Sample.phase) } }",
            "Phone.swift": """
                extension Feature {
                    class Job {
                        enum Phase { case off, on }
                        var phase: Phase = .off
                        func start() { phase = .on }
                    }
                }
                """,
        ])
        #expect(found.map(\.confidence) == [.low])
        #expect(found.first?.notes.contains { $0.contains("different cases in different places") } == true)
    }

    @Test("an extension that platforms share counts for the type of each")
    func sharedExtension() throws {
        let shared = ["Phase.swift": Sample.phase, "Shared/Job+Step.swift": "extension Job { \(Sample.step) }"]
        let mac = "class Job { \(Sample.property); func click() { phase = .done } }"
        let phone = "class Job { var phase: Phase = .running; func tap() { phase = .done } }"
        let platforms = ["Mac/Job.swift": mac, "Phone/Job.swift": phone]
        let guarded = [
            "Job+Mac.swift": "#if os(macOS)\n\(mac)\n#endif",
            "Job+Phone.swift": "#if os(iOS)\n\(phone)\n#endif",
        ]
        for types in [platforms, guarded] {
            let machine = try #require(try Sample.machines(in: shared.merging(types) { first, _ in first }).first)
            #expect(machine.confidence == .high)
            #expect(machine.states.filter(\.isInitial).map(\.name) == ["idle", "running"])
            #expect(machine.transitions.map(\.from) == ["idle", "running"])
            #expect(machine.notes.contains { $0.contains("click()") && $0.contains("tap()") })
        }
        // Another app's type of the same name isn't meant.
        let apps = ["Shared/Job.swift": "class Job { \(Sample.property) }", "Phone/Job.swift": phone]
        #expect(try Sample.machines(in: shared.merging(apps) { first, _ in first }).map(\.confidence) == [.low])
    }

    @Test("files that are each in an `#if` are read together", arguments: [
        [
            "A.swift": "class Model { \(Sample.phase) }",
            "B.swift": "class Job { var phase: Model.Phase = .idle; \(Sample.step) }",
        ],
        ["A.swift": Sample.phase, "B.swift": "struct Row { enum Phase { case off, on } }\n\(Sample.job)"],
        [
            "A.swift": Sample.phase,
            "B.swift": "enum Media { class Job { \(Sample.property) } }",
            "C.swift": "extension Media.Job { \(Sample.step) }",
        ],
        [
            "A.swift": "\(Sample.phase)\nextension Job { typealias Mode = Phase }",
            "B.swift": """
                class Job {
                    var phase: Mode = .idle
                    func step() {
                        switch phase {
                        case Mode.idle: phase = Mode.running
                        case .running: phase = .done
                        case .done: break
                        }
                    }
                }
                """,
        ],
    ])
    func guarded(files: [String: String]) throws {
        #expect(try Sample.summaries(of: files.mapValues { "#if os(iOS)\n\($0)\n#endif" }) == [Sample.whole])
    }

    @Test("an enum without the assigned cases isn't the one that is meant")
    func otherCases() throws {
        // The folders don't tell that these are modules, nor that the first `Phase` isn't imported.
        let files = ["Aft/Phase.swift": "enum Phase { case off, on }", "App/Job.swift": Sample.job]
        #expect(try Sample.summaries(of: files).isEmpty)
    }

    @Test("an extension of a private type isn't of another file's type with its name")
    func privateHost() throws {
        let found = try Sample.summaries(of: [
            "App/Job.swift": "class Job {}",
            "App/Phase.swift": Sample.phase,
            "App/Job+Cell.swift": "extension Job { class Cell { \(Sample.property); \(Sample.step) } }",
            "Widget/Widget.swift": "private struct Job {}\nextension Job { enum Phase { case off, on } }",
        ])
        #expect(found == ["Cell.Phase high: [idle] running done; idle-running running-done"])
    }

    @Test("extensions of a type that no file declares are read together")
    func undeclaredHost() throws {
        let found = try Sample.summaries(of: [
            "A.swift": "extension Job { \(Sample.phase); static \(Sample.property); static \(Sample.step) }",
            "B.swift": "extension Job { static func reset() { phase = .idle } }",
        ])
        #expect(found == [Sample.whole])
    }

    @Test("a generic parameter or associated type isn't an enum with its name", arguments: [
        "class Store<State> { var state: State; init(_ state: State) { self.state = state } }",
        "protocol Store { associatedtype State; var state: State { get nonmutating set } }",
    ])
    func placeholder(store: String) throws {
        let found = try Sample.summaries(of: [
            "Store.swift": store,
            "Address.swift": "enum State { case california, texas }",
            "Login.swift": """
                enum LoginState { case editing, submitting }
                extension Store where State == LoginState { func submit() { state = .submitting } }
                """,
        ])
        #expect(found.isEmpty)
    }

    @Test("a type is found by any name that means it", arguments: [
        [
            "A.swift": "\(Sample.phase)\nclass Job { \(Sample.property) }\ntypealias Worker = Job",
            "B.swift": "extension Worker { \(Sample.step) }",
        ],
        [
            "A.swift": """
                #if os(iOS)
                enum Flow { \(Sample.phase) }
                class Job { var phase: Flow.Phase = .idle }
                #endif
                """,
            "B.swift": "#if os(iOS)\nextension Job { \(Sample.step) }\n#endif",
        ],
        [
            "A.swift": "typealias Phase = Phases.Phase\ntypealias Phases = Flow",
            "B.swift": "class Flow: Base {}\nclass Base { \(Sample.phase) }",
            "C.swift": Sample.job,
        ],
    ])
    func names(files: [String: String]) throws {
        #expect(try Sample.summaries(of: files) == [Sample.whole])
    }

    @Test("names that lead back to themselves are given up on")
    func circular() throws {
        let found = try Sample.summaries(of: [
            "A.swift": "typealias Phase = Other\ntypealias Other = Phase\nclass Base: Sub {}\nclass Sub: Base {}",
            "B.swift": "class Job: Sub { \(Sample.property); \(Sample.step) }",
        ])
        #expect(found.isEmpty)
    }

    @Test("the property that stores a computed one's value can be in another file", arguments: [
        "class Job { var storage: Phase = .running }",
        "class Job { private var storage: Phase = .running }",
        "class Job {}\nprivate extension Job { static var storage: Phase = .running }",
    ])
    func storeElsewhere(store: String) throws {
        let found = try Sample.summaries(of: [
            "A.swift": store,
            "B.swift": """
                \(Sample.phase)
                extension Job { var phase: Phase { get { storage } set { storage = newValue } }; \(Sample.step) }
                """,
        ])
        #expect(found == ["Job.Phase high: idle [running] done; idle-running running-done"])
    }

    // MARK: - Modules

    @Test("what a file sees of another module", arguments: [
        ["Sources/App/Job.swift": "import enum Core.Phase\n\(Sample.job)"],
        ["Sources/App/Job.swift": Sample.job, "Sources/App/Exports.swift": "@_exported import Core"],
        ["Sources/App/Job.swift": "import Kit\n\(Sample.job)", "Sources/Kit/Kit.swift": "@_exported import Core"],
    ])
    func imported(files: [String: String]) throws {
        let core = ["Sources/Core/Phase.swift": "public \(Sample.phase)", "Tests/AppTests/Test.swift": "import Core"]
        #expect(try Sample.summaries(of: files.merging(core) { known, _ in known }) == [Sample.whole])
    }

    @Test("a folder that only has the name of a module isn't taken for one", arguments: [
        // The tests import the app, but `Shared` is a part of it.
        [
            "Sources/Shared/Phase.swift": Sample.phase, "Sources/App/Job.swift": Sample.job,
            "Tests/AppTests/Test.swift": "@testable import App",
        ],
        ["Sources/Models/Phase.swift": Sample.phase, "Sources/Speech/Job.swift": "import Speech\n\(Sample.job)"],
        ["Sources/Player/Phase.swift": "import Player\n\(Sample.phase)", "Sources/Views/Job.swift": Sample.job],
    ])
    func folderNames(files: [String: String]) throws {
        #expect(try Sample.summaries(of: files) == [Sample.whole])
    }

    // MARK: - Many files

    /// Two files of one shape gave their assignments the same identifiers, as the first's memory was used again.
    @Test("assignments at the same place in several files are told apart")
    func alikeFiles() throws {
        var files = ["Job.swift": "\(Sample.phase)\nclass Job { \(Sample.property); var other: Phase = .idle }"]
        for index in 100..<130 {
            let name = index.isMultiple(of: 2) ? "phase" : "other"
            files["Job+\(index).swift"] = """
                extension Job { func by\(index)() { switch \(name) { case .idle: phase = .running; default: break } } }
                """
        }
        let machine = try #require(try Sample.machines(in: files).first)
        #expect(machine.transitions.count == 15)
        #expect(machine.notes.contains { $0.contains("leaves out 15 transitions") })
    }

    @Test("a file is only read with the outlines that it needs")
    func onlyNeeded() {
        let sources = ["enum Phase { case idle }", "enum Feature {}"] + (0..<5).map {
            "extension Feature { class Model\($0) { var phase: Phase = .idle; func go() { phase = .idle } } }"
        }
        let files = sources.enumerated().map { index, source in
            StateMachineProject.file(at: URL(fileURLWithPath: "/project/\(index).swift"), with: source)
        }
        let needs = StateMachineLookup(files: files).needs(of: 3)
        #expect(needs.map(\.texts) == [["enum Phase {\ncase idle\n}", "enum Feature {\n\n}"]])
    }
}
