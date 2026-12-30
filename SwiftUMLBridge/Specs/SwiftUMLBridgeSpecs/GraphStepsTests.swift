import Gherkin
import Testing

/// The steps on activity diagrams, dependency graphs, component diagrams, class boxes and Core Data
/// models, tested as `BridgeStepsTests` tests the others: each failing scenario says something false,
/// and the step that checks it must fail.
@Suite("Graph steps")
struct GraphStepsTests {
    typealias Case = BridgeStepsTests.Case

    static let order = #"""
        Given the Swift source:
          """
          struct Order: Codable {
              let id: Int
              func place() { if isPaid { send() } }
          }
          """

        """#
    static let ways = """
        Then the ways through Order.place are:
        | from | to | when |
        | start | isPaid | |
        | isPaid | send() | true |
        | isPaid | end | false |
        | send() | end | |

        """
    static let boxes = """
        Then the class diagram's boxes are:
        | type | kind | member |
        | Order | struct | ~id : Int |
        | Order | struct | ~place |

        """
    static let types = """
        Then the dependencies between types are:
        | from | to | kind |
        | Order | Codable | conforms |

        """

    /// Two modules that import each other.
    static let imports = #"""
        Given the Swift file "App/Main.swift":
          """
          import Net
          """
        And the Swift file "Net/Client.swift":
          """
          import App
          """

        """#
    static let modules = "Then the dependencies between modules are:\n| from | to |\n| App | Net |\n| Net | App |\n"

    static let package = #"""
        Given the Swift file "Package.swift":
          """
          // swift-tools-version: 6.0
          import PackageDescription
          let package = Package(name: "Shop", targets: [
              .target(name: "App", dependencies: ["Net"]), .target(name: "Net"),
          ])
          """
        And the Swift file "Sources/App/App.swift":
          """
          public struct Main {}
          """
        And the Swift file "Sources/Net/Client.swift":
          """
          struct Client {}
          """

        """#
    static let components = """
        Then the components are:
        | component | kind | provides |
        | Net | library | |
        | App | library | Main |

        """
    static let uses = "Then the dependencies between components are:\n| from | to |\n| App | Net |\n"

    static let failingDiagrams: [Case] = [
        Case(
            testDescription: "a way left out",
            steps: order + ways.replacing("| send() | end | |\n", with: ""),
            failingStep: "the ways through Order.place are:",
            message: "the feature has 3 rows, and the result has 4 rows"
        ),
        Case(
            testDescription: "a way to the wrong step",
            steps: order + ways.replacing("| isPaid | end | false |", with: "| isPaid | send() | false |"),
            failingStep: "the ways through Order.place are:",
            message: "+ | isPaid | end    | false"
        ),
        Case(
            testDescription: "conditions the table has no column for",
            steps: order + "Then the ways through Order.place are:\n| from | to |\n",
            failingStep: "the ways through Order.place are:",
            message: "The columns of the table"
        ),
        Case(
            testDescription: "the ways through a method there isn't",
            steps: order + ways.replacing("Order.place", with: "Order.send"),
            failingStep: "the ways through Order.send are:",
            message: "Order.send is not an entry point."
        ),
        Case(
            testDescription: "a member left out",
            steps: order + boxes.replacing("| Order | struct | ~place |\n", with: ""),
            failingStep: "the class diagram's boxes are:",
            message: "the feature has 1 row, and the result has 2 rows"
        ),
        Case(
            testDescription: "a wrong kind of box",
            steps: order + boxes.replacing("struct", with: "class"),
            failingStep: "the class diagram's boxes are:",
            message: "+ | Order | struct"
        ),
        Case(
            testDescription: "words that aren't in the class diagram",
            steps: order + "Then the class diagram mentions \"Draft\"\n",
            failingStep: "the class diagram mentions \"Draft\"",
            message: "PlantUML has no \"Draft\"."
        ),
    ]

    static let failingDependencies: [Case] = [
        Case(
            testDescription: "a wrong kind of dependency",
            steps: order + types.replacing("conforms", with: "inherits"),
            failingStep: "the dependencies between types are:",
            message: "+ | Order | Codable | conforms"
        ),
        Case(
            testDescription: "no dependencies where there is one",
            steps: order + "Then there are no dependencies between types\n",
            failingStep: "there are no dependencies between types",
            message: "the feature has 0 rows, and the result has 1 row"
        ),
        Case(
            testDescription: "a type on a cycle that isn't",
            steps: order + "Then the types on a cycle are \"Order\"\n",
            failingStep: "the types on a cycle are \"Order\"",
            message: "On a cycle in PlantUML: nothing."
        ),
        Case(
            testDescription: "a module left out",
            steps: imports + modules.replacing("| Net | App |\n", with: ""),
            failingStep: "the dependencies between modules are:",
            message: "the feature has 1 row, and the result has 2 rows"
        ),
        Case(
            testDescription: "a module on a cycle left out",
            steps: imports + "Then the modules on a cycle are \"App\"\n",
            failingStep: "the modules on a cycle are \"App\"",
            message: "On a cycle in PlantUML: App, Net."
        ),
        Case(
            testDescription: "no cycle where there is one",
            steps: imports + "Then no modules are on a cycle\n",
            failingStep: "no modules are on a cycle",
            message: "On a cycle in PlantUML: App, Net."
        ),
        Case(
            testDescription: "a component left out",
            steps: package + components.replacing("| Net | library | |\n", with: ""),
            failingStep: "the components are:",
            message: "the feature has 1 row, and the result has 2 rows"
        ),
        Case(
            testDescription: "a component that provides nothing",
            steps: package + components.replacing("Main", with: ""),
            failingStep: "the components are:",
            message: "+ | App       | library | Main"
        ),
        Case(
            testDescription: "an arrow between components the wrong way",
            steps: package + uses.replacing("| App | Net |", with: "| Net | App |"),
            failingStep: "the dependencies between components are:",
            message: "The arrows in PlantUML"
        ),
        Case(
            testDescription: "components with no package",
            steps: order + components,
            failingStep: "the components are:",
            message: "The scenario has no"
        ),
        Case(
            testDescription: "a Core Data model that isn't XML",
            steps: "Given the Core Data model \"School.xcdatamodeld\":\n\"\"\"\n<model>\n\"\"\"\n"
                + "Then there are no entities\n",
            failingStep: "the Core Data model \"School.xcdatamodeld\":",
            message: "The model isn't well-formed XML."
        ),
        Case(
            testDescription: "a file outside the scenario's folder",
            steps: order.replacing("source:", with: "file \"../Order.swift\":") + types,
            failingStep: "the Swift file \"../Order.swift\":",
            message: "../Order.swift"
        ),
    ]

    @Test("a step fails on a scenario that is wrong", arguments: failingDiagrams + failingDependencies)
    func theStepFails(_ glue: Case) async throws {
        try await BridgeStepsTests().theStepFails(glue)
    }

    static let passing: [String] = [
        [order, ways, boxes, types, "And no types are on a cycle\nAnd the class diagram mentions \"Order\"\n"].joined(),
        [imports, modules, "And the modules on a cycle are \"App, Net\"\n"].joined(),
        [package, components, uses].joined(),
        [BridgeStepsTests.nothing, "Then there are no dependencies between types\n"].joined(),
    ]

    @Test("every step passes on a scenario that is right", arguments: passing)
    func theScenarioPasses(steps: String) async throws {
        let result = try await BridgeStepsTests.run(steps)
        #expect(result.passed, "\(String(describing: result.failure))")
    }

    @Test("the two formats of an activity diagram have to agree")
    func activityFormatsDiffer() {
        let diagram = ActivityDiagramText(
            plantUML: "@startuml\n[*] --> [*]\n@enduml",
            mermaid: "flowchart TD\nN0([\"start\"])\nN1([\"end\"])\nN2[\"send()\"]\nN0 --> N2\nN2 --> N1"
        )
        #expect(throws: StepFailure.self) { try diagram.ways() }
    }

    @Test("the two formats of a class diagram have to agree on the members")
    func classFormatsDiffer() {
        let differing = ClassBoxesText(
            plantUML: "class \"Order\" as Order << (S, skyBlue) struct >> { \n  ~id : Int \n}",
            mermaid: "class Order[\"Order\"] {\n    <<struct>>\n    +Int id\n}"
        )
        #expect(throws: StepFailure.self) { try differing.rows() }
    }

    @Test("the two formats of a component diagram have to agree on what is provided")
    func componentFormatsDiffer() {
        let diagram = ComponentDiagramText(
            plantUML: "component \"Net\" as Net <<library>> {\n[Client]\n}", mermaid: "subgraph Net[\"Net\"]\nend"
        )
        #expect(throws: StepFailure.self) { try diagram.components() }
    }

    @Test("a line that isn't known isn't left out")
    func unknownLines() throws {
        #expect(DependencyGraphText(text: "@startuml\nleft to right direction\n@enduml").arrows.count == 1)
        let activity = ActivityDiagramText(plantUML: "@startuml\nhide empty\n@enduml", mermaid: "flowchart TD")
        #expect(throws: StepFailure.self) { try activity.ways() }
        let component = ComponentDiagramText(plantUML: "skinparam x", mermaid: "")
        #expect(throws: StepFailure.self) { try component.components() }
        let unread = ClassBoxesText(plantUML: "class \"Order\" as Order << (S, skyBlue) a struct >> {\n}", mermaid: "")
        #expect(try unread.rows().map(\.kind) == ["?"])
    }
}
