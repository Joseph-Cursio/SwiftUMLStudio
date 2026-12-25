import Foundation
@testable import SwiftUMLBridgeFramework
import Testing

/// An enum, a property and the functions that assign it can each be in a file of their own (#320).
@Suite("State machines across files")
struct StateMachineProjectTests {
    private typealias Sample = StateMachineProjectSample

    @Test("what makes a machine can be in several files", arguments: [
        ["A.swift": Sample.phase, "B.swift": Sample.job],
        ["A.swift": Sample.job, "B.swift": Sample.phase],
        [
            "A.swift": Sample.phase,
            "B.swift": "class Job { \(Sample.property) }",
            "C.swift": "extension Job { \(Sample.step) }",
        ],
        ["A.swift": "class Job { \(Sample.phase); \(Sample.property) }", "B.swift": "extension Job { \(Sample.step) }"],
        ["A.swift": "extension Job { \(Sample.phase) }", "B.swift": Sample.job],
        // With a generic parameter, attributes, access levels and comments.
        [
            "A.swift": "@objc public enum Phase: Int, Sendable { /* first */ case idle = 1, running; case done }",
            "B.swift": """
                @MainActor final class Job<Value>: NSObject where Value: Any {
                    @Published private(set) \(Sample.property)
                }
                """,
            "C.swift": "extension Job { \(Sample.step) }",
        ],
        [
            "A.swift": "struct Flow { \(Sample.phase) }",
            "B.swift": "typealias Phase = Flow.Phase",
            "C.swift": Sample.job,
        ],
        [
            "A.swift": "class Base { \(Sample.phase) }",
            "B.swift": "class Job: Base { \(Sample.property); \(Sample.step) }",
        ],
        ["A.swift": "#if os(iOS)\n\(Sample.phase)\n#endif", "B.swift": "#if os(iOS)\n\(Sample.job)\n#endif"],
        [
            "A.swift": "class Job {\n#if DEBUG\n\(Sample.phase)\n#endif\n}",
            "B.swift": "extension Job { static \(Sample.property); static \(Sample.step) }",
        ],
        [
            "A.swift": Sample.phase,
            "B.swift": "protocol Job { var phase: Phase { get set } }",
            "C.swift": "extension Job { mutating \(Sample.step) }",
        ],
    ])
    func found(files: [String: String]) throws {
        #expect(try Sample.summaries(of: files) == [Sample.whole])
    }

    @Test("nothing is found in what other files don't see, or if the enum has no states", arguments: [
        ["A.swift": "private \(Sample.phase)", "B.swift": Sample.job],
        ["A.swift": "fileprivate \(Sample.phase)", "B.swift": Sample.job],
        [
            "A.swift": "class Job { private \(Sample.phase) }",
            "B.swift": "extension Job { static \(Sample.property); static \(Sample.step) }",
        ],
        ["A.swift": "enum Phase { case idle, running(Int), done }", "B.swift": Sample.job],
        ["A.swift": "struct Phase { static let idle = Phase() }", "B.swift": Sample.job],
        ["A.swift": Sample.phase, "B.swift": "class Job { var phase: Other = .idle; \(Sample.step) }"],
        ["A.swift": Sample.phase, "B.swift": "extension Job { \(Sample.step) }"],
    ])
    func notFound(files: [String: String]) throws {
        #expect(try Sample.summaries(of: files).isEmpty)
    }

    @Test("the property's store says where the machine starts, in whichever file it is")
    func store() throws {
        let files = [
            "A.swift": Sample.phase,
            "B.swift": """
                class Job {
                    private var _phase: Phase = .running
                    var phase: Phase { get { lock.withLock { _phase } } set { lock.withLock { _phase = newValue } } }
                }
                """,
            "C.swift": "extension Job { \(Sample.step) }",
        ]
        #expect(try Sample.summaries(of: files) == ["Job.Phase high: idle [running] done; idle-running running-done"])
    }

    @Test("of several enums with one name, the nearest is meant")
    func nearest() throws {
        let other = "enum Phase { case off, on }"
        let near = ["A/Phase.swift": other, "B/Job.swift": Sample.job, "B/Phase.swift": Sample.phase]
        #expect(try Sample.summaries(of: near) == [Sample.whole])
        // Nor does the file's own give way to one in another.
        let own = ["Job.swift": "\(Sample.phase)\n\(Sample.job)", "Phase.swift": other]
        #expect(try Sample.summaries(of: own) == [Sample.whole])
    }

    /// `Core` is a module, as a file imports it.
    @Test("an enum in another module has to be public and imported", arguments: [
        ("public ", "import Core", true),
        ("package ", "import Core", true),
        ("", "import Core", false),
        ("", "@testable import Core", true),
        ("public ", "import Foundation", false),
    ])
    func modules(access: String, importing: String, isFound: Bool) throws {
        let found = try Sample.summaries(of: [
            "Sources/Core/Phase.swift": access + Sample.phase,
            "Sources/App/Job.swift": "\(importing)\n\(Sample.job)",
            "Sources/App/Other.swift": "import Core",
        ])
        #expect(found == (isFound ? [Sample.whole] : []))
    }

    @Test("folders that no file imports are parts of one module")
    func folders() throws {
        let files = ["Sources/Models/Phase.swift": Sample.phase, "Sources/Views/Job.swift": Sample.job]
        #expect(try Sample.summaries(of: files) == [Sample.whole])
    }

    @Test("a file isn't read with an enum that a name in it doesn't mean")
    func clash() throws {
        // `phase` is of Core's `Phase`, and the extension's file has one of its own.
        let found = try Sample.summaries(of: [
            "Core/Phase.swift": Sample.phase,
            "Core/Job.swift": "class Job { \(Sample.property) }",
            "App/Job+Step.swift": "enum Phase { case off, on }\nextension Job { \(Sample.step) }",
        ])
        #expect(found.isEmpty)
    }

    @Test("a type and its extensions are one, and each declaration of a type is another")
    func joined() throws {
        let start = "func start() { phase = .running }"
        let extended = try Sample.machines(in: [
            "A.swift": "\(Sample.phase)\n\(Sample.job)", "B.swift": "extension Job { \(start) }",
        ])
        #expect(extended.map(\.confidence) == [.high])
        #expect(extended.first?.notes == [
            "The diagram leaves out a transition, as the state it starts from is unknown: to running in start().",
        ])
        let platforms = try Sample.machines(in: [
            "Mac.swift": "\(Sample.phase)\n\(Sample.job)",
            "Phone.swift": "\(Sample.phase)\nclass Job { \(Sample.property); \(start) }",
        ])
        #expect(platforms.map(\.confidence) == [.low])
        #expect(platforms.first?.transitions.map(\.from) == ["idle", "running", "*"])
    }

    @Test("a local variable of a function isn't the property of another file")
    func localVariable() throws {
        let found = try Sample.summaries(of: [
            "A.swift": "\(Sample.phase)\nclass Job { \(Sample.property) }",
            "B.swift": "extension Job { func log() { var phase = Phase.idle; phase = .done; print(phase) } }",
        ])
        #expect(found.isEmpty)
    }

    // MARK: - What the file itself tells

    @Test("what is private to the file with the function counts there", arguments: [
        "private class Job { \(Sample.property); \(Sample.step) }",
        "class Outer { fileprivate final class Job { private \(Sample.property); private \(Sample.step) } }",
        "private typealias Phase = Flow.Phase\nclass Job { private \(Sample.property); \(Sample.step) }",
    ])
    func ownPrivate(source: String) throws {
        let phaseFile = source.contains("Flow") ? "enum Flow { \(Sample.phase) }" : Sample.phase
        #expect(try Sample.summaries(of: ["A.swift": phaseFile, "B.swift": source]) == [Sample.whole])
    }

    @Test("an enum of another type in the file isn't taken for one that is in another file")
    func guess() throws {
        let job = "struct Row { enum Phase { case off, on } }\n\(Sample.job)"
        for phase in ["extension Job { \(Sample.phase) }", Sample.phase] {
            #expect(try Sample.summaries(of: ["A.swift": phase, "B.swift": job]) == [Sample.whole])
        }
        // The property's own enum has no states, so neither has the property.
        let payload = "extension Job { enum Phase { case idle, running(Int), done } }"
        #expect(try Sample.summaries(of: ["A.swift": payload, "B.swift": job]).isEmpty)
    }

    @Test("a file read again keeps what it tells for certain")
    func keepsFound() throws {
        let found = try Sample.summaries(of: [
            "Feature.swift": "enum Feature { enum Mode { case light, dark } }",
            "iOS/Player.swift": """
                extension Feature {
                    class Player {
                        \(Sample.phase); \(Sample.property); \(Sample.step)
                        var mode: Mode = .light
                        func dim() { mode = .dark }
                    }
                }
                """,
            "macOS/Player.swift": "extension Feature { class Player { enum Phase { case idle, failed(Int) } } }",
        ])
        #expect(found == [
            "Player.Mode low: [light] dark; *-dark",
            "Player.Phase high: [idle] running done; idle-running running-done",
        ])
    }

    @Test("a private type doesn't mix with another file's of the same name")
    func ownPrivateClash() throws {
        let found = try Sample.machines(in: [
            "Sources/Core/State.swift": "public enum State { case idle, running }",
            "Sources/Core/Job.swift": "public class Job { public var state: State = .idle }",
            "Sources/App/Row.swift": """
                import Core
                private enum State { case open, closed }
                private class Row { var state: State = .open; func close() { state = .closed } }
                extension Job { func reset() { state = .idle } }
                """,
        ])
        #expect(found.map(\.identifier) == ["Row.State"])
        #expect(found.first?.states.map(\.name) == ["open", "closed"])
    }
}
