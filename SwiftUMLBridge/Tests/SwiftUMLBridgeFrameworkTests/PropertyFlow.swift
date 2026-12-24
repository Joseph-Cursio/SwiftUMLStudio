import Testing

/// Statements in `case .idle:` of a switch over `phase`, and the arrows they draw, as `idle>done`.
struct PropertyFlow: CustomTestStringConvertible {
    let testDescription: String
    let body: String
    let arrows: Set<String>

    init(_ name: String, _ body: String, _ arrows: Set<String>) {
        testDescription = name
        self.body = body
        self.arrows = arrows
    }

    static let paths = [
        Self(
            "fatalError in a closure ends only the closure",
            """
            phase = .loading
            run { fatalError() }
            if ready { phase = .paused }
            phase = .done
            """,
            ["idle>loading", "loading>paused", "loading>done", "paused>done"]
        ),
        Self(
            "fatalError ends a path",
            """
            phase = .loading
            if ready { phase = .paused } else { fatalError() }
            phase = .done
            """,
            ["idle>loading", "loading>paused", "paused>done"]
        ),
        Self("guard", "guard ready else { phase = .failed; return }; phase = .done", ["idle>failed", "idle>done"]),
        Self(
            "return", "phase = .loading; if ready { phase = .done; return }; phase = .failed",
            ["idle>loading", "loading>done", "loading>failed"]
        ),
        Self(
            "a closure leaves the state as it was", "phase = .loading; run { phase = .done }; phase = .failed",
            ["idle>loading", "loading>done", "loading>failed"]
        ),
        Self("a closure on the right side", "phase = await run { phase = .loading }", ["idle>loading"]),
        Self(
            "a defer leaves the state as it was", "defer { phase = .done }; phase = .loading",
            ["idle>done", "idle>loading"]
        ),
        Self(
            "bodies of a local type and a local variable",
            """
            phase = .loading
            class Local { init() { return }; deinit { return } }
            var size: Int { return 1 }
            if ready { phase = .paused }
            phase = .done
            """,
            ["idle>loading", "loading>paused", "loading>done", "paused>done"]
        ),
        Self(
            "a labeled if",
            """
            check: if ready { phase = .loading; if late { break check }; phase = .paused }
            phase = .done
            """,
            ["idle>loading", "loading>paused", "idle>done", "loading>done", "paused>done"]
        ),
        Self(
            "a break in a nested switch",
            """
            switch event { case .stop: phase = .paused; break; default: return }
            phase = .done
            """,
            ["idle>paused", "paused>done"]
        ),
    ]

    static let loops = [
        Self(
            "break in a labeled if leaves the loop",
            """
            while true {
                phase = .loading
                check: if ready { break }
                phase = .paused
            }
            phase = .done
            """,
            ["idle>loading", "loading>paused", "paused>loading", "loading>done"]
        ),
        Self(
            "break", "while true { phase = .loading; if ready { break }; phase = .paused }; phase = .done",
            ["idle>loading", "loading>paused", "paused>loading", "loading>done"]
        ),
        Self(
            "break to a label", "outer: while true { while true { phase = .loading; break outer } }; phase = .done",
            ["idle>loading", "loading>done"]
        ),
        Self(
            "continue", "for _ in all { phase = .loading; if ready { continue }; phase = .done }",
            ["idle>loading", "loading>done", "loading>loading", "done>loading"]
        ),
        Self(
            "continue to a label",
            """
            outer: for _ in all { phase = .loading; for _ in all { phase = .paused; continue outer }; phase = .done
            return }
            """,
            ["idle>loading", "loading>paused", "loading>done", "paused>loading"]
        ),
        Self("repeat runs at least once", "repeat { phase = .loading } while ready; phase = .done", [
            "idle>loading", "loading>loading", "loading>done",
        ]),
        Self(
            "a loop in a loop",
            "for _ in all { phase = .loading; while true { if ready { break }; phase = .paused } }; phase = .done",
            [
                "idle>loading", "loading>loading", "paused>loading", "loading>paused", "paused>paused",
                "idle>done", "loading>done", "paused>done",
            ]
        ),
    ]

    static let errors = [
        Self(
            "try before the property",
            """
            phase = .loading
            try await phase = fetch()
            phase = .done
            """,
            ["idle>loading"]
        ),
        Self(
            "throw",
            """
            do {
                phase = .loading
                if late { phase = .done; throw Late() }
                phase = .paused
            } catch { phase = .failed }
            """,
            ["idle>loading", "loading>done", "loading>paused", "done>failed"]
        ),
        Self(
            "try? and try! throw nothing",
            "do { _ = try? fetch(); _ = try! fetch(); phase = .loading; try fetch() } catch { phase = .failed }",
            ["idle>loading", "loading>failed"]
        ),
        Self(
            "for try", "do { phase = .loading; for try await _ in all { phase = .paused } } catch { phase = .failed }",
            ["idle>loading", "loading>paused", "paused>paused", "loading>failed", "paused>failed"]
        ),
        Self(
            "a catch that doesn't match lets the error out",
            """
            do {
                do { phase = .loading; try fetch() } catch is Late { return }
            } catch { phase = .failed }
            """,
            ["idle>loading", "loading>failed"]
        ),
        Self(
            "a catch that matches everything doesn't",
            """
            do {
                do { phase = .loading; try fetch(); return } catch let error { phase = .paused }
                try fetch()
            } catch { phase = .failed }
            """,
            ["idle>loading", "loading>paused", "paused>failed"]
        ),
    ]
}
