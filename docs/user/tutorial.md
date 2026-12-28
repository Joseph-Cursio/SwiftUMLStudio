# SwiftUMLBridge Tutorial

This tutorial walks you through generating class diagrams, sequence diagrams, and dependency graphs from a real Swift project step by step. By the end you will have a working class diagram in both PlantUML and Mermaid formats, a configuration file tuned to your project, a sequence diagram tracing calls from an entry-point method, and a dependency graph showing how your types and modules relate.

---

## What You Will Build

You will generate diagrams from the SwiftUMLBridgeFramework source itself — a moderately sized package with classes, structs, protocols, enums, and extensions. The same steps apply to any Swift project.

**Part 1 (Steps 1–9):** A refined class diagram of the public API in both PlantUML and Mermaid.

**Part 2 (Steps 10–12):** A sequence diagram tracing the call graph of `ClassDiagramGenerator.generateScript`.

**Part 3 (Steps 13–16):** A dependency graph exploring type and module relationships across the framework.

**Part 4 (Steps 17–18):** An activity diagram showing the control flow of a single method.

**Part 5 (Steps 19–20):** A state machine diagram auto-detected from an enum-driven type.

**Part 6 (Steps 21–22):** An Entity-Relationship diagram from a project that mixes SwiftData and Core Data.

**Part 7 (Steps 23–24):** A Component diagram from a Swift Package.

**Part 8 (Steps 25–29):** Using the SwiftUML Studio GUI to explore a project visually without touching the terminal.

---

## Prerequisites

- SwiftUMLBridge installed and on your `$PATH` (see [User Guide — Installation](user-guide.md#installation))
- The SwiftUMLStudio project cloned locally

Verify everything is ready:

```bash
swiftumlbridge --version
# 1.0.0   (any version prints here — this tutorial works from 1.0.0 onward)
```

---

## Part 1 — Class Diagrams

### Step 1 — Run With No Configuration

Start with zero configuration to see what the tool produces by default.

```bash
cd /path/to/SwiftUMLStudio/SwiftUMLBridge

swiftumlbridge classdiagram Sources/SwiftUMLBridgeFramework/ --output consoleOnly
```

You will see a block of PlantUML markup on the terminal, starting with `@startuml` and ending with `@enduml`. It will include every Swift type in the framework: classes, structs, protocols, and enums, with all their members.

Now open it as a picture:

```bash
swiftumlbridge classdiagram Sources/SwiftUMLBridgeFramework/ --format svg
```

The diagram is drawn on your Mac and opens in your default app for `.svg` files. Without `--format svg`, PlantUML opens at [planttext.com](https://www.planttext.com), but this diagram is [too big for that](reference.md#diagrams-too-big-for-planttextcom). It is also busy — every internal type and member is shown. The next steps reduce the noise.

---

### Step 2 — Focus on Public API

The framework's public surface is smaller and more useful for documentation purposes. Restrict the diagram to `public` types and members.

To filter by access level you need a configuration file.

**Create `.swiftumlbridge.yml` in the package root:**

```bash
touch /path/to/SwiftUMLStudio/SwiftUMLBridge/.swiftumlbridge.yml
```

Add these contents:

```yaml
elements:
  havingAccessLevel:
    - public
  showMembersWithAccessLevel:
    - public
  showMemberAccessLevelAttribute: true
```

Now run again from the package directory (so the tool finds the config file):

```bash
cd /path/to/SwiftUMLStudio/SwiftUMLBridge

swiftumlbridge classdiagram Sources/SwiftUMLBridgeFramework/ --output consoleOnly
```

The output is now limited to `public` types (`ClassDiagramGenerator`, `Configuration`, `FileCollector`, `SequenceDiagramGenerator`, etc.) and their `public` members.

---

### Step 3 — Clean Up Extensions

`ClassDiagramGenerator` and several other types have extensions. By default each extension is a separate node connected by a dependency arrow, which adds visual clutter. Merge extension members back into their parent types.

Update `.swiftumlbridge.yml`:

```yaml
elements:
  havingAccessLevel:
    - public
  showMembersWithAccessLevel:
    - public
  showMemberAccessLevelAttribute: true
  showExtensions: merged
```

Run and open it:

```bash
swiftumlbridge classdiagram Sources/SwiftUMLBridgeFramework/ --format svg
```

The diagram is now flatter. Extension members appear inline under their parent type, and there are no extension-dependency arrows cluttering the layout.

---

### Step 4 — Suppress Common Protocol Conformances

The `Configuration`, `FileOptions`, and other types conform to `Codable`. That relationship arrow adds noise without adding information in a class-level overview. Exclude it.

```yaml
elements:
  havingAccessLevel:
    - public
  showMembersWithAccessLevel:
    - public
  showMemberAccessLevelAttribute: true
  showExtensions: merged

relationships:
  inheritance:
    exclude:
      - "Codable"
      - "Hashable"
      - "Equatable"
      - "Sendable"
  realize:
    exclude:
      - "Codable"
      - "Hashable"
      - "Equatable"
      - "Sendable"
```

The SVG never draws arrows to types outside your code, so this shows in the PlantUML and Mermaid text. Print it again:

```bash
swiftumlbridge classdiagram Sources/SwiftUMLBridgeFramework/ --output consoleOnly
```

The standard library protocol conformances are gone, leaving only the domain-level relationships.

---

### Step 5 — Add a Title and Theme

Make the diagram self-documenting with page text and a visual theme.

```yaml
elements:
  havingAccessLevel:
    - public
  showMembersWithAccessLevel:
    - public
  showMemberAccessLevelAttribute: true
  showExtensions: merged

relationships:
  inheritance:
    exclude:
      - "Codable"
      - "Hashable"
      - "Equatable"
      - "Sendable"
  realize:
    exclude:
      - "Codable"
      - "Hashable"
      - "Equatable"
      - "Sendable"

theme: minty

texts:
  title: "SwiftUMLBridgeFramework — Public API"
  footer: "Generated by swiftumlbridge 0.3.0"
```

Themes are for PlantUML, which opens at planttext.com. The whole public API is a little too big for that, so open just the emitters:

```bash
swiftumlbridge classdiagram Sources/SwiftUMLBridgeFramework/Emitters/
```

Your browser opens [planttext.com](https://www.planttext.com) with the diagram pre-loaded. You should see a styled diagram with a title bar at the top and a footer.

> **Tip:** Browse available themes in the [Reference Guide — Themes](reference.md#themes). A `minty` theme gives a light pastel look; `hacker` gives a dark green-on-black terminal feel.

---

### Step 6 — Generate a Mermaid Diagram

The same project and config can produce a Mermaid.js diagram with one flag. Mermaid diagrams open in [Mermaid Live](https://mermaid.live) and are natively supported in GitHub Markdown, Notion, and many other tools.

```bash
swiftumlbridge classdiagram Sources/SwiftUMLBridgeFramework/ --format mermaid
```

Your browser opens mermaid.live with the diagram pre-loaded.

To inspect the raw Mermaid markup:

```bash
swiftumlbridge classdiagram Sources/SwiftUMLBridgeFramework/ \
  --format mermaid --output consoleOnly
```

The output starts with `classDiagram` and uses Mermaid class diagram syntax:

```
classDiagram
%% title: SwiftUMLBridgeFramework — Public API
%% footer: Generated by swiftumlbridge 0.3.0
class ClassDiagramGenerator["ClassDiagramGenerator"] {
    <<class>>
    +generate() async
}
...
```

A few things look different in Mermaid output compared to PlantUML:

- Member variables are formatted as `Type name` (type before name) instead of `name : Type`.
- Static members have a `$` suffix (`create()$`) instead of a `{static}` prefix.
- There is no theme, skinparam, or `hide empty members` header.
- The title and footer appear as `%% comment` lines rather than rendered blocks.

> **Note:** The `theme` and `skinparamCommands` settings in your config file are PlantUML-specific and are quietly ignored when generating Mermaid output. This lets you keep a single config file for both formats.

To default to Mermaid without passing the flag every time, add `format: mermaid` to your config:

```yaml
format: mermaid

elements:
  havingAccessLevel:
    - public
  ...
```

---

### Step 7 — Include Only Specific Files

Suppose you want a focused diagram of just the emitter types, without the parsing and model layers. Use `files.include` to restrict which files are parsed.

```yaml
files:
  include:
    - "Sources/SwiftUMLBridgeFramework/Emitters/**/*.swift"

elements:
  havingAccessLevel:
    - public
    - internal
  showMembersWithAccessLevel:
    - public
    - internal
  showMemberAccessLevelAttribute: true
  showExtensions: merged

texts:
  title: "Emitter Layer"
```

With `files.include` set, the positional path arguments are ignored — the glob patterns control which files are parsed.

```bash
swiftumlbridge classdiagram
```

The diagram now shows only the emitter types: `DiagramScript`, `SequenceScript`, `DiagramOutputting`, `ConsolePresenter`, `BrowserPresenter`, `DiagramPresenting`.

---

### Step 8 — Save the Diagram to a File

When you are happy with the output, save it for use in documentation or version control:

```bash
# Save PlantUML
swiftumlbridge classdiagram Sources/SwiftUMLBridgeFramework/ \
  --output consoleOnly > docs/architecture.puml

# Save Mermaid (embeds directly in GitHub Markdown)
swiftumlbridge classdiagram Sources/SwiftUMLBridgeFramework/ \
  --format mermaid --output consoleOnly > docs/architecture.mmd
```

To render PlantUML locally (requires Java and PlantUML):

```bash
java -jar plantuml.jar docs/architecture.puml
# Produces docs/architecture.png
```

To embed a Mermaid diagram in a GitHub README, wrap the saved markup in a code fence:

````markdown
```mermaid
classDiagram
    class MyClass["MyClass"] {
        <<class>>
        +String name
    }
```
````

GitHub renders the diagram inline in the Markdown preview.

---

### Step 9 — Applying to Your Own Project

The same workflow applies to any Swift project:

1. **Navigate to your project root.**

2. **Run with no config to see the full output:**
   ```bash
   swiftumlbridge classdiagram Sources/ --format svg
   ```

3. **Create `.swiftumlbridge.yml` and iterate:**
   - Start with `havingAccessLevel: [public]` to focus on the public surface.
   - Add `showExtensions: merged` to reduce clutter.
   - Add an `exclude` list under `files` or `elements` to skip generated code.
   - Tune `relationships.inheritance.exclude` to hide standard library conformances.
   - Add `format: mermaid` if you prefer Mermaid output by default.

4. **Commit `.swiftumlbridge.yml` to version control** so every team member gets consistent diagrams.

5. **Add a Makefile or CI step** for automated diagram regeneration:
   ```makefile
   diagram-plantuml:
       swiftumlbridge classdiagram Sources/ --output consoleOnly > docs/architecture.puml

   diagram-mermaid:
       swiftumlbridge classdiagram Sources/ --format mermaid --output consoleOnly > docs/architecture.mmd
   ```

---

## Part 2 — Sequence Diagrams

Sequence diagrams show how a specific method calls other methods — and how those callees call further methods — up to a configurable depth. SwiftSyntax is used to parse function bodies, so you get real call-site information rather than just declarations.

### Step 10 — Your First Sequence Diagram

Trace `ClassDiagramGenerator.generateScript` to see what it calls:

```bash
cd /path/to/SwiftUMLStudio/SwiftUMLBridge

swiftumlbridge sequence Sources/ \
  --entry ClassDiagramGenerator.generateScript \
  --output consoleOnly
```

The output is a PlantUML sequence diagram starting with `@startuml` and a `title ClassDiagramGenerator.generateScript` line. Below the title, `participant` lines list every type that appears in the call chain, followed by the call arrows.

Open it in the browser:

```bash
swiftumlbridge sequence Sources/ --entry ClassDiagramGenerator.generateScript
```

planttext.com opens with the sequence diagram. Each arrow represents a single method call found in a function body. Solid arrows (`->`) are synchronous; open arrows (`->>`) are async calls, with `await` or in an `async let`.

> **Reading the diagram:** Each row shows one call. `A -> B : method()` means the method `method` on type `B` was called from type `A`. Note lines beginning with `note right of` are calls that could not be resolved statically (e.g., variable-receiver calls), each beside the type that made the call.

---

### Step 11 — Adjust Depth and Format

The default depth of `3` follows call chains up to three levels deep. Try a shallower trace to see only direct callers:

```bash
swiftumlbridge sequence Sources/ \
  --entry ClassDiagramGenerator.generateScript \
  --depth 1 --output consoleOnly
```

Now try Mermaid format for the same entry point:

```bash
swiftumlbridge sequence Sources/ \
  --entry ClassDiagramGenerator.generateScript \
  --format mermaid --output consoleOnly
```

The Mermaid sequence diagram starts with `sequenceDiagram` and `%% title:`. Arrows use Mermaid sequence syntax: `->>` for synchronous calls, `-->>` for async calls. Open it in Mermaid Live:

```bash
swiftumlbridge sequence Sources/ \
  --entry ClassDiagramGenerator.generateScript \
  --format mermaid
```

> **Embedding in GitHub:** Save the Mermaid markup and wrap it in a ` ```mermaid ` fence — GitHub renders sequence diagrams inline, just like class diagrams.

---

### Step 12 — Understanding Resolution and Notes

Not every call in a function body can be statically resolved. Try tracing a method that has variable-receiver calls:

```bash
swiftumlbridge sequence Sources/ \
  --entry FileCollector.getFiles \
  --output consoleOnly
```

Look for lines beginning with `note right of` that say `Unresolved:`. These represent calls where the receiver is a local variable or parameter (e.g., `enumerator.nextObject()`) — the tool cannot determine the callee's type statically. Unresolved calls appear as diagram notes and are not expanded further.

**What gets resolved:**
- `self.doWork()` → same type
- `FileCollector().getFiles(...)` → `FileCollector`
- `FileCollector()` → `FileCollector`, as `init()`
- `FileManager.default.enumerator(...)` → `FileManager`
- `bareHelperCall()` → same type

**What is not resolved:**
- `completion()` and `print()` — a closure and a function outside any type
- `url.resourceValues(forKeys:)` — `url` is a parameter; type is unknown
- `fileAttributes.isRegularFile` — property access on a resolved optional chain

This is expected behavior. The diagram shows what can be statically known without full type inference.

**Saving the sequence diagram:**

```bash
# PlantUML sequence to file
swiftumlbridge sequence Sources/ \
  --entry ClassDiagramGenerator.generateScript \
  --output consoleOnly > docs/sequence-classdiagram.puml

# Mermaid sequence to file
swiftumlbridge sequence Sources/ \
  --entry ClassDiagramGenerator.generateScript \
  --format mermaid --output consoleOnly > docs/sequence-classdiagram.mmd
```

---

## Part 3 — Dependency Graphs

Dependency graphs show directed edges between types (based on inheritance and conformance) or between modules (based on `import` statements). Unlike class diagrams — which show the full structural detail of each type — dependency graphs answer a simpler question: **what depends on what?**

### Step 13 — Your First Type Dependency Graph

Start with the default types mode to see how the framework's public types depend on each other.

```bash
cd /path/to/SwiftUMLStudio/SwiftUMLBridge

swiftumlbridge deps Sources/SwiftUMLBridgeFramework/ --output consoleOnly
```

The output is a PlantUML diagram listing one edge per line:

```
@startuml
BrowserPresenter --> DiagramPresenting : conforms
ClassDiagramGenerator --> ...
Configuration --> ...
...
@enduml
```

Each line has the form `From --> To : kind` where `kind` is one of:

| Kind | Meaning |
|---|---|
| `inherits` | Class inheritance (`class Dog: Animal`) |
| `conforms` | Protocol conformance or protocol refinement |
| `imports` | Module import (modules mode only) |

Classes produce `inherits` edges. Structs, enums, actors, and protocols produce `conforms` edges. Open it in the browser to see the full graph:

```bash
swiftumlbridge deps Sources/SwiftUMLBridgeFramework/
```

> **Comparison with class diagrams:** A class diagram shows every member inside each type node. A dependency graph strips the internals away and shows only the relationships — useful for understanding the overall architecture at a glance.

---

### Step 14 — Focus on Public Types

The framework contains internal types used only for parsing. Restrict the graph to the public API surface with `--public-only`:

```bash
swiftumlbridge deps Sources/SwiftUMLBridgeFramework/ \
  --public-only --output consoleOnly
```

The output is noticeably shorter. Only `public` and `open` types appear as source nodes. You can combine `--public-only` with `--exclude` to further suppress well-known protocol conformances that add noise:

```bash
swiftumlbridge deps Sources/SwiftUMLBridgeFramework/ \
  --public-only \
  --exclude Codable \
  --exclude Sendable \
  --exclude Hashable \
  --output consoleOnly
```

This leaves only the domain-level relationships — the same conformances you suppressed in the class diagram tutorial (Step 4), but applied to the simpler dependency graph representation.

---

### Step 15 — Switch to Mermaid and Spot Cycles

Generate the same graph in Mermaid format. Mermaid dependency graphs use `graph TD` (top-down) layout instead of the PlantUML sequence:

```bash
swiftumlbridge deps Sources/SwiftUMLBridgeFramework/ \
  --public-only \
  --exclude Codable --exclude Sendable --exclude Hashable \
  --format mermaid --output consoleOnly
```

The output starts with `graph TD`, followed by node declarations and edge lines:

```
graph TD
    BrowserPresenter["BrowserPresenter"]
    ClassDiagramGenerator["ClassDiagramGenerator"]
    ...

    BrowserPresenter --> DiagramPresenting
    ClassDiagramGenerator --> ...
```

Open it in Mermaid Live:

```bash
swiftumlbridge deps Sources/SwiftUMLBridgeFramework/ \
  --public-only \
  --exclude Codable --exclude Sendable --exclude Hashable \
  --format mermaid
```

**Cycle detection:** If any nodes form a dependency cycle, they are automatically highlighted in both formats:

- **PlantUML:** A `note as CyclicDependencies` block lists the cycle node names at the bottom of the diagram.
- **Mermaid:** Each cyclic node gets a `style` directive: `fill:#ffcccc,stroke:#cc0000` (red fill).

The SwiftUMLBridgeFramework itself has no type-level cycles — well-structured Swift tends not to — so you won't see the highlight here. To trigger it artificially with the modules mode, see Step 16.

---

### Step 16 — Module-Level Graph with `--modules`

Modules mode reads `import` statements from each source file and builds a graph where **nodes are directory names** (used as a proxy for module names) and **edges represent imports**. This reveals which parts of your codebase depend on which external frameworks.

```bash
swiftumlbridge deps Sources/SwiftUMLBridgeFramework/ \
  --modules --output consoleOnly
```

You will see lines like:

```
@startuml
Emitters --> Foundation : imports
Model --> Foundation : imports
Parsing --> Foundation : imports
Parsing --> SwiftParser : imports
Parsing --> SwiftSyntax : imports
...
@enduml
```

Each node is the name of the directory that contains the source file. Because the framework is organized into `Parsing/`, `Model/`, and `Emitters/` subdirectories, those become the three source nodes.

Open the Mermaid version to see the graph visually:

```bash
swiftumlbridge deps Sources/SwiftUMLBridgeFramework/ \
  --modules --format mermaid
```

You can filter out standard library imports you are not interested in:

```bash
swiftumlbridge deps Sources/SwiftUMLBridgeFramework/ \
  --modules \
  --exclude Foundation \
  --exclude Swift \
  --format mermaid --output consoleOnly
```

This leaves only the third-party and local dependencies — `SwiftSyntax`, `SwiftParser`, `SourceKittenFramework`, `Yams` — making it easy to see which layers of the framework pull in which external packages.

**Save the module graph:**

```bash
swiftumlbridge deps Sources/SwiftUMLBridgeFramework/ \
  --modules --format mermaid --output consoleOnly > docs/module-deps.mmd

swiftumlbridge deps Sources/SwiftUMLBridgeFramework/ \
  --modules --output consoleOnly > docs/module-deps.puml
```

---

### Applying Dependency Graphs to Your Own Project

A common workflow when joining a new codebase:

1. **Run types mode first** to see the high-level type hierarchy without reading any code:
   ```bash
   swiftumlbridge deps Sources/ --public-only --output consoleOnly
   ```

2. **Run modules mode** to understand external dependencies:
   ```bash
   swiftumlbridge deps Sources/ --modules --format mermaid
   ```

3. **Watch for cycles.** If the cycle annotation appears, those types or modules have circular dependencies — a common signal of an architectural problem worth investigating.

4. **Add `deps` to your Makefile** alongside `classdiagram` and `sequence` for automated diagram regeneration:
   ```makefile
   deps-types:
       swiftumlbridge deps Sources/ --public-only \
         --exclude Codable --exclude Sendable \
         --output consoleOnly > docs/type-deps.puml

   deps-modules:
       swiftumlbridge deps Sources/ --modules \
         --format mermaid --output consoleOnly > docs/module-deps.mmd
   ```

---

## Part 4 — Activity Diagrams

Activity diagrams visualize the control flow *inside* a single method — the branches, loops, error paths, and concurrency points that a class diagram or sequence diagram doesn't show. The extractor reads the named method's body and renders `if`/`else`, `switch`, `for`/`while`/`repeat`, `do`/`try`/`catch`, `async`/`await`, and task-group fork/join as dedicated shapes.

### Step 17 — Your First Activity Diagram

Pick a method that has at least one branch. `ClassDiagramGenerator.generateScript` is a good example — it loops over files, applies filters, and folds extensions.

```bash
cd /path/to/SwiftUMLStudio/SwiftUMLBridge

swiftumlbridge activity Sources/ \
  --entry ClassDiagramGenerator.generateScript \
  --output consoleOnly
```

Open it in the browser:

```bash
swiftumlbridge activity Sources/ --entry ClassDiagramGenerator.generateScript
```

planttext.com opens with the activity diagram. Decision diamonds mark the branches, loop shapes mark iteration, and the flow proceeds from start to stop through the method body.

### Step 18 — Switch Formats

As with the other subcommands, `--format mermaid` emits Mermaid syntax:

```bash
swiftumlbridge activity Sources/ \
  --entry ClassDiagramGenerator.generateScript \
  --format mermaid --output consoleOnly
```

Save to a file for embedding in documentation:

```bash
swiftumlbridge activity Sources/ \
  --entry ClassDiagramGenerator.generateScript \
  --output consoleOnly > docs/activity-generateScript.puml

swiftumlbridge activity Sources/ \
  --entry ClassDiagramGenerator.generateScript \
  --format mermaid --output consoleOnly > docs/activity-generateScript.mmd
```

The entry-point syntax (`TypeName.methodName`, case-sensitive) and the `--config` / `--output` flags behave exactly as they do in `sequence` and `deps`.

---

## Part 5 — State Machine Diagrams

State machine diagrams are auto-detected. The tool looks for the canonical Swift pattern — an enum with no associated values, another type that holds a property of that enum, and `switch self.prop { case .x: self.prop = .y }` mutations — and renders the resulting transitions.

### Step 19 — List Candidate State Machines

Start by asking the tool what it finds:

```bash
cd /path/to/SwiftUMLStudio/SwiftUMLBridge

swiftumlbridge state Sources/ --list
```

Each candidate prints as `HostType.EnumType` along with a confidence level; the name is longer when two machines would share it. High-confidence candidates have all three ingredients (enum, property, switch mutations); medium and low confidence indicate partial evidence.

### Step 20 — Render a Specific State Machine

Pick a candidate from the list and pass it with `--state`:

```bash
swiftumlbridge state Sources/ --state TrafficLight.Color
```

planttext.com opens with the state machine diagram — edges are the transitions found and nodes are the enum cases they go between, plus the one the start marker points at: the case the property is declared with, or else the enum's first. `--list` prints a note that names any case left out, and any transition left out because the state it starts from is unknown.

Mermaid output works the same way:

```bash
swiftumlbridge state Sources/ --state TrafficLight.Color \
  --format mermaid --output consoleOnly
```

Omit both `--list` and `--state` to make the command list candidates by default.

---

## Part 6 — Entity-Relationship Diagrams

ER diagrams are auto-extracted from any combination of four persistence stacks: SwiftData (`@Model`), Core Data (`.xcdatamodeld`), GRDB (`FetchableRecord` / `PersistableRecord`), and SQLite.swift (`Table` + `Expression`). A single run can mix all four — the entities and relationships are merged into one diagram.

### Step 21 — Generate an ER Diagram from SwiftData Models

Point `er` at a directory of SwiftData `@Model` classes:

```bash
swiftumlbridge er Sources/MyApp/Models/ --output consoleOnly
```

The output is a PlantUML `@startuml` block with one `entity` per `@Model` class, plus crow's-foot connectors between entities that have a `@Relationship`-annotated property:

```
entity "Author" {
  * identifier : UUID
  --
  name : String
}

entity "Book" {
  * identifier : UUID
  --
  title : String
}

Author ||--o{ Book : books
```

Open the same diagram in the browser (Mermaid Live for `--format mermaid`, planttext.com for the default):

```bash
swiftumlbridge er Sources/MyApp/Models/ --format mermaid
```

### Step 22 — Add a Core Data Bundle to the Same Run

If your project also has a Core Data `.xcdatamodeld` bundle, just add it to the path list. Paths ending in `.xcdatamodeld` are routed to the Core Data extractor; everything else parses as Swift:

```bash
swiftumlbridge er \
  Sources/MyApp/Models/ \
  Resources/MyApp.xcdatamodeld \
  --output consoleOnly
```

The ER model is merged across the two stacks: SwiftData entities, Core Data entities, GRDB record types, and SQLite.swift tables all appear as boxes in the same diagram, with order-independent deduplication so a relationship rediscovered from a follow-up extractor doesn't render twice.

For Core Data bundles, the `.xccurrentversion` plist selects the active version, and each entity's `parentEntity` becomes an explicit "is a" edge rather than being silently flattened.

> **Studio integration:** Studio's **Open…** dialog accepts `.xcdatamodeld` bundles in addition to Swift sources. See Part 8 for the GUI flow.

---

## Part 7 — Component Diagrams

Component diagrams are extracted from a Swift Package's structure. Each non-test target becomes one component; `target_dependencies` becomes the directed wiring; the public Swift types declared inside each target are listed as provided interfaces.

### Step 23 — Your First Component Diagram

Point `component` at the SwiftUMLBridge package itself:

```bash
swiftumlbridge component --package SwiftUMLBridge --output consoleOnly
```

The output is a PlantUML diagram with one `component` block per target — `<<library>>` for the framework, `<<executable>>` for the CLI:

```
@startuml
component "SwiftUMLBridgeFramework" as SwiftUMLBridgeFramework <<library>> {
  [ClassDiagramGenerator]
  [Configuration]
  [DependencyGraphGenerator]
  ...
}
component "swiftumlbridge" as swiftumlbridge <<executable>> {
}
swiftumlbridge ..> SwiftUMLBridgeFramework
@enduml
```

Open it in the browser:

```bash
swiftumlbridge component --package SwiftUMLBridge
```

### Step 24 — Mermaid Fallback and Test Targets

Mermaid has no dedicated component-diagram dialect, so `--format mermaid` falls back to a `flowchart TD` with one `subgraph` per component:

```bash
swiftumlbridge component --package SwiftUMLBridge \
  --format mermaid --output consoleOnly
```

Test targets are excluded by default. To include them — useful for documenting how the test layer wires up — pass `--include-test-targets`:

```bash
swiftumlbridge component --package SwiftUMLBridge \
  --include-test-targets --output consoleOnly
```

Test targets render with a `<<test>>` stereotype.

> **What's next:** When you point `classdiagram` at the same package via `--package`, every type in the resulting class diagram is tagged with its owning module. The two views are complementary — `component` shows targets and their dependencies; `classdiagram --package` shows the types inside, color-coded by target.

---

## Part 8 — SwiftUML Studio (GUI)

The Studio app provides the same diagram generation capabilities as the CLI, wrapped in a macOS GUI with two modes: **Explorer** (simplified, insight-driven) and **Developer** (full-featured with markup editing).

### Step 25 — Open the Studio App

Build and run SwiftUML Studio from Xcode. The app opens in **Explorer Mode** by default — a simplified interface designed for understanding your codebase visually.

### Step 26 — Load a Project and See the Dashboard

1. Click **Open...** in the toolbar.
2. Select the `SwiftUMLBridge/Sources/SwiftUMLBridgeFramework/` folder.
3. Click **Open**.

The **Project Dashboard** appears immediately in the detail pane, showing:

- **Stats cards** — total files, types, relationships, and methods at a glance.
- **Type breakdown** — how many structs, classes, enums, protocols, and actors are in the project.
- **Insights** — plain-language observations like "PaymentProcessor is used by 12 other types" or "Found a dependency cycle between ModuleA and ModuleB."
- **Suggested diagrams** — one-click actions tailored to your project's structure.

No diagram has been generated yet — the dashboard is a fast analysis pass that runs before any rendering.

### Step 27 — Generate a Diagram from a Suggestion

In the left sidebar, find the **Suggested Diagrams** section. You should see suggestions like:

- "See how your types are connected" — generates a class diagram of all types.
- "Deep dive into ClassDiagramGenerator" — generates a focused diagram centered on the most-connected type.

Click **"See how your types are connected."** The detail pane switches from the dashboard to the preview. This build draws class diagrams as PlantUML, and this one is too big for planttext.com, so the preview says **Too Big for planttext.com**. Click **Use SVG Instead** to see the class diagram, drawn on your Mac without typing any commands.

### Step 28 — Switch to Developer Mode

Click the **Explorer / Developer** toggle in the toolbar and select **Developer**.

The layout changes to a three-pane view:

- **Workspace sidebar (left)** — three stacked regions: a **Diagrams** source list grouped into **Structural** (Class Diagram, Dependency Graph, ER Diagram) and **Behavioral** (Sequence Diagram, Activity Diagram, State Machine), a draggable divider, and a segmented **Files / History** tab below.
- **Middle pane** — read-only source code of the currently selected file. Click a `.swift` file under the **Files** tab to load it.
- **Right pane** — a thin **inspector strip** at the top holding the Format picker and the active mode's controls, with tabbed **Dashboard**, **Preview**, and **Markup** tabs below.

Pick **PlantUML** or **Mermaid** in the Format picker, and switch to the **Markup** tab to see the diagram's raw text — useful for copying into version control or another tool.

In Developer Mode you have full control:

- **Diagram mode** — click a row in the sidebar's Diagrams list to switch between Class Diagram, Dependency Graph, ER Diagram, Sequence Diagram, Activity Diagram, and State Machine.
- **Format picker** — in the inspector strip; switch between PlantUML, Mermaid, Nomnoml, and SVG.
- **Sequence controls** — entry-point field and depth stepper in the inspector strip (visible in Sequence Diagram mode).
- **Activity controls** — entry-point field in the inspector strip (visible in Activity Diagram mode).
- **Dependency controls** — Types / Modules picker in the inspector strip (visible in Dependency Graph mode).
- **State Machine controls** — candidate picker with confidence indicators in the inspector strip (visible in State Machine mode).

### Step 29 — Save to History

After generating a diagram you want to keep, click the **Save** button in the toolbar. The diagram is saved to history and appears in the sidebar. You can reload it later by clicking the history entry — in either Explorer or Developer mode.

History entries record the diagram name, mode, format, and timestamp, and persist between app launches.

> **Pro features:** Sequence diagrams, dependency graphs, format selection, markup export, and architecture change tracking require a Pro subscription. Free users get the full Explorer Mode experience with class diagram generation.

---

## What's Next

- Read the [Studio User Guide](studio-user-guide.md) for full documentation of the macOS app, including Explorer Mode, Developer Mode, Pro features, and architecture change tracking.
- Read the [User Guide](user-guide.md) for full documentation of every CLI flag and option, including the complete `classdiagram`, `sequence`, `deps`, `activity`, and `state` subcommand references.
- Read the [Reference Guide](reference.md) for the complete YAML schema, all themes, all element kinds, relationship style options, diagram format details, and the full framework API (`DependencyGraphGenerator`, `SequenceDiagramGenerator`, `CallGraph`, `CallEdge`, `DiagramOutputting`).
- Check the [Known Limitations](user-guide.md#known-limitations) section for current constraints (such as sequence diagram variable-receiver resolution).
