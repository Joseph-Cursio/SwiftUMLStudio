import Gherkin
import Testing

/// The steps on ER diagrams, tested as `BridgeStepsTests` tests the others: each failing scenario
/// says something false, and the step that checks it must fail.
@Suite("ER diagram steps")
struct EntityStepsTests {
    typealias Case = BridgeStepsTests.Case

    /// An entity with a key that isn't its first attribute, one with nothing in it, and a relationship.
    static let library = #"""
        Given the Swift source:
          """
          @Model final class Book {
              var title: String?
              var id: UUID
              var author: Author
          }
          @Model final class Author {}
          """

        """#
    static let entities = """
        Then the entities are:
        | entity | attribute | type | marker |
        | Book | title | String? | |
        | Book | id | UUID | PK |
        | Author | | | |

        """
    static let relationship = "Book }o--|| Author : author"

    static let failing: [Case] = [
        Case(
            testDescription: "an entity left out",
            steps: library + entities.replacing("| Author | | | |\n", with: ""),
            failingStep: "the entities are:",
            message: "the feature has 2 rows, and the result has 3 rows"
        ),
        Case(
            testDescription: "a type that isn't optional",
            steps: library + entities.replacing("String?", with: "String"),
            failingStep: "the entities are:",
            message: "+ | Book   | title     | String?"
        ),
        Case(
            testDescription: "a wrong marker",
            steps: library + entities.replacing("PK", with: "UK"),
            failingStep: "the entities are:",
            message: "+ | Book   | id        | UUID    | PK"
        ),
        Case(
            testDescription: "a marker the table has no column for",
            steps: library + "Then the entities are:\n| entity | attribute | type |\n",
            failingStep: "the entities are:",
            message: "The columns of the table"
        ),
        Case(
            testDescription: "no entities where there are some",
            steps: library + "Then there are no entities\n",
            failingStep: "there are no entities",
            message: "The PlantUML ER diagram"
        ),
        Case(
            testDescription: "a wrong relationship",
            steps: library + relationships("Book }o--o| Author : author"),
            failingStep: "the ER diagram's relationships are:",
            message: "+ | \(relationship)"
        ),
        Case(
            testDescription: "a relationship left out",
            steps: library + relationships(""),
            failingStep: "the ER diagram's relationships are:",
            message: "the feature has 0 rows, and the result has 1 row"
        ),
        Case(
            testDescription: "no relationships where there is one",
            steps: library + "Then the ER diagram has no relationships\n",
            failingStep: "the ER diagram has no relationships",
            message: "+ | \(relationship)"
        ),
        Case(
            testDescription: "no relationships where there are no entities",
            steps: BridgeStepsTests.nothing + "Then the ER diagram has no relationships\n",
            failingStep: "the ER diagram has no relationships",
            message: "There are no entities."
        ),
        Case(
            testDescription: "a wrong PlantUML diagram",
            steps: library + "Then the PlantUML ER diagram is:\n\"\"\"\n@startuml\n@enduml\n\"\"\"\n",
            failingStep: "the PlantUML ER diagram is:",
            message: "The PlantUML ER diagram: the feature has 2 rows"
        ),
        Case(
            testDescription: "a wrong Mermaid diagram",
            steps: library + "Then the Mermaid ER diagram is:\n\"\"\"\nerDiagram\n\"\"\"\n",
            failingStep: "the Mermaid ER diagram is:",
            message: "The Mermaid ER diagram: the feature has 1 row"
        ),
    ]

    @Test("a step fails on a scenario that is wrong", arguments: failing)
    func theStepFails(_ glue: Case) async throws {
        try await BridgeStepsTests().theStepFails(glue)
    }

    @Test("every step passes on a scenario that is right")
    func theScenarioPasses() async throws {
        let found = try await BridgeStepsTests.run(
            Self.library + Self.entities + Self.relationships(Self.relationship) + """
                And the Mermaid ER diagram is:
                \"""
                erDiagram
                    \(Self.relationship)
                    Book {
                        String title
                        UUID id PK
                    }
                    Author {
                    }
                \"""

                """
        )
        #expect(found.passed, "\(String(describing: found.failure))")

        let nothing = try await BridgeStepsTests.run(BridgeStepsTests.nothing + "Then there are no entities\n")
        #expect(nothing.passed, "\(String(describing: nothing.failure))")
    }

    @Test("each format's relationships are checked", arguments: ["PlantUML", "Mermaid"])
    func eachFormat(wrong: String) {
        let other = "Book }o--o| Author : author"
        let diagram = EntityDiagramText(
            plantUML: wrong == "PlantUML" ? other : Self.relationship,
            mermaid: wrong == "Mermaid" ? other : Self.relationship
        )
        #expect { try BridgeSteps.checkRelationships(in: diagram, are: Self.relationship) } throws: { error in
            "\(error)".contains("The relationships in \(wrong)")
        }
    }

    @Test("the two formats have to agree on everything but types and order", arguments: [
        ("  * id : UUID", "UUID id"),
        ("  id : UUID", "UUID key"),
        ("  id : UUID <<transient>>", "UUID id"),
    ])
    func formatsDiffer(plantUML: String, mermaid: String) {
        let diagram = EntityDiagramText(
            plantUML: "@startuml\nentity \"Book\" {\n\(plantUML)\n}\n@enduml",
            mermaid: "erDiagram\n    Book {\n        \(mermaid)\n    }"
        )
        #expect(throws: StepFailure.self) { try diagram.columns() }
    }

    @Test("an entity in one format only is a difference")
    func missingEntity() {
        let box = "Book {\nUUID id\n}\n"
        let plantUML = "entity \"Book\" {\nid : UUID\n}\n"
        let onlyMermaid = EntityDiagramText(plantUML: plantUML, mermaid: box + "Author {\n}\n")
        #expect(throws: StepFailure.self) { try onlyMermaid.columns() }
        let onlyPlantUML = EntityDiagramText(plantUML: plantUML + "entity \"Author\" {\n}\n", mermaid: box)
        #expect(throws: StepFailure.self) { try onlyPlantUML.columns() }
    }

    @Test("a line outside the boxes that isn't known is listed as a relationship")
    func unknownLines() {
        let diagram = EntityDiagramText(
            plantUML: "@startuml\nhide circle\nentity \"Book\" {\n}\n@enduml", mermaid: "erDiagram\n    direction LR"
        )
        #expect(diagram.plantUML.relationships == ["hide circle"])
        #expect(diagram.mermaid.relationships == ["direction LR"])
    }

    private static func relationships(_ lines: String) -> String {
        "Then the ER diagram's relationships are:\n\"\"\"\n\(lines)\n\"\"\"\n"
    }
}
