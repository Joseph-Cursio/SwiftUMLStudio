import Gherkin
import Testing

/// The steps on which files are read, tested as `BridgeStepsTests` tests the others: each failing
/// scenario says something false, and the step that checks it must fail.
@Suite("File steps")
struct FileStepsTests {
    typealias Case = BridgeStepsTests.Case

    static let files = "Given the files:\n| file |\n| App/Main.swift |\n| App/notes.txt |\n| Tests/Main.swift |\n"
    static let configuration = "Given the configuration:\n\"\"\"\nfiles:\n  exclude: [Tests]\n\"\"\"\n"

    static let failing: [Case] = [
        Case(
            testDescription: "a file left out",
            steps: files + "Then the files read are:\n| file |\n| App/Main.swift |\n",
            failingStep: "the files read are:",
            message: "+ | Tests/Main.swift"
        ),
        Case(
            testDescription: "a file that isn't read",
            steps: files + "Then the files read from \"App\" are:\n| file |\n| App/Main.swift |\n| App/notes.txt |\n",
            failingStep: "the files read from \"App\" are:",
            message: "- | App/notes.txt"
        ),
        Case(
            testDescription: "a file that the configuration leaves out",
            steps: files + configuration
                + "Then the files read are:\n| file |\n| App/Main.swift |\n| Tests/Main.swift |\n",
            failingStep: "the files read are:",
            message: "- | Tests/Main.swift"
        ),
        Case(
            testDescription: "no files where there is one",
            steps: files + "Then no files are read from \"Tests\"\n",
            failingStep: "no files are read from \"Tests\"",
            message: "The files are: Tests/Main.swift."
        ),
        Case(
            testDescription: "no list of files",
            steps: "Then no files are read from \"Tests\"\n",
            failingStep: "no files are read from \"Tests\"",
            message: "No files yet"
        ),
        Case(
            testDescription: "two lists of files",
            steps: files + files,
            failingStep: "the files:",
            message: "The scenario lists the files twice."
        ),
        Case(
            testDescription: "a file listed twice",
            steps: "Given the files:\n| file |\n| App/Main.swift |\n| App/main.swift |\n",
            failingStep: "the files:",
            message: "The scenario lists a file twice."
        ),
        Case(
            testDescription: "a list of files after Swift code",
            steps: BridgeStepsTests.nothing + files,
            failingStep: "the files:",
            message: "both Swift code and a list of files"
        ),
        Case(
            testDescription: "Swift code after a list of files",
            steps: files + BridgeStepsTests.nothing,
            failingStep: "the Swift source:",
            message: "both Swift code and a list of files"
        ),
        Case(
            testDescription: "a list with another column",
            steps: "Given the files:\n| path |\n| App/Main.swift |\n",
            failingStep: "the files:",
            message: "The columns of the table"
        ),
        Case(
            testDescription: "a file outside the working directory",
            steps: "Given the files:\n| file |\n| ../Main.swift |\n",
            failingStep: "the files:",
            message: "isn't the path of a file in the working directory"
        ),
        Case(
            testDescription: "files listed after they were read",
            steps: files + configuration + "Then no files are read from \"Tests\"\n" + files,
            failingStep: "the files:",
            message: "every Given comes before the first Then"
        ),
    ]

    @Test("a step fails on a scenario that is wrong", arguments: failing)
    func theStepFails(_ glue: Case) async throws {
        try await BridgeStepsTests().theStepFails(glue)
    }

    @Test("every step passes on a scenario that is right")
    func theScenarioPasses() async throws {
        let result = try await BridgeStepsTests.run(Self.files + Self.configuration + """
            Then the files read are:
            | file           |
            | App/Main.swift |
            And the files read from "App Tests" are:
            | file           |
            | App/Main.swift |
            And no files are read from "Tests"

            """)
        #expect(result.passed, "\(String(describing: result.failure))")
    }
}
