@testable import SwiftUMLBridgeFramework
import Testing

/// Where the state is followed to through each kind of statement (#323). The rules that matter to a
/// reader of a diagram are in `Specs/Features/state/detection.feature`.
@Suite("Property states")
struct PropertyStatesTests {
    static let nestedSwitches = [
        PropertyFlow(
            "default after a loop has come round from a case that was ruled out",
            """
            repeat {
                switch phase {
                case .idle: continue
                case .paused where late: continue
                default: phase = .loading; return
                }
            } while ready
            phase = .done
            """,
            ["idle>done"]
        ),
        PropertyFlow(
            "one after a value that can't be read on some paths",
            """
            if let saved { phase = saved }
            switch phase { case .idle, .paused: log(); default: return }
            phase = .done
            """,
            ["idle>done", "paused>done"]
        ),
        PropertyFlow(
            "one whose known case is given a value that can't be read",
            """
            switch phase { case .paused: log(); default: phase = next() }
            phase = .done
            """,
            ["*>done"]
        ),
        PropertyFlow(
            "default with every known case ruled out",
            """
            switch phase { case .idle: phase = .loading; default: phase = .failed }
            """,
            ["idle>loading"]
        ),
        PropertyFlow(
            "one where every known case is ruled out",
            """
            switch phase {
            case .idle: log()
            default:
                switch phase { case .failed: log(); default: break }
            }
            phase = .loading
            """,
            ["idle>loading"]
        ),
        PropertyFlow(
            "one that waits for a state other code sets",
            """
            phase = .loading
            await wait()
            switch phase { case .paused: break; default: return }
            if late { phase = .failed }
            phase = .done
            """,
            ["idle>loading", "paused>failed", "paused>done", "failed>done"]
        ),
        PropertyFlow(
            "throwing from one",
            """
            do {
                switch phase { case .paused: throw Late(); default: phase = .loading }
                try fetch()
            } catch { phase = .failed }
            """,
            ["idle>loading", "loading>failed"]
        ),
        PropertyFlow(
            "continuing a loop from one",
            """
            for _ in all {
                switch phase { case .paused: continue; default: phase = .loading }
            }
            phase = .done
            """,
            ["idle>loading", "loading>loading", "idle>done", "loading>done"]
        ),
        PropertyFlow(
            "one that only reads the property",
            """
            phase = .loading; switch phase { case .idle, .paused: log(); case .loading: log(); default: break }
            phase = .done
            """,
            ["idle>loading", "loading>done"]
        ),
        PropertyFlow(
            "a case the code before rules out, as an await may change the property",
            "await wait(); switch phase { case .paused: phase = .loading; default: return }; phase = .done",
            ["paused>loading", "loading>done"]
        ),
        PropertyFlow(
            "default is what is left", "switch phase { case .paused: return; default: phase = .loading }",
            ["idle>loading"]
        ),
        PropertyFlow(
            "default counts a case with a where",
            """
            switch phase { case .idle where ready: return
            default: phase = .loading }
            """,
            ["idle>loading"]
        ),
        PropertyFlow(
            "a case in an #if isn't in every build",
            """
            switch phase {
            #if DEBUG
            case .idle: return
            #endif
            default: phase = .loading
            }
            """,
            ["idle>loading"]
        ),
        PropertyFlow(
            "a pattern that can't be read", "switch phase { case let current: log(current) }; phase = .loading",
            ["idle>loading"]
        ),
        PropertyFlow(
            "leaving a loop from one",
            """
            while true { switch phase { case .paused: return; default: break }; break }
            phase = .done
            """,
            ["idle>done"]
        ),
        PropertyFlow(
            "one that says what a value that can't be read is",
            "phase = next(); switch phase { case .paused: log(); default: return }; phase = .done",
            ["paused>done"]
        ),
    ]

    @Test(
        "a path is followed",
        arguments: PropertyFlow.paths + PropertyFlow.loops + PropertyFlow.errors + nestedSwitches
    )
    func followed(flow: PropertyFlow) throws {
        let source = """
        enum Phase { case idle, loading, paused, done, failed }
        final class Job {
            var phase: Phase = .idle
            func load() async throws {
                switch phase {
                case .idle:
                    \(flow.body)
                default: break
                }
            }
        }
        """
        let machine = try #require(StateMachineExtractor.extract(from: source).first)
        #expect(Set(machine.transitions.map { "\($0.from)>\($0.toState)" }) == flow.arrows)
    }
}
