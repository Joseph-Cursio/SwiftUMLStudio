import Gherkin
import GherkinTesting
import Testing

/// Runs every scenario in Specs/Features against SwiftUMLBridgeFramework, each as a test case of
/// its own.
@Suite("Specs/Features")
struct FeatureSpecs {
    /// A file that doesn't parse would otherwise run none of its scenarios, and read as passing.
    @Test("every feature file parses")
    func everyFeatureFileParses() {
        FeatureFiles.shared.recordErrors()
    }

    /// One scenario. A `@wip` one is expected not to pass yet, and fails once it does, so the tag
    /// comes off. It also fails if a mistake in it is what stops it.
    @Test("scenario", arguments: FeatureFiles.shared.scenarios)
    func scenario(_ scenario: FeatureScenario) async throws {
        let runner = ScenarioRunner(registry: try BridgeSteps.registry()) { BridgeWorld() }
        let result = await runner.run(scenario.pickle)
        if scenario.isWorkInProgress, let step = result.mistake {
            Issue.record(
                "\(scenario.testDescription) is tagged @wip, but \"\(step.text)\" stops it before it checks anything.",
                sourceLocation: scenario.sourceLocation(line: step.line)
            )
        }
        scenario.record(
            result,
            addStepsTo: "SwiftUMLBridge/Specs/SwiftUMLBridgeSpecs/BridgeSteps.swift, and the phrase to Specs/STEPS.md"
        )
    }
}
