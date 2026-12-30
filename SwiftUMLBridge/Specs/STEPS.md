# Step vocabulary

The phrases the feature files in `Features/` may use, what each one means to a reader, and what its step definition does. Keep the list small: a new phrase belongs here only when no existing one can say it. Steps describe what a user sees (the code, and what is found in it), never how the framework is built.

The step definitions are in `SwiftUMLBridgeSpecs/BridgeSteps.swift` and the `BridgeSteps+….swift` files beside it, exactly the phrases below, and the state a scenario builds up is in `SwiftUMLBridgeSpecs/BridgeWorld.swift`. `SwiftUMLBridgeSpecs/BridgeStepsTests.swift`, with the other `…StepsTests.swift` files beside it, runs each step against scenarios that say something false, so a check that stopped checking would fail there. The steps use only the framework's public API, with a plain `import SwiftUMLBridgeFramework`, as the CLI does. Each scenario gets a world of its own, so scenarios run in parallel.

A phrase is literal text with four parameters: `{int}`, `{float}`, `{word}` (anything up to whitespace) and `{string}` (in double or single quotes, which the value leaves out). That is SwiftGherkin's subset of Cucumber Expressions: `(s)` and `/` are literal, not optional text or alternatives, and `\{` stands for a brace. A phrase matches a step's whole text, whatever its keyword. A step two phrases match fails as ambiguous.

## Swift source

| Phrase | Means | Step definition |
|---|---|---|
| `Given the Swift source:` and a `"""swift` doc string | The one file that is read. Code that doesn't parse fails the step, as the parser would repair it and the scenario would be about the repaired code. Code that parses doesn't have to compile. | Adds a file called `Source.swift`. |
| `Given the Swift file {string}:` and a `"""swift` doc string | One of several files, by name, read in the order of the scenario. | Adds a file of that name, with its folders. The name can be a path, such as `Sources/Net/Client.swift`, that stays in the scenario's folder. |

## Configuration

| Phrase | Means | Step definition |
|---|---|---|
| `Given the configuration:` and a `"""yaml` doc string | What the config file holds, as [the reference](../../docs/user/reference.md) describes it. The defaults stand for what it leaves out, except that a `relationships` block takes away the labels `inherits` and `conforms to` unless it gives them. `files.include` and `files.exclude` choose among the scenario's files in the steps on class diagrams and on which files are read. The steps on dependency graphs use only `elements.havingAccessLevel` and `elements.exclude`, as `deps` does. No other step uses the configuration. | Reads it with `ConfigurationProvider().loadConfiguration(at:)`, as `--config` does, so a value the CLI would refuse fails the step. A key the CLI doesn't know is ignored, as it is there. |

## State machines

The files are read at the first of these steps, by `StateMachineGenerator().findCandidates(for:)`, from a temporary folder. `swiftumlbridge state --list` prints the candidates, their confidence and their notes, and `--state` draws one's states and transitions.

| Phrase | Means | Step definition |
|---|---|---|
| `Then the candidates are:` and a table of `candidate`, `confidence` and, if wanted, `note` | Every candidate, sorted by name as `--list` prints them. **note** is what `--list` prints under the candidate: why its confidence isn't high, that its enum has different cases in different places, or which transitions and cases its diagram leaves out. Several are joined with a space; empty when there is none. | `identifier`, `confidence` and `notes` of each candidate. |
| `Then there are no candidates` | Nothing was found. | The list is empty. |
| `Then the candidate {word} has {word} confidence` | There is one candidate called that, with `high`, `medium` or `low` confidence. It is the one `its` means in the steps after. | `confidence` of the candidate with that `identifier`. |
| `Then its states are:` and a table of `state`, `initial` and `final` | Every state, in the order of the enum's cases. **initial** and **final** are `yes` or empty. | `states`. |
| `Then its transitions are:` and a table of `from`, `to`, `trigger` and `guard` | Every transition, in the order of the source. **from** is `*` when the state it starts from is unknown, which a diagram draws as `[*]`, **trigger** is the function it is in, or else the property, or `init`, `deinit` or `subscript`, without the `()` that a diagram adds to a function and `init`, and **guard** is its `where` clause. The guard column can be left out only when no transition has a guard. | `transitions`. |

## Class diagrams

The diagram is `ClassDiagramGenerator().generateScript(for:with:)`'s, under the scenario's configuration. The steps compare its text, as `swiftumlbridge classdiagram --output consoleOnly` prints it, and those on relationships only the lines that draw one: `ClassDiagramText` takes out the boxes and the lines around them, and keeps every other line.

| Phrase | Means | Step definition |
|---|---|---|
| `Then the class diagram's boxes are:` and a table of `type`, `kind` and `member` | Every box with its members, in the order of the diagram: protocols first and extensions last. A box with nothing in it has one row, with no member. **member** is as PlantUML writes it, such as `-note : String?`, since Mermaid puts the type first. | `ClassBoxesText` reads both formats, and fails if they differ in the boxes with members, or in the names and signs of the members. |
| `Then the class diagram mentions {string}` | Both formats have these words somewhere. Only for what has no other step. | Looks for the text. |
| `Then the class diagram's relationships are:` and a doc string | Every relationship, a line each, in the order of the diagram: supertypes first, a protocol's before other types' and an extension's last, then nested types, then the types extensions extend. PlantUML and Mermaid both write exactly these lines. | Compares both formats, PlantUML first. |
| `Then the PlantUML class diagram's relationships are:` and a doc string | The same for PlantUML alone, where the two differ. An empty doc string means there are none. | Compares PlantUML. |
| `Then the Mermaid class diagram's relationships are:` and a doc string | The same for Mermaid alone. | Compares Mermaid. |
| `Then the class diagram has no relationships` | The diagram has no arrow in either format. | Both lists are empty. |

## Sequence diagrams

The diagram is `SequenceDiagramGenerator().generateScript(for:entryType:entryMethod:depth:with:)`'s, as `swiftumlbridge sequence --entry` prints it. `{word}` is the entry point, written as after `--entry`: `Order.place`. Unless a step says otherwise, it checks PlantUML and then Mermaid, whose texts `SequenceDiagramText` reads. Each step fails if there is no such entry point, except the one that says so.

| Phrase | Means | Step definition |
|---|---|---|
| `Then the calls from {word} are:` and a table of `from`, `to`, `call` and `async` | Every arrow and note, in the order of the diagram, as deep as it goes without `--depth`. **to** is `?` for a call that isn't resolved, which the diagram has a note for. **async** is `yes` for an asynchronous arrow, and can be left out only when there is none. A note doesn't say, so it is empty for `?`, even with `await`. | Compares the calls in both formats. |
| `Then the calls from {word} at depth {int} are:` and the same table | The same with `--depth`. | Passes `depth`. |
| `Then {word} makes no calls` | The method is found, and its diagram has no arrow and no note. | Both lists are empty. |
| `Then {word} is not an entry point` | No diagram can start there. The command warns of it. | `foundEntry` is false. |
| `Then the entry points are:` and a table of `entry point` | The name of every method that a diagram can start from, sorted, as the app lists them. Methods with one name are one row. | `findEntryPoints(for:)`. |
| `Then the PlantUML sequence diagram from {word} is:` and a doc string | The whole text, line by line. | Compares PlantUML. |
| `Then the Mermaid sequence diagram from {word} is:` and a doc string | The same for Mermaid. | Compares Mermaid. |

## ER diagrams

The diagram is `ERDiagramGenerator().generateScript(for:with:)`'s, as `swiftumlbridge er` prints it. `EntityDiagramText` reads both formats. Each step on entities or relationships fails if there are no entities, except the one that says so.

| Phrase | Means | Step definition |
|---|---|---|
| `Then the entities are:` and a table of `entity`, `attribute`, `type` and `marker` | Every entity with its attributes, in the order of the source. An entity with none has one row, with only its name. **type** is as PlantUML writes it, since Mermaid can't write `[Int]` or `Int?`. **marker** is `PK`, `UK` or `transient`, or empty, and can be left out only when nothing is marked. | Compares both formats' boxes, and fails if they differ in more than types and in PlantUML's putting the keys first. |
| `Then there are no entities` | There is no diagram. The command fails with an error. | The text is empty. |
| `Then the ER diagram's relationships are:` and a doc string | Every relationship, a line each, in the order of the diagram: file by file, and in each file those with `@Relationship` first. Both formats write exactly these lines, but for Mermaid's indentation. | Compares both formats, PlantUML first. |
| `Then the ER diagram has no relationships` | Neither format has a relationship. | Both lists are empty. |
| `Then the PlantUML ER diagram is:` and a doc string | The whole text, line by line. | Compares PlantUML. |
| `Then the Mermaid ER diagram is:` and a doc string | The same for Mermaid. | Compares Mermaid. |

## Core Data models

| Phrase | Means | Step definition |
|---|---|---|
| `Given the Core Data model {string}:` and a `"""xml` doc string | A model that Xcode's editor saved, called something like `School.xcdatamodeld`, with one version, whose `contents` file is the doc string. The steps on ER diagrams read it. | Writes the bundle, and passes its path. XML that isn't well formed fails the step, as the command would leave the model out. |

## Activity diagrams

The diagram is `ActivityDiagramGenerator().generateScript(for:entryType:entryMethod:with:)`'s, as `swiftumlbridge activity --entry` prints it. `ActivityDiagramText` reads both formats.

| Phrase | Means | Step definition |
|---|---|---|
| `Then the ways through {word} are:` and a table of `from`, `to` and `when` | Every arrow, by what the steps it joins say, in the order of the steps in the source, with two exceptions: a `join` comes before the steps that lead to it, and the condition of a `repeat` before its body. `start` and `end` are the method's, and `fork` and `join` are the bars around what runs at the same time. A place where branches meet says nothing, so it is left out: what comes before it goes to what comes after. One that nothing leads to has a row with an empty **from**. **when** is what the arrow says, and can be left out only when no arrow says anything. | Fails if there is no such entry point, if the formats differ, or if either has a line that isn't known. |

## Dependency graphs

The graph is `DependencyGraphGenerator().generateScript(for:mode:with:)`'s, under the scenario's configuration, as `swiftumlbridge deps` prints it, or `deps --modules`. `DependencyGraphText` reads PlantUML and then Mermaid.

| Phrase | Means | Step definition |
|---|---|---|
| `Then the dependencies between types are:` and a table of `from`, `to` and `kind` | Every arrow, in the order of the graph. **kind** is `inherits` or `conforms`, which only PlantUML writes. | Compares the arrows in both formats. |
| `Then there are no dependencies between types` | The graph has no arrow. | Both lists are empty. |
| `Then the dependencies between modules are:` and a table of `from` and `to` | Every arrow, in the order of the graph. | Compares the arrows in both formats. |
| `Then the types on a cycle are {string}` and `Then the modules on a cycle are {string}` | Every one that the graph marks, sorted, with commas between. | PlantUML's note, and the nodes that Mermaid colours. |
| `Then no types are on a cycle` and `Then no modules are on a cycle` | The graph marks nothing. | Both lists are empty. |

## Component diagrams

The scenario's files are a package, with a `Package.swift`, which `SPMPackageReader.describe(at:)` reads by running `swift package describe`. The diagram is `ComponentDiagramGenerator().generateScript(forPackage:packageRoot:with:)`'s, as `swiftumlbridge component --package` prints it.

| Phrase | Means | Step definition |
|---|---|---|
| `Then the components are:` and a table of `component`, `kind` and `provides` | Every box, in the order of the diagram. **kind** is `library` or `executable`, which only PlantUML writes. **provides** is the types in the box, with commas between. | Fails if the formats differ in more than the kinds. |
| `Then the dependencies between components are:` and a table of `from` and `to` | Every arrow, in the order of the diagram. | Compares both formats, PlantUML first. |

## Files

The files are chosen by `FileCollector().getFiles(for:in:honoring:)`, as for `swiftumlbridge classdiagram`, in a temporary folder that stands for the working directory.

| Phrase | Means | Step definition |
|---|---|---|
| `Given the files:` and a table of `file` | The files in the working directory, by their paths from it. They are empty: only which are read matters. A scenario has these or Swift code, not both. | Writes them, with their folders. |
| `Then the files read are:` and a table of `file` | Every file that the command reads without a path, sorted by path. One that is read twice is listed twice. | Compares the paths. |
| `Then the files read from {string} are:` and the same table | The same with paths, separated by spaces as on the command line. | Passes the paths. |
| `Then no files are read from {string}` | Those paths leave nothing. The command fails with an error. | The list is empty. |

## Tags

| Tag | Means |
|---|---|
| `@undecided` | The scenario states what happens today, which may not be what should happen. Its comment says what the question is, and links its issue. It runs like any other scenario, and its test case's name ends in `[@undecided]`. |
| `@wip` | The scenario states what should happen, and isn't expected to pass yet. Its comment says what happens today, and links its issue. Its failure is recorded as a known issue, and once it passes the test fails at the scenario's line, saying to take the tag off. A step no definition matches, or a `Given` that fails, still fails the test. |
