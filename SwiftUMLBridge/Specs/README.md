# Specs: living documentation

What SwiftUMLBridge finds in Swift source, and what it draws, written as Gherkin scenarios that run as tests, so the documentation can't quietly become wrong. Each scenario gives some Swift code and says exactly what the framework makes of it.

**Status: executed by `swift test`.** Every scenario is a test case of the `SwiftUMLBridgeSpecs` target, run against `SwiftUMLBridgeFramework` through its public API, and CI's `bridge` job runs them with the unit tests. A file that doesn't parse fails the run, naming its file and line, rather than being left out.

## Running them

From the repository's root:

```bash
swift test --package-path SwiftUMLBridge --filter '^SwiftUMLBridgeSpecs\.'
```

That runs the scenarios, and the tests of their steps. Each scenario's test case is named by its file, line and name, such as `detection.feature:14 A traffic light`; an outline's line is its example row's. A failure says which step failed and why, with the feature's rows beside the actual ones, and points at the step's line in the `.feature` file, so Xcode opens the feature there. A step no definition matches fails too, with the definition to write, and so does a scenario with no steps.

## Layout

```
SwiftUMLBridge/Specs/
  README.md              this file
  STEPS.md               the step vocabulary: every phrase a feature may use, and what it does
  Features/
    class/               swiftumlbridge classdiagram
    er/                  swiftumlbridge er
    files/               the files that classdiagram reads
    sequence/            swiftumlbridge sequence
    state/               swiftumlbridge state
  SwiftUMLBridgeSpecs/   the test target: the step definitions, their own tests, and the tests that run every feature
```

- [class/relationships.feature](Features/class/relationships.feature): which inheritance, conformance, extension and nesting arrows a class diagram has, in PlantUML and Mermaid, and what the configuration changes about them.
- [state/detection.feature](Features/state/detection.feature): which enum-and-property pairs become state-machine candidates, at what confidence, with which transitions, triggers and guards, and which states are initial or final.
- [sequence/calls.feature](Features/sequence/calls.feature): which calls a sequence diagram has, which type each goes to or that it isn't resolved, how far they are followed, and which methods a diagram can start from.
- [er/entities.feature](Features/er/entities.feature): which SwiftData models, attributes and relationships an ER diagram has, and how they are marked.
- [files/exclude_paths.feature](Features/files/exclude_paths.feature): which files the paths, `files.include` and `files.exclude` leave in.

The parser and runner are [SwiftGherkin](https://github.com/Joseph-Cursio/SwiftGherkin)'s, not Cucumber's: a package with no dependencies of its own, which only the `SwiftUMLBridgeSpecs` target uses. It reads English keywords only, and its step phrases are a subset of Cucumber Expressions (STEPS.md says which). It is stricter than Cucumber wherever a slip would let a scenario pass having checked nothing: a scenario with no steps fails, an outline needs at least one example row, and a line under a Scenario, Background or Examples that looks like a step or keyword written wrongly (`then` in lower case, `Scenario` without its colon) is a parse error, not description.

## Reading a feature

- A `Rule:` groups the scenarios that show one rule.
- Tables and lists of relationships hold everything there is, in order: every candidate, state, transition, arrow, call, attribute or file. One left out fails the scenario.
- `@undecided` marks a scenario that states what happens today, which may not be what should happen. It runs like any other.
- `@wip` marks a scenario that states what should happen and doesn't yet. Its failure is recorded as a known issue, and once it passes the test fails at the scenario's line, saying to take the tag off. A step no definition matches, or a `Given` that fails, still fails the test.
- The comment above either one says what the question or the bug is, and links its GitHub issue.
