import Gherkin
import Testing

/// The steps on class diagrams, tested as `BridgeStepsTests` tests the others: each failing
/// scenario says something false, and the step that checks it must fail.
@Suite("Class diagram steps")
struct ClassDiagramStepsTests {
    typealias Case = BridgeStepsTests.Case

    /// A superclass, and a nested type, which only PlantUML draws a relationship for.
    static let animals = #"""
        Given the Swift source:
          """
          class Animal {}
          class Dog: Animal { struct Collar {} }
          """

        """#
    /// Only a nested type.
    static let nested = docString("Given the Swift source:", "struct Outer { struct Inner {} }")
    static let inheritance = "Animal <|-- Dog : inherits"
    static let nesting = "Dog +-- Dog.Collar"

    static let failingRelationships: [Case] = [
        Case(
            testDescription: "a relationship left out",
            steps: animals + mermaid([]),
            failingStep: "the Mermaid class diagram's relationships are:",
            message: "the feature has 0 rows, and the result has 1 row"
        ),
        Case(
            testDescription: "a relationship that isn't there",
            steps: animals + mermaid([inheritance, nesting]),
            failingStep: "the Mermaid class diagram's relationships are:",
            message: "- | Dog +-- Dog.Collar"
        ),
        Case(
            testDescription: "a wrong arrow",
            steps: animals + mermaid(["Animal <|.. Dog : inherits"]),
            failingStep: "the Mermaid class diagram's relationships are:",
            message: "+ | \(inheritance)"
        ),
        Case(
            testDescription: "relationships in the wrong order",
            steps: animals + relationships([nesting, inheritance], of: "the PlantUML class diagram"),
            failingStep: "the PlantUML class diagram's relationships are:",
            message: "The relationships in PlantUML: the rows differ"
        ),
        Case(
            testDescription: "both formats, where PlantUML differs",
            steps: animals + relationships([inheritance], of: "the class diagram"),
            failingStep: "the class diagram's relationships are:",
            message: "The relationships in PlantUML: the feature has 1 row, and the result has 2 rows"
        ),
        Case(
            testDescription: "both formats, where Mermaid differs",
            steps: animals + relationships([inheritance, nesting], of: "the class diagram"),
            failingStep: "the class diagram's relationships are:",
            message: "The relationships in Mermaid: the feature has 2 rows, and the result has 1 row"
        ),
        Case(
            testDescription: "no relationships where there is one",
            steps: animals + "Then the class diagram has no relationships\n",
            failingStep: "the class diagram has no relationships",
            message: "+ | \(inheritance)"
        ),
        Case(
            testDescription: "no relationships where only PlantUML has one",
            steps: nested + "Then the class diagram has no relationships\n",
            failingStep: "the class diagram has no relationships",
            message: "The relationships in PlantUML: the feature has 0 rows, and the result has 1 row"
        ),
        Case(
            testDescription: "relationships under a step that says there are none",
            steps: nested + docString("Then the class diagram has no relationships", nesting),
            failingStep: "the class diagram has no relationships",
            message: "doesn't read the table or text under it"
        ),
        Case(
            testDescription: "no relationships where one starts as a box does",
            steps: docString("Given the Swift source:", "protocol Pet: class {}")
                + "Then the class diagram has no relationships\n",
            failingStep: "the class diagram has no relationships",
            message: "+ | class <|.. Pet : inherits"
        ),
    ]

    static let failingConfiguration: [Case] = [
        Case(
            testDescription: "a configuration the CLI would refuse",
            steps: animals + configuration("elements:\n  showGenerics: sometimes"),
            failingStep: "the configuration:",
            message: "showGenerics"
        ),
        Case(
            testDescription: "two configurations",
            steps: animals + configuration("format: mermaid") + configuration("format: mermaid"),
            failingStep: "the configuration:",
            message: "The scenario gives the configuration twice."
        ),
        Case(
            testDescription: "a configuration given after the files were read",
            steps: animals + mermaid([inheritance]) + configuration("format: mermaid"),
            failingStep: "the configuration:",
            message: "every Given comes before the first Then"
        ),
        Case(
            testDescription: "a relationship from a file the configuration leaves out",
            steps: animals
                + docString("Given the Swift file \"Cat.swift\":", "class Cat: Animal {}")
                + configuration("files:\n  exclude: [\"**/Cat.swift\"]")
                + mermaid([inheritance, "Animal <|-- Cat : inherits"]),
            failingStep: "the Mermaid class diagram's relationships are:",
            message: "the feature has 2 rows, and the result has 1 row"
        ),
        Case(
            testDescription: "a configuration that leaves out every file",
            steps: animals + configuration("files:\n  exclude: [\"**/*.swift\"]") + mermaid([]),
            failingStep: "the Mermaid class diagram's relationships are:",
            message: "The configuration leaves out every file."
        ),
        Case(
            testDescription: "a configuration whose label the feature leaves out",
            steps: animals + configuration("relationships:\n  inheritance:\n    label: is a") + mermaid([inheritance]),
            failingStep: "the Mermaid class diagram's relationships are:",
            message: "+ | Animal <|-- Dog : is a"
        ),
    ]

    @Test("a step fails on a scenario that is wrong", arguments: failingRelationships + failingConfiguration)
    func theStepFails(_ glue: Case) async throws {
        try await BridgeStepsTests().theStepFails(glue)
    }

    @Test("every step passes on a scenario that is right")
    func theScenarioPasses() async throws {
        let inBothFormats = try await BridgeStepsTests.run(
            Self.animals
                + Self.relationships([Self.inheritance, Self.nesting], of: "the PlantUML class diagram")
                + Self.mermaid([Self.inheritance])
        )
        #expect(inBothFormats.passed, "\(String(describing: inBothFormats.failure))")

        let excluded = try await BridgeStepsTests.run(
            "Given the Swift source:\n\"\"\"\nclass Dog: Animal {}\n\"\"\"\n"
                + Self.configuration("relationships:\n  inheritance:\n    exclude: [Animal]")
                + "Then the class diagram has no relationships\n"
                + Self.relationships([], of: "the class diagram")
        )
        #expect(excluded.passed, "\(String(describing: excluded.failure))")
    }

    @Test("a line that is neither a box nor known is listed as a relationship")
    func unknownLines() {
        let diagram = ClassDiagramText(text: """
            @startuml
            ' STYLE START
            hide empty members
            ' STYLE END
            set namespaceSeparator none

            class "Animal" as Animal << (C, darkSeaGreen) >> {
              ~name : String
            }
            Animal ..> Food : eats
            note as Reminder
            @enduml
            """)
        #expect(diagram.relationships == ["Animal ..> Food : eats", "note as Reminder"])

        let unclosed = ClassDiagramText(text: "classDiagram\nclass Dog[\"Dog\"] {\nAnimal <|-- Dog : inherits")
        #expect(unclosed.relationships == ["class Dog[\"Dog\"] {"])
    }

    @Test("a format the scenarios don't know is a mistake")
    func unknownFormat() async throws {
        let steps = Self.animals + Self.relationships([Self.inheritance], of: "the Nomnoml class diagram")
        let result = try await BridgeStepsTests.run(steps)
        #expect(result.mistake?.text == "the Nomnoml class diagram's relationships are:")
    }

    private static func mermaid(_ lines: [String]) -> String {
        relationships(lines, of: "the Mermaid class diagram")
    }

    private static func relationships(_ lines: [String], of diagram: String) -> String {
        docString("Then \(diagram)'s relationships are:", lines.joined(separator: "\n"))
    }

    private static func configuration(_ yaml: String) -> String {
        docString("Given the configuration:", yaml)
    }

    private static func docString(_ step: String, _ content: String) -> String {
        "\(step)\n\"\"\"\n\(content)\n\"\"\"\n"
    }
}
