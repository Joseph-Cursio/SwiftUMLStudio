import Gherkin
import Testing

/// The step definitions themselves. Each failing scenario here says something false, so the step
/// that checks it must fail: if it passed, a feature that said the same would pass too, and the
/// documentation would be wrong unnoticed. The passing one shows the failures aren't just a step
/// that always fails.
@Suite("Step definitions")
struct BridgeStepsTests {
    struct Case: Sendable, CustomTestStringConvertible {
        let testDescription: String
        /// The scenario's steps, as under `Scenario:`.
        let steps: String
        /// The text of the step that must stop it.
        let failingStep: String
        /// Words its failure must hold.
        let message: String
    }

    /// Two states, one transition with a guard and one without, and high confidence.
    static let job = #"""
        Given the Swift source:
          """
          enum Phase { case idle, done }
          final class Job {
              var phase: Phase = .idle
              func start() {
                  switch phase {
                  case .idle where isReady: phase = .done
                  case .done: phase = .idle
                  default: break
                  }
              }
          }
          """

        """#
    static let namedJob = job + "Then the candidate Job.Phase has high confidence\n"
    /// Swift with no state machine in it.
    static let nothing = #"""
        Given the Swift source:
          """
          let one = 1
          """

        """#

    static let failingCandidates: [Case] = [
        Case(
            testDescription: "a candidate left out",
            steps: job + "Then the candidates are:\n| candidate | confidence |\n",
            failingStep: "the candidates are:",
            message: "the feature has 0 rows, and the result has 1 row"
        ),
        Case(
            testDescription: "a candidate that isn't there",
            steps: nothing + "Then the candidates are:\n| candidate | confidence |\n| Job.Phase | high |\n",
            failingStep: "the candidates are:",
            message: "the feature has 1 row, and the result has 0 rows"
        ),
        Case(
            testDescription: "a wrong confidence in the table",
            steps: job + "Then the candidates are:\n| candidate | confidence |\n| Job.Phase | low |\n",
            failingStep: "the candidates are:",
            message: "+ | Job.Phase | high"
        ),
        Case(
            testDescription: "a note there isn't",
            steps: job + """
                Then the candidates are:
                | candidate | confidence | note     |
                | Job.Phase | high       | Guessed. |

                """,
            failingStep: "the candidates are:",
            message: "the rows differ"
        ),
        Case(
            testDescription: "no candidates where there is one",
            steps: job + "Then there are no candidates\n",
            failingStep: "there are no candidates",
            message: "The candidates are: Job.Phase."
        ),
        Case(
            testDescription: "a wrong confidence",
            steps: job + "Then the candidate Job.Phase has medium confidence\n",
            failingStep: "the candidate Job.Phase has medium confidence",
            message: "The confidence of Job.Phase"
        ),
        Case(
            testDescription: "a candidate by a wrong name",
            steps: job + "Then the candidate Job.State has high confidence\n",
            failingStep: "the candidate Job.State has high confidence",
            message: "No candidate is called Job.State. The candidates are: Job.Phase."
        ),
    ]

    static let failingDetails: [Case] = [
        Case(
            testDescription: "a wrong initial state",
            steps: namedJob + "And its states are:\n| state | initial | final |\n| idle | | |\n| done | yes | |\n",
            failingStep: "its states are:",
            message: "the rows differ"
        ),
        Case(
            testDescription: "a wrong final state",
            steps: namedJob + "And its states are:\n| state | initial | final |\n| idle | yes | |\n| done | | yes |\n",
            failingStep: "its states are:",
            message: "the rows differ"
        ),
        Case(
            testDescription: "transitions in the wrong order",
            steps: namedJob + """
                And its transitions are:
                | from | to   | trigger | guard   |
                | done | idle | start   |         |
                | idle | done | start   | isReady |

                """,
            failingStep: "its transitions are:",
            message: "the rows differ"
        ),
        Case(
            testDescription: "a wrong trigger",
            steps: namedJob + """
                And its transitions are:
                | from | to   | trigger | guard   |
                | idle | done | start   | isReady |
                | done | idle | stop    |         |

                """,
            failingStep: "its transitions are:",
            message: "the rows differ"
        ),
        Case(
            testDescription: "a guard left out",
            steps: namedJob + """
                And its transitions are:
                | from | to   | trigger |
                | idle | done | start   |
                | done | idle | start   |

                """,
            failingStep: "its transitions are:",
            message: "The columns of the table"
        ),
        Case(
            testDescription: "a column the step doesn't know",
            steps: namedJob + "And its states are:\n| state | initial | final | color |\n| idle | yes | | red |\n",
            failingStep: "its states are:",
            message: "The columns of the table"
        ),
        Case(
            testDescription: "its, before a candidate is named",
            steps: job + "Then its states are:\n| state | initial | final |\n| idle | yes | |\n| done | | |\n",
            failingStep: "its states are:",
            message: "\"its\" means no candidate yet"
        ),
    ]

    static let failingSource: [Case] = [
        Case(
            testDescription: "Swift that doesn't parse",
            steps: "Given the Swift source:\n\"\"\"\nfunc f( -> Int { 1 }\n\"\"\"\nThen there are no candidates\n",
            failingStep: "the Swift source:",
            message: "The Swift code doesn't parse"
        ),
        Case(
            testDescription: "no Swift at all",
            steps: "Then there are no candidates\n",
            failingStep: "there are no candidates",
            message: "No Swift code yet"
        ),
        Case(
            testDescription: "two files with one name",
            steps: nothing + nothing + "Then there are no candidates\n",
            failingStep: "the Swift source:",
            message: "The scenario writes Source.swift twice."
        ),
        Case(
            testDescription: "a file that isn't Swift",
            steps: "Given the Swift file \"notes.txt\":\n\"\"\"\nlet one = 1\n\"\"\"\n",
            failingStep: "the Swift file \"notes.txt\":",
            message: "isn't the name of a Swift file"
        ),
        Case(
            testDescription: "a file written after the files were read",
            steps: nothing + "Then there are no candidates\n"
                + "Given the Swift file \"Late.swift\":\n\"\"\"\nlet two = 2\n\"\"\"\n",
            failingStep: "the Swift file \"Late.swift\":",
            message: "every Given comes before the first Then"
        ),
    ]

    @Test("a step fails on a scenario that is wrong", arguments: failingCandidates + failingDetails + failingSource)
    func theStepFails(_ glue: Case) async throws {
        let result = try await Self.run(glue.steps)
        let failure = try #require(result.failure, "It passed: \(result.steps.map(\.step.text))")
        #expect(failure.step.text == glue.failingStep)
        guard case let .failed(message) = failure.status else {
            Issue.record("Expected the step to fail, but it is \(failure.status).")
            return
        }
        #expect(message.contains(glue.message), "\(message)")
    }

    @Test("every step passes on a scenario that is right")
    func theScenarioPasses() async throws {
        let result = try await Self.run(Self.namedJob + """
            And the candidates are:
            | candidate | confidence | note |
            | Job.Phase | high       |      |
            And its states are:
            | state | initial | final |
            | idle  | yes     |       |
            | done  |         |       |
            And its transitions are:
            | from | to   | trigger | guard   |
            | idle | done | start   | isReady |
            | done | idle | start   |         |

            """)
        #expect(result.passed, "\(String(describing: result.failure))")
    }

    @Test("a mistake in a scenario is told from a check that fails", arguments: [
        ("Given the Swift source:\n\"\"\"\nfunc f( {\n\"\"\"\nThen there are no candidates\n", "the Swift source:"),
        (nothing + "Then there are no candidate\n", "there are no candidate"),
        (job + "Then there are no candidates\n", nil),
        (nothing + "Then there are no candidates\n", nil),
    ])
    func mistake(steps: String, mistake: String?) async throws {
        let result = try await Self.run(steps)
        #expect(result.mistake?.text == mistake)
    }

    private static func run(_ steps: String) async throws -> ScenarioResult {
        let source = "Feature: F\nScenario: S\n" + steps
        let pickle = try #require(PickleCompiler.compile(GherkinParser.parse(source, uri: "glue.feature")).first)
        return await ScenarioRunner(registry: try BridgeSteps.registry()) { BridgeWorld() }.run(pickle)
    }
}
