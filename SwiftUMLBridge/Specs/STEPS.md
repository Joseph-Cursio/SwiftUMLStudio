# Step vocabulary

The phrases the feature files in `Features/` may use, what each one means to a reader, and what its step definition does. Keep the list small: a new phrase belongs here only when no existing one can say it. Steps describe what a user sees (the code, and what is found in it), never how the framework is built.

The step definitions are in `SwiftUMLBridgeSpecs/BridgeSteps.swift`, exactly the phrases below, and the state a scenario builds up is in `SwiftUMLBridgeSpecs/BridgeWorld.swift`. `SwiftUMLBridgeSpecs/BridgeStepsTests.swift`, with `ClassDiagramStepsTests.swift` beside it, runs each step against scenarios that say something false, so a check that stopped checking would fail there. The steps use only the framework's public API, with a plain `import SwiftUMLBridgeFramework`, as the CLI does. Each scenario gets a world of its own, so scenarios run in parallel.

A phrase is literal text with four parameters: `{int}`, `{float}`, `{word}` (anything up to whitespace) and `{string}` (in double or single quotes, which the value leaves out). That is SwiftGherkin's subset of Cucumber Expressions: `(s)` and `/` are literal, not optional text or alternatives, and `\{` stands for a brace. A phrase matches a step's whole text, whatever its keyword. A step two phrases match fails as ambiguous.

## Swift source

| Phrase | Means | Step definition |
|---|---|---|
| `Given the Swift source:` and a `"""swift` doc string | The one file that is read. Code that doesn't parse fails the step, as the parser would repair it and the scenario would be about the repaired code. Code that parses doesn't have to compile. | Adds a file called `Source.swift`. |
| `Given the Swift file {string}:` and a `"""swift` doc string | One of several files, by name, read in the order of the scenario. | Adds a file of that name. |

## Configuration

| Phrase | Means | Step definition |
|---|---|---|
| `Given the configuration:` and a `"""yaml` doc string | What the config file holds, as [the reference](../../docs/user/reference.md) describes it. The defaults stand for what it leaves out, except that a `relationships` block takes away the labels `inherits` and `conforms to` unless it gives them. `files.include` and `files.exclude` choose among the scenario's files. The state-machine steps don't use it. | Reads it with `ConfigurationProvider().loadConfiguration(at:)`, as `--config` does, so a value the CLI would refuse fails the step. A key the CLI doesn't know is ignored, as it is there. |

## State machines

The files are read at the first of these steps, by `StateMachineGenerator().findCandidates(for:)`, from a temporary folder. `swiftumlbridge state --list` prints the candidates, their confidence and their notes, and `--state` draws one's states and transitions.

| Phrase | Means | Step definition |
|---|---|---|
| `Then the candidates are:` and a table of `candidate`, `confidence` and, if wanted, `note` | Every candidate, sorted by name as `--list` prints them. **note** is what `--list` prints under the candidate: why its confidence isn't high, that its enum has different cases in different places, or which transitions and cases its diagram leaves out. Several are joined with a space; empty when there is none. | `identifier`, `confidence` and `notes` of each candidate. |
| `Then there are no candidates` | Nothing was found. | The list is empty. |
| `Then the candidate {word} has {word} confidence` | There is one candidate called that, with `high`, `medium` or `low` confidence. It is the one `its` means in the steps after. | `confidence` of the candidate with that `identifier`. |
| `Then its states are:` and a table of `state`, `initial` and `final` | Every state, in the order of the enum's cases. **initial** and **final** are `yes` or empty. | `states`. |
| `Then its transitions are:` and a table of `from`, `to`, `trigger` and `guard` | Every transition, in the order of the source. **from** is `*` when the state it starts from is unknown, which a diagram draws as `[*]`, **trigger** is the function it is in, and **guard** is its `where` clause. The guard column can be left out only when no transition has a guard. | `transitions`. |

## Class diagrams

The diagram is `ClassDiagramGenerator().generateScript(for:with:)`'s, under the scenario's configuration. The steps compare its text, as `swiftumlbridge classdiagram --output consoleOnly` prints it, but only the lines that draw a relationship: `ClassDiagramText` takes out the boxes and the lines around them, and keeps every other line.

| Phrase | Means | Step definition |
|---|---|---|
| `Then the class diagram's relationships are:` and a doc string | Every relationship, a line each, in the order of the diagram: supertypes first, a protocol's before other types' and an extension's last, then nested types, then the types extensions extend. PlantUML and Mermaid both write exactly these lines. | Compares both formats, PlantUML first. |
| `Then the PlantUML class diagram's relationships are:` and a doc string | The same for PlantUML alone, where the two differ. An empty doc string means there are none. | Compares PlantUML. |
| `Then the Mermaid class diagram's relationships are:` and a doc string | The same for Mermaid alone. | Compares Mermaid. |
| `Then the class diagram has no relationships` | The diagram has no arrow in either format. | Both lists are empty. |

## Tags

| Tag | Means |
|---|---|
| `@undecided` | The scenario states what happens today, which may not be what should happen. Its comment says what the question is, and links its issue. It runs like any other scenario, and its test case's name ends in `[@undecided]`. |
| `@wip` | The scenario states what should happen, and isn't expected to pass yet. Its comment says what happens today, and links its issue. Its failure is recorded as a known issue, and once it passes the test fails at the scenario's line, saying to take the tag off. A step no definition matches, or a `Given` that fails, still fails the test. |
