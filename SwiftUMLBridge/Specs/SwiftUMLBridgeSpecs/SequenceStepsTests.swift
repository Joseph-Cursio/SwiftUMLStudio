import Gherkin
import Testing

/// The steps on sequence diagrams, tested as `BridgeStepsTests` tests the others: each failing
/// scenario says something false, and the step that checks it must fail.
@Suite("Sequence diagram steps")
struct SequenceStepsTests {
    typealias Case = BridgeStepsTests.Case

    /// A call that is resolved, one that is asynchronous and one that isn't resolved, and a call two
    /// deep. `pack` calls nothing.
    static let order = #"""
        Given the Swift source:
          """
          struct Order {
              func place() async {
                  check()
                  await Mailer.send()
                  printer.start()
              }
              func check() { pack() }
              func pack() {}
          }
          """

        """#
    static let header = "| from | to | call | async |\n"
    static let direct = first + later
    static let first = "| Order | Order | check() | |\n"
    static let later = """
        | Order | Mailer | send() | yes |
        | Order | ? | start() | |

        """
    static let second = "| Order | Order | pack() | |\n"

    static let failing: [Case] = [
        Case(
            testDescription: "a call left out",
            steps: order + "Then the calls from Order.place are:\n" + header + direct,
            failingStep: "the calls from Order.place are:",
            message: "The calls in PlantUML: the feature has 3 rows, and the result has 4 rows"
        ),
        Case(
            testDescription: "a call deeper than the depth",
            steps: order + "Then the calls from Order.place at depth 1 are:\n" + header + direct + second,
            failingStep: "the calls from Order.place at depth 1 are:",
            message: "the feature has 4 rows, and the result has 3 rows"
        ),
        Case(
            testDescription: "a wrong type",
            steps: order + "Then the calls from Order.check are:\n| from | to | call |\n| Order | Mailer | pack() |\n",
            failingStep: "the calls from Order.check are:",
            message: "+ | Order | Order  | pack()"
        ),
        Case(
            testDescription: "an asynchronous call the table doesn't say is one",
            steps: order + """
                Then the calls from Order.place at depth 1 are:
                | from  | to     | call    |
                | Order | Order  | check() |
                | Order | Mailer | send()  |
                | Order | ?      | start() |

                """,
            failingStep: "the calls from Order.place at depth 1 are:",
            message: "The columns of the table"
        ),
        Case(
            testDescription: "the calls of a method there isn't",
            steps: order + "Then the calls from Order.cancel are:\n| from | to | call |\n",
            failingStep: "the calls from Order.cancel are:",
            message: "Order.cancel is not an entry point."
        ),
        Case(
            testDescription: "an entry with no type",
            steps: order + "Then the calls from place are:\n| from | to | call |\n",
            failingStep: "the calls from place are:",
            message: "isn't written as an entry point is"
        ),
        Case(
            testDescription: "no calls where there is one",
            steps: order + "Then Order.check makes no calls\n",
            failingStep: "Order.check makes no calls",
            message: "+ | Order | Order | pack()"
        ),
        Case(
            testDescription: "no calls of a method there isn't",
            steps: order + "Then Order.cancel makes no calls\n",
            failingStep: "Order.cancel makes no calls",
            message: "Order.cancel is not an entry point."
        ),
        Case(
            testDescription: "an entry point that is said not to be one",
            steps: order + "Then Order.pack is not an entry point\n",
            failingStep: "Order.pack is not an entry point",
            message: "Order.pack is an entry point."
        ),
        Case(
            testDescription: "an entry point left out",
            steps: order + "Then the entry points are:\n| entry point |\n| Order.check |\n| Order.place |\n",
            failingStep: "the entry points are:",
            message: "+ | Order.pack"
        ),
        Case(
            testDescription: "a wrong line in PlantUML",
            steps: order
                + "Then the PlantUML sequence diagram from Order.pack is:\n\"\"\"\n@startuml\n@enduml\n\"\"\"\n",
            failingStep: "the PlantUML sequence diagram from Order.pack is:",
            message: "The PlantUML sequence diagram: the feature has 2 rows"
        ),
        Case(
            testDescription: "a wrong line in Mermaid",
            steps: order + "Then the Mermaid sequence diagram from Order.pack is:\n"
                + "\"\"\"\nsequenceDiagram\n%% title: Order.pack\nparticipant Order\n\"\"\"\n",
            failingStep: "the Mermaid sequence diagram from Order.pack is:",
            message: "the feature has 3 rows, and the result has 4 rows"
        ),
    ]

    @Test("a step fails on a scenario that is wrong", arguments: failing)
    func theStepFails(_ glue: Case) async throws {
        try await BridgeStepsTests().theStepFails(glue)
    }

    @Test("every step passes on a scenario that is right")
    func theScenarioPasses() async throws {
        let result = try await BridgeStepsTests.run(Self.order + """
            Then the calls from Order.place are:
            \(Self.header)\(Self.first)\(Self.second)\(Self.later)
            And the calls from Order.place at depth 1 are:
            \(Self.header)\(Self.direct)
            And Order.pack makes no calls
            And Order.cancel is not an entry point
            And the entry points are:
            | entry point |
            | Order.check |
            | Order.pack  |
            | Order.place |
            And the PlantUML sequence diagram from Order.pack is:
            \"""
            @startuml
            title Order.pack
            participant Order

            @enduml
            \"""

            """)
        #expect(result.passed, "\(String(describing: result.failure))")
    }

    @Test("each format is checked", arguments: ["PlantUML", "Mermaid"])
    func eachFormat(wrong: String) {
        let table = DataTable(rows: [["from", "to", "call"], ["Order", "Order", "check()"]])
        let diagrams = [("PlantUML", "Order -> Order : "), ("Mermaid", "Order->>Order: ")].map { format, arrow in
            (format: format, text: arrow + (format == wrong ? "pack()" : "check()"))
        }
        #expect { try BridgeSteps.checkCalls(diagrams, against: table) } throws: { error in
            "\(error)".contains("The calls in \(wrong)")
        }
    }

    @Test("a line that isn't known is listed as a call")
    func unknownLines() {
        let diagram = SequenceDiagramText(text: """
            @startuml
            title Order.place
            participant Order

            Order -> Order : check()
            activate Order
            @enduml
            """)
        #expect(diagram.calls.map(\.row) == [["Order", "Order", "check()", ""], ["activate Order", "?", "", ""]])
    }
}
