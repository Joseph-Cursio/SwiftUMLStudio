@testable import SwiftUMLBridgeFramework
import Testing

/// What a name means where several files, modules or `#if` clauses declare it (#320).
@Suite("State machines with several declarations of one name")
struct StateMachineSeveralDeclarationsTests {
    private typealias Sample = StateMachineProjectSample

    private static let mac = "class Job { \(Sample.property); func click() { \(go("running", to: "done")) } }"
    private static let phone = "class Job { \(Sample.property); func tap() { \(go("idle", to: "running")) } }"

    /// An assignment of `target` where the property is `source`.
    private static func go(_ source: String, to target: String) -> String {
        "switch phase { case .\(source): phase = .\(target); default: break }"
    }

    @Test("an enum in an extension that platforms share is of the type of each", arguments: [
        ["Job+Mac.swift": mac, "Job+Phone.swift": phone],
        ["Mac/Job.swift": mac, "Phone/Job.swift": phone],
    ])
    func enumInSharedExtension(types: [String: String]) throws {
        let files = types.merging(["Job+Phase.swift": "extension Job { \(Sample.phase) }"]) { known, _ in known }
        let machine = try #require(try Sample.machines(in: files).first)
        #expect(Set(machine.transitions.map(\.trigger)) == ["click", "tap"])
    }

    @Test("the property can be in the type of only one platform", arguments: ["Job+Mac.swift", "Job+Watch.swift"])
    func propertyOnOnePlatform(name: String) throws {
        let found = try Sample.summaries(of: [
            "Job+Phase.swift": "extension Job { \(Sample.phase) }", "Job+Phone.swift": "class Job {}", name: Sample.job,
        ])
        #expect(found == [Sample.whole])
    }

    @Test("a platform whose enum has no states doesn't hide another's", arguments: ["A", "C"])
    func platformWithoutStates(folder: String) throws {
        let found = try Sample.summaries(of: [
            "\(folder)/Job.swift": "class Job { var phase: Other = .idle }\nenum Other { case idle, failed(Int) }",
            "B/Job.swift": "class Job { \(Sample.property) }",
            "Shared/Phase.swift": Sample.phase,
            "Shared/Job+Step.swift": "extension Job { \(Sample.step) }",
        ])
        #expect(found == [Sample.whole])
    }

    @Test("a file can extend types of two modules whose enums have one name")
    func twoModules() throws {
        let extensions = ["extension Job { \(Sample.step) }", "extension Upload { \(Sample.step) }"]
        for ordered in [extensions, extensions.reversed()] {
            let found = try Sample.summaries(of: [
                "Sources/Core/Job.swift": "public \(Sample.phase)\npublic class Job { public \(Sample.property) }",
                "Sources/Net/Upload.swift": """
                    public \(Sample.phase)
                    public class Upload { public \(Sample.property) }
                    """,
                "Sources/App/Steps.swift": "import Core\nimport Net\n\(ordered.joined(separator: "\n"))",
            ])
            #expect(found == [Sample.whole, Sample.whole.replacing("Job", with: "Upload")])
        }
    }

    @Test("the enum of an earlier `#if` clause, in another file, doesn't replace that of the last")
    func lastClause() throws {
        let job = """
            \(Sample.phase)
            class Job {
                #if os(iOS)
                var phase: Mode = .idle
                func turnOff() { phase = .off }
                #else
                \(Sample.property)
                \(Sample.step)
                #endif
            }
            """
        let found = try Sample.machines(in: ["Job.swift": job, "Mode.swift": "enum Mode { case idle, off }"])
        #expect(found.map(\.identifier) == ["Job.Phase"])
        #expect(found.first?.states.map(\.name) == ["idle", "running", "done"])
    }

    @Test("`_phase` in another file says where the computed `phase` starts")
    func underscoredStore() throws {
        let found = try Sample.summaries(of: [
            "Job.swift": "class Job { var _phase: Phase = .running }",
            "Job+Phase.swift": """
                extension Job {
                    \(Sample.phase)
                    var phase: Phase { get { _phase } set { _phase = newValue } }
                    \(Sample.step)
                }
                """,
        ])
        #expect(found == ["Job.Phase high: idle [running] done; idle-running running-done"])
    }

    @Test("a file nested too deep gives one notice, though its outline is read again")
    func oneNotice() throws {
        let deep = String(repeating: "(", count: 300) + "newValue" + String(repeating: ")", count: 300)
        let collector = SourceReadNoticeCollector()
        let found = try SourceReadNotices.$collector.withValue(collector) {
            try Sample.summaries(of: [
                "Job.swift": """
                    class Job {
                        var store: Phase = .idle
                        var phase: Phase { get { store } set { store = \(deep) } }
                    }
                    """,
                "Phase.swift": Sample.phase,
                "Job+Step.swift": "extension Job { \(Sample.step) }",
            ])
        }
        #expect(found == [Sample.whole])
        #expect(collector.notices.count == 1)
        #expect(collector.notices.first?.contains("Job.swift:") == true)
    }
}
