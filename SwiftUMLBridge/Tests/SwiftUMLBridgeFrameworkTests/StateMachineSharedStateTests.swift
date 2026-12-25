@testable import SwiftUMLBridgeFramework
import Testing

/// Properties that share a state, such as a computed one and the one that stores its value, are one
/// machine (#313).
@Suite("State machines that share a state")
struct StateMachineSharedStateTests {
    private static let phase = "enum Phase { case idle, running, done }\n"

    private func names(_ source: String) -> [String] {
        StateMachineExtractor.extract(from: source).map(\.identifier)
    }

    private static let sharedStateSources: [String] = [
        "var one: Phase { get { lock.withLock { _one } } set { lock.withLock { _one = newValue } } }",
        "var one: Phase { get { self._one } set { self._one = newValue } }",
        "var one: Phase { get { Self._one } set { Self._one = newValue } }",
        "var one: Phase { get { Job._one } set { Job._one = newValue } }",
        "var one: Phase { get { store.other == nil ? _one : .idle } set { _one = newValue } }",
        "var one: Phase { _read { yield _one } _modify { yield &_one } }",
        "var one: Phase { get { load() } set { save(newValue) } }",
        "var one: Phase { get { two } set { two = newValue } }\n"
            + "var two: Phase { get { _one } set { _one = newValue } }; func both() { two = .done }",
        "var one: Phase { get { two } set { two = newValue } }\n"
            + "var two: Phase { get { _one } set { _one = newValue } }",
        "\n#if DEBUG\nvar one: Phase { get { _one } set { _one = newValue } }\n#else\nvar one: Phase = .idle\n#endif\n",
    ]

    /// Code that has the lock sets the stored property itself.
    @Test("a stored property and a computed one that can be for it are one machine", arguments: sharedStateSources)
    func computedProperty(property: String) {
        let machines = StateMachineExtractor.extract(from: Self.phase + """
            final class Job {
                private var _one: Phase = .idle
                \(property)
                func start() { switch one { case .idle: one = .running; default: break } }
                func finish() { switch _one { case .running: _one = .done; default: break } }
            }
            """)
        #expect(machines.map(\.identifier) == ["Job.Phase"])
        #expect(Set(machines.flatMap(\.transitions).map(\.from)).isSuperset(of: ["idle", "running"]))
        for name in ["Job.Phase.one", "Job.Phase._one"] {
            #expect(StateMachineGenerator.candidates(named: name, in: machines) == machines)
        }
    }

    private static let unclearStorageSources: [String] = [
        "get { load() } set { other = load(); save(newValue) }",
        "get { self.load() } set { other = newValue }",
        "get { isTest ? other : load() } set { save(newValue) }",
        "get { isTest ? other : load() } set { if isTest { other = newValue } else { _one = newValue } }",
        "get { other } set { _one = newValue }",
        "get { other } set(phase) { self._one = phase }",
        "get { queue.sync { [weak self] in self?._one ?? other } } set { _one = newValue }",
        "get { isTest ? other : locked } set { locked = newValue }",
        "get { isTest ? other : locked } set { save(newValue) }",
        "get { isTest ? other : Job.shared._one } set { Job.shared._one = newValue }",
        "get { isTest ? other : shared._one } set { save(newValue) }",
        "get { isTest ? other : self[0] } set { self[0] = newValue }",
        "get { isTest ? other : Job.shared[0] } set { save(newValue) }",
        "get { isTest ? other : Job.shared.load() } set { save(newValue) }",
        "get { isTest ? other : queue.sync(execute: load) } set { save(newValue) }",
        "get { Phase(rawValue: raw) ?? other } set { save(newValue) }",
        "get { .init(rawValue: raw) ?? other } set { save(newValue) }",
        "get { withPhase { $0 == .idle ? other : $0 } } set { withPhase { $0 = newValue } }",
        "get { withPhase { phase in phase == .idle ? other : phase } } set { withPhase { $0 = newValue } }",
    ]

    /// Where the file doesn't tell which property has the value, they stay together, as before.
    @Test("a computed property isn't split from the one that may store it", arguments: unclearStorageSources)
    func unclearStorage(accessors: String) {
        let source = """
            final class Job {
                var _one: Phase = .idle
                var other: Phase = .idle
                var locked: Phase { get { lock.withLock { _one } } set { lock.withLock { _one = newValue } } }
                var one: Phase { \(accessors) }
                func start() { one = .running }
                func finish() { _one = .done }
                func reset() { other = .idle }
            }
            """
        #expect(names(Self.phase + source) == ["Job.Phase"])
    }

    private static let clearStorageSources: [String] = [
        "get { _one } set { other = _one; _one = newValue }",
        "get { self?._one ?? .idle } set { other = one; self?._one = newValue }",
        "get { access(keyPath: \\.one); return _one } set { _one = newValue }",
        "get { lock(); defer { unlock() }; return _one } set { other = _one; _one = newValue }",
        "get { withLock { _one } } set { withLock { _one = newValue } }",
        "get { locked } set { locked = newValue }\n}\nvar locked: Phase { get { _one } set { _one = newValue }",
    ]

    @Test("a computed property is one machine with only the one that stores it", arguments: clearStorageSources)
    func clearStorage(accessors: String) {
        let source = """
            final class Job {
                var _one: Phase = .idle
                var other: Phase = .idle
                var one: Phase { \(accessors) }
                func start() { one = .running }
                func finish() { _one = .done }
                func reset() { other = .idle }
            }
            """
        #expect(names(Self.phase + source) == ["Job.Phase._one", "Job.Phase.other"])
    }

    @Test("a setter that also keeps the last state isn't for that one")
    func previousState() {
        let machines = StateMachineExtractor.extract(from: Self.phase + """
            final class Job {
                var _one: Phase = .idle
                var previous: Phase = .idle
                var one: Phase { get { _one } set { previous = _one; _one = newValue } }
                func start() { one = .running }
                func finish() { _one = .done }
                func reset() { previous = .idle }
            }
            """)
        #expect(machines.map(\.identifier) == ["Job.Phase._one", "Job.Phase.previous"])
        #expect(machines.first?.transitions.map(\.trigger) == ["start", "finish"])
    }

    @Test("a getter that can read two properties leaves all three one machine")
    func unclearProperty() {
        let source = "final class Job { var _one: Phase = .idle; var two: Phase = .idle\n"
            + "var one: Phase { get { isReady ? _one : two } set { _one = newValue } }\n"
            + "func run() { one = .running }; func stop() { _one = .done }; func both() { two = .done } }"
        #expect(names(Self.phase + source) == ["Job.Phase"])
    }

    @Test("a property that only has to do with another has its own machine")
    func observers() {
        let source = "final class Job { var _one: Phase = .idle; var one: Phase = .idle { didSet { _one = .done } }\n"
            + "func run() { one = .running }; func stop() { _one = .done } }"
        #expect(names(Self.phase + source) == ["Job.Phase._one", "Job.Phase.one"])
    }

    @Test("a computed property of another enum with the same name has its own machine")
    func otherEnum() {
        let source = """
            enum Link { enum State { case off, on } }
            final class Job {
                enum State { case idle, running }
                var link: Link.State = .off
                var state: State {
                    get { link == .on ? .running : .idle }
                    set { link = newValue == .running ? .on : .off }
                }
                func connect() { link = .on }
                func stop() { state = .idle }
            }
            """
        #expect(names(source) == ["Job.State.link", "Job.State.state"])
    }

    @Test("a computed property in another file is one machine with the stored one")
    func computedInOtherFile() {
        let files = [
            "class Job { var _one: Phase = .idle; func run() { _one = .running } }",
            "extension Job { var one: Phase { get { _one } set { _one = newValue } }; func stop() { one = .done } }",
        ]
        let machines = StateMachineCandidate.models(
            of: files.flatMap { StateMachineExtractor.candidates(in: Self.phase + $0) }
        )
        #expect(machines.map(\.identifier) == ["Job.Phase"])
        #expect(machines.first?.transitions.map(\.toState) == ["running", "done"])
    }
}
