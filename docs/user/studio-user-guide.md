# SwiftUML Studio — User Guide

SwiftUML Studio is a macOS GUI for [SwiftUMLBridge](../../SwiftUMLBridge/), the Swift-native diagram generator. It lets you point at Swift source files or folders, explore your codebase visually, generate diagrams, and track how your architecture evolves over time — all without touching the terminal.

For CLI usage, see the [SwiftUMLBridge User Guide](user-guide.md).

---

## Table of Contents

1. [Requirements](#requirements)
   - [App Store and Direct Download Builds](#app-store-and-direct-download-builds)
2. [App Modes](#app-modes)
3. [Explorer Mode](#explorer-mode)
   - [Explorer Window Layout](#explorer-window-layout)
   - [Project Dashboard](#project-dashboard)
   - [Insights](#insights)
   - [Suggested Diagrams](#suggested-diagrams)
   - [Explorer Diagram Preview](#explorer-diagram-preview)
4. [Developer Mode](#developer-mode)
   - [Developer Window Layout](#developer-window-layout)
   - [Workspace Sidebar](#workspace-sidebar)
   - [File Browser](#file-browser)
   - [Source Editor](#source-editor)
   - [Inspector Strip](#inspector-strip)
   - [Detail Pane Tabs](#detail-pane-tabs)
5. [Opening Swift Source Files](#opening-swift-source-files)
6. [Choosing a Diagram Mode](#choosing-a-diagram-mode)
7. [Choosing a Diagram Format](#choosing-a-diagram-format)
   - [PlantUML Sends Your Diagram Source to a Third Party](#plantuml-sends-your-diagram-source-to-a-third-party)
8. [Generating a Class Diagram](#generating-a-class-diagram)
9. [Generating a Sequence Diagram](#generating-a-sequence-diagram)
   - [Entry Point Syntax](#entry-point-syntax)
   - [Traversal Depth](#traversal-depth)
10. [Generating a Dependency Graph](#generating-a-dependency-graph)
    - [Types Mode](#types-mode)
    - [Modules Mode](#modules-mode)
    - [Cycle Annotation](#cycle-annotation)
11. [Generating an Activity Diagram](#generating-an-activity-diagram)
12. [Generating a State Machine Diagram](#generating-a-state-machine-diagram)
13. [Generating an ER Diagram](#generating-an-er-diagram)
14. [Opening an SPM Package](#opening-an-spm-package)
15. [Generating a Component Diagram](#generating-a-component-diagram)
16. [Reading the Results](#reading-the-results)
17. [Working With the Diagram](#working-with-the-diagram)
    - [Zoom and Pan](#zoom-and-pan)
    - [Selecting Nodes](#selecting-nodes)
    - [Hover Tooltips](#hover-tooltips)
    - [Reveal in Source](#reveal-in-source)
    - [Exporting](#exporting)
18. [Copying the Diagram Markup](#copying-the-diagram-markup)
19. [Diagram History](#diagram-history)
20. [Pro Features](#pro-features)
    - [What Pro Unlocks](#what-pro-unlocks)
    - [Paywall](#paywall)
    - [Architecture Change Tracking](#architecture-change-tracking)
    - [Review Reminders](#review-reminders)
21. [Known Limitations](#known-limitations)

---

## Requirements

| Requirement | Minimum |
|---|---|
| macOS | 26.2 |
| Xcode (to build the app) | 26.0 |

Xcode 26 is the floor because the embedded SwiftUMLBridge package declares
`swift-tools-version: 6.2`, which first ships with that release. Older
toolchains — including Xcode 16's Swift 6.0 / 6.1 — refuse to parse the manifest.

---

## App Store and Direct Download Builds

SwiftUML Studio ships in two forms, and a few behaviors differ between them.
The **direct download** build runs unsandboxed. The **App Store** build runs
under the macOS App Sandbox, which forbids the subprocess and dynamic-loading
calls some features rely on.

| Behavior | Direct download | App Store |
|---|---|---|
| Default diagram format | PlantUML — its preview still asks before anything is sent | **Mermaid** — so no diagram leaves your machine unless you opt in |
| **Open Package…** (SPM package loading) | Available | **Unavailable** — it shells out to `swift package describe`, which the sandbox forbids |
| Component diagrams, per-module dashboard, module-grouped layout | Available | Unavailable, since all three require a loaded package |
| Inferred property types | Declared types only — see below | Declared types only — see below |
| PlantUML rendering | Available, after one-time consent | Available, after one-time consent |

**On inferred types.** Neither build resolves a type Swift infers: a property
written `let items = [Item]()` shows with no type. Resolving it means
typechecking each file against the macOS SDK, which Studio does not do. (The
App Store build also cannot load SourceKit from the system toolchain, so it
parses with SwiftSyntax alone.) Every diagram type is still produced in full.
Anything with an explicit type annotation is unaffected, including a name that
shares one, like `a` in `var a, b: Int`, so annotating the declaration is the
in-app fix.

For inferred types, use the [`swiftumlbridge` CLI](user-guide.md#using-an-sdk-path)
with `--sdk`. For package-scoped diagrams, use the direct download build or the
CLI.

---

## App Modes

The app has two modes, toggled via a picker in the toolbar:

| Mode | Audience | Description |
|---|---|---|
| **Explorer** | Everyone (default) | Simplified, insight-driven interface. Focus on understanding your codebase visually without needing to know UML terminology. |
| **Developer** | Power users | Full-featured interface with file browsing, diagram markup editing, and fine-grained control over diagram type, format, and options. |

The mode selection is persisted between launches. Explorer is the default for new users.

---

## Explorer Mode

Explorer Mode presents your codebase through plain-language insights and one-click suggested diagrams. It is designed for users who want to understand their code structure without configuring diagram options manually.

### Explorer Window Layout

```
┌──────────────────────────────────────────────────────────────────────┐
│  Toolbar                                                             │
│  [Open…] [path label]                    [Explorer | Developer] [Save]│
├─────────────────────┬────────────────────────────────────────────────┤
│                     │                                                │
│  Left sidebar       │  Detail pane                                   │
│  ┌───────────────┐  │  ┌──────────────────────────────────────────┐  │
│  │ Insights      │  │  │  Project Dashboard (when no diagram)    │  │
│  │ ─────────     │  │  │  — or —                                 │  │
│  │ Suggestions   │  │  │  Rendered diagram preview                │  │
│  │ ─────────     │  │  └──────────────────────────────────────────┘  │
│  │ Snapshots     │  │                                                │
│  │ ─────────     │  │                                                │
│  │ History       │  │                                                │
│  └───────────────┘  │                                                │
│                     │                                                │
└─────────────────────┴────────────────────────────────────────────────┘
```

**Left sidebar** — Displays insights, suggested diagrams, architecture snapshots (Pro), and saved diagram history.

**Detail pane** — Shows the Project Dashboard when no diagram is loaded, or the rendered diagram preview when a suggestion or history item is selected.

### Project Dashboard

When you open a folder in Explorer Mode, the dashboard appears immediately — before any diagram is generated. It provides an at-a-glance summary of your project:

- **Stats cards** — Total files, types, relationships, and methods.
- **Type breakdown** — Visual grid showing how many structs, classes, enums, protocols, and actors your project contains.
- **Modules** — When the project was opened via **Open Package…**, a section of cards appears above Insights — one per non-test SPM target. Each card shows the module's name (in its deterministic per-module color), a target-kind chip (`library` or `executable`), and three counts: source files, types, and outgoing `target_dependencies`. The section is absent for folder-based projects.
- **Insights** — Plain-language observations about your codebase (see [Insights](#insights)).
- **Suggested diagrams** — One-click actions to generate specific diagrams (see [Suggested Diagrams](#suggested-diagrams)).

### Insights

The Insight Engine analyzes your project and generates plain-language observations. Each insight has a severity level:

| Severity | Icon | Example |
|---|---|---|
| **Info** | Blue circle | "Your project uses 15 protocols — see how types conform to them" |
| **Noteworthy** | Yellow triangle | "PaymentProcessor is used by 12 other types — it's a critical dependency" |
| **Warning** | Red exclamation | "Found a dependency cycle between ModuleA and ModuleB" |

Insights are generated from the project analysis and update whenever you open a new folder.

### Suggested Diagrams

The Suggestion Engine generates actionable one-click diagram options based on your project's structure:

| Suggestion | Description | Pro Required? |
|---|---|---|
| See how your types are connected | Class diagram of all types | No |
| Explore this file's structure | Class diagram of a single file | No |
| Trace what happens when X runs | Sequence diagram from a detected entry point | Yes |
| See which parts depend on each other | Dependency graph | Yes |
| Deep dive into [type name] | Focused class diagram centered on a high-connectivity type | No |

Pro-only suggestions display a lock icon. Tapping them opens the paywall.

### Explorer Diagram Preview

When you select a suggestion or history item, the detail pane switches from the dashboard to a rendered diagram preview. The preview uses the same web view as Developer Mode — PlantUML diagrams are fetched as SVG from planttext.com once you allow it (until then the preview asks; see [below](#plantuml-sends-your-diagram-source-to-a-third-party)); Mermaid diagrams are rendered locally via Mermaid.js.

---

## Developer Mode

Developer Mode exposes the full power of the diagram generator with a three-pane layout, file browsing, diagram markup editing, and manual control over all diagram options.

### Developer Window Layout

```
┌──────────────────────────────────────────────────────────────────────┐
│  Toolbar                                                             │
│  [Open…] [path label]                [Explorer | Developer] [Save]   │
├──────────────┬───────────────┬───────────────────────────────────────┤
│              │               │  [Format] [mode-specific controls]    │ ← inspector strip
│  Workspace   │  Middle pane  ├───────────────────────────────────────┤
│  sidebar     │  Source code  │                                       │
│  ┌────────┐  │  (read-only)  │  [Dashboard | Preview | Markup]       │
│  │Diagrams│  │               │                                       │
│  │────────│  │               │  Dashboard: project stats             │
│  │ ░ drag │  │               │  Preview: rendered diagram            │
│  │────────│  │               │  Markup: raw PlantUML/Mermaid text    │
│  │Files │H│  │               │                                       │
│  │ tree │i│  │               │                                       │
│  └────────┘  │               │                                       │
│              │               │                                       │
└──────────────┴───────────────┴───────────────────────────────────────┘
```

**Workspace sidebar** — Three stacked regions: the Diagrams source list on top, a draggable `VSplitView` divider, and a segmented Files/History tab at the bottom.

**Middle pane** — Read-only source code view for the currently selected file.

**Right pane** — A thin inspector strip at the top holding the format picker and the active mode's controls, with a tabbed detail pane (Dashboard, Preview, Markup) below it. Defaults to the Preview tab.

### Workspace Sidebar

The Developer-mode sidebar has three regions, top to bottom:

1. **Diagrams source list** — groups every diagram mode under two section headings:
   - **Structural** — Class Diagram, Dependency Graph, ER Diagram, Component Diagram
   - **Behavioral** — Sequence Diagram, Activity Diagram, State Machine
   Click a row to switch the active diagram mode.
2. **Draggable divider** — a `VSplitView` handle between the Diagrams list and the region below. Drag it to resize how much room each gets.
3. **Files / History segmented tab** — a two-option segmented control that swaps the area below between the file browser and the saved diagram history.

### File Browser

Under the **Files** tab of the sidebar's segmented control, the selected paths are shown as a hierarchical file tree. Directories expand to show their contents. Clicking a `.swift` file loads its source code in the middle pane.

### Source Editor

The middle pane displays the Swift source code of the file selected in the file browser. It is read-only — you cannot edit source code in the app. This pane is useful for reviewing the code alongside its generated diagram.

### Inspector Strip

A thin horizontal bar sits at the top of the detail pane, above the tabs. It contains:

- The **Format picker** (PlantUML / Mermaid / Nomnoml / SVG).
- The active mode's specific controls — entry-point field and depth stepper for Sequence Diagram; entry-point field for Activity Diagram; a segmented **Deps Mode** picker for Dependency Graph; a state-machine candidate picker for State Machine.

The inspector strip replaces the per-mode controls that used to live in the toolbar.

### Detail Pane Tabs

Below the inspector strip, the right pane has three tabs:

| Tab | Contents |
|---|---|
| **Dashboard** | Same project dashboard as Explorer Mode — stats, type breakdown, insights, suggestions. |
| **Preview** | Rendered diagram (web view). Shows a progress spinner during generation and an empty-state message when no diagram has been generated. |
| **Markup** | Raw PlantUML or Mermaid markup text (read-only). Useful for copying into other tools or version control. |

---

## Opening Swift Source Files

Click **Open...** in the toolbar. A standard Open panel appears with these options:

- **Individual `.swift` files** — select one or more files directly.
- **Folders** — select a directory; the generator searches it recursively for `.swift` files.
- **Mixed selection** — select a combination of files and folders.

After you confirm, the toolbar path label updates to show the selection. If you selected a single item, its filename is shown. If you selected multiple items, the first filename is shown followed by `+ N more`.

To switch to a different set of files, click **Open...** again. The previous selection is replaced.

When you open files, the app automatically runs a project analysis to populate the dashboard, insights, and suggestions.

---

## Choosing a Diagram Mode

In Developer Mode, you pick a diagram type by clicking a row in the **Diagrams** list at the top of the workspace sidebar. Rows are grouped into two sections:

| Group | Mode | What it generates | Pro Required? |
|---|---|---|---|
| Structural | **Class Diagram** | Structural overview of types, properties, methods, and relationships | No |
| Structural | **Dependency Graph** | Type-to-type or module-to-module dependency graph across the selected source | Yes |
| Structural | **ER Diagram** | Entities and relationships from SwiftData `@Model`, Core Data `.xcdatamodeld`, GRDB record types, and SQLite.swift `Table` declarations | Yes |
| Structural | **Component Diagram** | SPM targets as UML components with public types as provided interfaces and `target_dependencies` as dotted edges | Yes |
| Behavioral | **Sequence Diagram** | Static call-graph trace from a named entry-point method | Yes |
| Behavioral | **Activity Diagram** | Control-flow diagram for a single method's body | Yes |
| Behavioral | **State Machine** | State transitions derived from an enum-typed property | Yes |

Switching modes clears the current diagram and resets the preview pane. The inspector strip above the detail pane updates to show that mode's controls — an entry-point field + depth stepper for Sequence Diagram, an entry-point field for Activity Diagram, a **Types / Modules** picker for Dependency Graph, a candidate picker for State Machine. Class Diagram and ER Diagram have no extra controls. Component Diagram has no inspector-strip controls either but requires a Swift Package loaded via **Open Package…** — see [Generating a Component Diagram](#generating-a-component-diagram).

In Explorer Mode, the diagram mode is determined by which suggestion you tap — you do not choose it manually.

---

## Choosing a Diagram Format

In Developer Mode, the **Format** picker in the inspector strip (above the detail pane) selects the output language. The available options are **PlantUML**, **Mermaid**, **Nomnoml**, and **SVG**:

| Format | Preview rendering | Markup extension | Notes |
|---|---|---|---|
| **PlantUML** | SVG fetched from planttext.com (requires internet) | `.puml` | Light-mode rendering only — planttext.com is outside our control. Uploads your diagram source to a third party; the preview asks before anything is sent. See [below](#plantuml-sends-your-diagram-source-to-a-third-party) |
| **Mermaid** | Rendered locally via the bundled `MermaidHTMLBuilder` WebView | `.mmd` | Adapts to dark mode via `colorScheme` |
| **Nomnoml** | Rendered locally via the bundled `NomnomlHTMLBuilder` WebView | `.nomnoml` | Native for class and dependency diagrams. Sequence, activity, state, ER and component diagrams fall back to Mermaid, which previews and exports (`.mmd`) as Mermaid. Canvas content stays light because `nomnoml.js` uses hardcoded colors |
| **SVG** | Native SwiftUI `Canvas` renderer using a Dagre layout produced by JavaScriptCore | n/a (rendered in-app) | The fastest, most interactive option; supports node selection, reveal-in-source, and PDF/PNG export |

If the SVG layout fails for a class diagram or dependency graph, the canvas places the boxes on a plain grid and shows a **Boxes placed on a grid** banner above it, naming the error. Every type and relationship is still drawn, and PDF and PNG export the same grid. A layout fails only on an extreme graph, such as an inheritance chain thousands of classes deep.

You can switch formats after generation — click **Generate** again to re-render in the new format. The format picker exposes all four cases, and the active script's `format` field controls which renderer is used in the preview pane.

In Explorer Mode, the format is not exposed — the app uses the build's default for the visual preview (PlantUML in the direct download build, Mermaid in the App Store build). A PlantUML preview asks before anything is sent, exactly as in Developer Mode, and **Use Mermaid Instead** is how Explorer switches to a local format. A diagram too big for planttext.com isn't asked about: the preview says so and offers **Use SVG Instead**.

### PlantUML Sends Your Diagram Source to a Third Party

This is the one format that leaves your machine, so it is worth stating plainly.
PlantUML has no local renderer in Studio: previewing a PlantUML diagram encodes
the generated markup and requests an SVG from **planttext.com**, a third-party
service not operated by us. For most diagram types that markup describes your
code's structure — type names, member names and signatures, and the
relationships between them — and not function bodies or literal values. An
activity diagram is the exception: it is drawn from a method's body, so its
markup carries that method's statements and conditions, each shortened to 80
characters.

Because of this, the picker labels the option **"PlantUML (planttext.com)"**,
and nothing is sent until you agree. The first time a PlantUML diagram would be
previewed — whether you picked PlantUML, it is the direct build's default, a
history item you reopened is PlantUML, or the format you picked can't draw that
diagram type — the preview shows a card describing the upload instead:

- **Preview with planttext.com** sends it and remembers the choice; later
  PlantUML previews load straight away.
- **Use Mermaid Instead** switches the diagram to Mermaid, which renders
  locally, and remembers that too: a build that defaults to PlantUML starts in
  Mermaid on the next launch. Picking PlantUML again later shows the card again.

A diagram too big for a web address, longer than 8,000 characters once
encoded, is never sent, whatever you answered. The preview says **Too Big for
planttext.com** and offers **Use SVG Instead**, which is drawn on your Mac at
any size. State and ER diagrams have no SVG, so there it offers **Use Mermaid
Instead**.

Generating PlantUML is local, so **Export** (in either mode) and Developer
Mode's **Markup** tab work without agreeing to anything. The card appears in
both builds and both modes, and your answer covers both modes.

To change your answer later, open **Settings…** from the app menu (⌘,) and use
**Render PlantUML previews with planttext.com**. Turning it on allows the
upload; turning it off withdraws your consent straight away — a PlantUML
preview on screen goes back to the card, and the next one asks again.

Mermaid, Nomnoml, and SVG all render locally from bundled resources and make no
network requests at all — no CDN fallback, no telemetry. If your source is
confidential, use one of those three, and note that the **Markup** tab always
gives you the raw PlantUML text to paste into a renderer you control.

---

## Generating a Class Diagram

1. Click **Open...** and select Swift files or a folder.
2. In Developer Mode, make sure **Class Diagram** is selected in the mode picker. In Explorer Mode, tap a class diagram suggestion.
3. In Developer Mode, choose **PlantUML** or **Mermaid** in the format picker.
4. In Developer Mode, click **Generate**.

The **Generate** button is disabled until at least one source path is selected. While the generator runs, a progress spinner fills the preview pane. Results appear as soon as generation completes.

---

## Generating a Sequence Diagram

Sequence diagrams require a Pro subscription.

1. Click **Open...** and select the Swift files or folder that contain the entry-point type.
2. In Developer Mode, click **Sequence Diagram** under **Behavioral** in the sidebar's Diagrams list. Two additional controls appear in the inspector strip above the detail pane:
   - A **text field** for the entry point.
   - A **depth stepper**.
3. Choose **PlantUML** or **Mermaid** in the inspector strip's format picker.
4. Type the entry point in the text field (see [Entry Point Syntax](#entry-point-syntax) below).
5. Adjust the depth if needed.
6. Click **Generate**.

In Explorer Mode, sequence diagram suggestions are pre-populated with detected entry points from your code — just tap the suggestion.

If the entry-point field is empty when **Sequence Diagram** mode is active, the preview pane shows a reminder: *"Enter an entry point (e.g. MyType.myMethod), then click Generate."*

### Entry Point Syntax

The entry point must be in the form `TypeName.methodName`:

| Example | Meaning |
|---|---|
| `MyService.run` | Method `run` on `MyService` |
| `ClassDiagramGenerator.generateScript` | Method `generateScript` on `ClassDiagramGenerator` |
| `AuthService.login` | Method `login` on `AuthService` |
| `Outer.Inner.run` | Method `run` on the nested type `Outer.Inner` |

The names are **case-sensitive** and must exactly match the Swift source code. If no function matches, the diagram will be empty.

The method is what follows the last dot, and the type is everything before it, so a method of a nested type is typed with the type's whole name, as the entry list names it. A bare name with no dot, or one with an empty part (`MyService.`, `My..run`), is not an entry point: the preview pane says so instead of drawing. A module in front (`Module.Type.method`) reads as a type named `Module.Type` and draws an empty diagram. The list offers only methods that can be drawn, so a function local to another function's body, or a protocol requirement with no body, is not listed.

### Traversal Depth

The **Depth stepper** controls how many hops to follow from the entry point. The default is **3**; the range is 1–10.

- **Depth 1** — only the direct calls made by the entry method.
- **Depth 3** — entry method + up to 3 levels of callees.
- **Depth 10** — as deep as the call graph goes (each `Type.method` pair is visited at most once, so cycles are safe).

Increase depth if you want to see deeper call chains; decrease it for a focused, high-level overview.

---

## Generating a Dependency Graph

Dependency graphs require a Pro subscription.

1. Click **Open...** and select the Swift files or folder you want to analyze.
2. In Developer Mode, click **Dependency Graph** under **Structural** in the sidebar's Diagrams list. A **Types / Modules** segmented picker appears in the inspector strip.
3. Choose **Types** or **Modules** (see below).
4. Choose **PlantUML** or **Mermaid** in the inspector strip's format picker.
5. Click **Generate**.

In Explorer Mode, tap a dependency graph suggestion in the sidebar.

No entry point is required. The generator scans all selected source files and builds the full dependency graph in a single pass.

### Types Mode

Types mode builds one directed edge for every inheritance and protocol-conformance relationship found in the selected source. Each node represents a named Swift type (class, struct, enum, protocol, or actor). Edge labels indicate the relationship kind:

| Edge label | Source relationship |
|---|---|
| `inherits` | Class inheritance (`class Dog: Animal`) |
| `conforms` | Protocol conformance (`struct User: Codable`) |

Use Types mode to get a structural overview of how your types depend on one another — equivalent to a flattened class diagram focused on dependencies only, with no member detail.

### Modules Mode

Modules mode builds one directed edge for every `import` statement found in the selected source files. Each node represents a **module**, where the module name is derived from the parent directory of the file containing the import. This gives a directory-level view of inter-module dependencies without requiring a full build.

| Edge label | Source relationship |
|---|---|
| `imports` | `import ModuleName` statement in source |

Use Modules mode to detect unintended cross-module coupling or to understand the layering of your codebase at a high level.

### Cycle Annotation

When the generator detects a dependency cycle, the nodes involved are highlighted:

- **Mermaid format** — cyclic nodes receive a red fill (`fill:#ffcccc, stroke:#cc0000`) applied via a `style` directive.
- **PlantUML format** — a `note as CyclicDependencies` block is appended at the bottom of the diagram listing the names of the cyclic nodes.
- **Nomnoml format** — cyclic nodes are drawn with a red fill and border (`fill=#ffcccc stroke=#cc0000`), through a `warning` node style.

---

## Generating an Activity Diagram

Activity diagrams require a Pro subscription. They visualize the control flow inside a single method — decisions, loops, concurrency, and error handling.

1. Click **Open...** and select the Swift files or folder that contain the entry-point type.
2. In Developer Mode, click **Activity Diagram** under **Behavioral** in the sidebar's Diagrams list. A **text field** for the entry point appears in the inspector strip.
3. Choose **PlantUML** or **Mermaid** in the inspector strip's format picker.
4. Type the entry point in the text field as `TypeName.methodName` (same syntax as Sequence Diagram — see [Entry Point Syntax](#entry-point-syntax)).
5. Click **Generate**.

The generator parses the body of the named method and renders these control-flow constructs:

| Construct | Rendered as |
|---|---|
| `if` / `else if` / `else` | Decision node with true/false branches |
| `switch` | Multi-branch decision node, one branch per case |
| `for`, `while`, `repeat` | Loop |
| `do` / `try` / `catch` | Protected block with error branch |
| `async` / `await` | Async step |
| Task groups | Fork / join |

If the entry-point field is empty when **Activity Diagram** mode is active, the preview shows the same reminder as Sequence Diagram.

---

## Generating a State Machine Diagram

State machine diagrams require a Pro subscription. The app auto-detects candidate state machines from your Swift source — specifically, enums whose values drive state transitions in another type.

1. Click **Open...** and select the Swift files or folder to analyze.
2. In Developer Mode, click **State Machine** under **Behavioral** in the sidebar's Diagrams list. The inspector strip shows a **candidate picker** listing every state machine the app detected in the selected source.
3. Each candidate is annotated with a **confidence indicator**:

   | Indicator | Meaning |
   |---|---|
   | Green dot | High confidence — enum, property, and `switch`-based mutations all found |
   | Orange half | Medium confidence — partial evidence |
   | Red triangle | Low confidence — weak signal; likely not a state machine |

4. Pick a candidate from the inspector-strip picker.
5. Choose **PlantUML** or **Mermaid** in the format picker.
6. Click **Generate**.

When you select a medium- or low-confidence candidate, a banner above the preview says what the detection is missing — treat the output as a starting point, not a finished model. A high-confidence candidate has a banner only if there is something to note, such as transitions the diagram leaves out.

---

## Generating an ER Diagram

ER diagrams require a Pro subscription. Studio detects four persistence stacks:

| Stack | Detected from |
|---|---|
| **SwiftData** | `@Model` class; relationships are properties whose type is one, or with `@Relationship` |
| **Core Data** | `.xcdatamodeld` bundle (the active version is selected via `.xccurrentversion`) |
| **GRDB** | Type conforms to `FetchableRecord` / `PersistableRecord` (or related), with `belongsTo` / `hasOne` / `hasMany` associations |
| **SQLite.swift** | `Table("name")` value with `Expression<T>("col")` columns |

Studio's **Open…** dialog accepts `.xcdatamodeld` bundles in addition to Swift files and folders, so a project that mixes Core Data with SwiftData (or any combination of the four stacks) can produce a single merged ER diagram.

1. Click **Open…** and select Swift sources, a `.xcdatamodeld` bundle, or both.
2. In Developer Mode, click **ER Diagram** under **Structural** in the sidebar's Diagrams list. (In Explorer Mode, tap the ER suggestion if your project is detected as a persistence-heavy codebase.)
3. Choose **PlantUML** or **Mermaid** in the inspector strip's format picker.
4. Click **Generate**.

The diagram shows one entity per `@Model` / Core Data entity / GRDB record / SQLite.swift table, with attributes inside the entity box and crow's-foot connectors between related entities.

---

## Opening an SPM Package

Class diagrams can be driven by a Swift Package directly. Click **Open Package…** in the toolbar (⇧⌘O), pick a directory containing `Package.swift`, and Studio runs `swift package describe` off the main actor to enumerate targets.

In package mode:

- Class-diagram generation switches to the module-aware `ClassDiagramGenerator.generateScript(forPackage:)` entry point — every type is tagged with its owning SPM target.
- **Dependency graphs** use the package too. With the SVG format, a Types graph draws the same grouping box around each target's types, and a Modules graph labels each target «library» or «executable».
- **Module grouping boxes.** The native class-diagram canvas draws each module as a tinted, dashed grouping box behind the types it owns, labelled with the module name. The layout engine clusters the types so a target's types are positioned together. Each module's color is deterministic — derived from its name — so a target keeps the same color across runs.
- **Per-node module stripe (fallback).** When grouping boxes are present, the module is already conveyed by the box. The thin colored stripe along a node's bottom edge is only drawn as a fallback when no grouping boxes are available.
- **Modules dashboard section.** The Explorer-mode dashboard gains a **Modules** section listing one card per non-test SPM target — see [Project Dashboard](#project-dashboard).

To switch back to a path-based selection, use **Open…** instead of **Open Package…**.

> **Not available in the App Store build.** `swift package describe` is a
> subprocess, which the App Sandbox forbids, so the **Open Package…** toolbar
> button is hidden there and everything on this page — module grouping, the
> Modules dashboard section, and Component diagrams — is unreachable. Use the
> direct download build or the CLI's `--package` flag instead. See
> [App Store and Direct Download Builds](#app-store-and-direct-download-builds).

---

## Generating a Component Diagram

Component diagrams require a Pro subscription. They visualize a Swift Package's modular architecture — each SPM target is a component, with public types listed as provided interfaces and `target_dependencies` rendered as dotted edges.

Component diagrams are inherently package-scoped, so the entry point is **Open Package…** (⇧⌘O).

1. Click **Open Package…** in the toolbar and pick a directory containing `Package.swift`. See [Opening an SPM Package](#opening-an-spm-package).
2. In Developer Mode, click **Component Diagram** under **Structural** in the sidebar's Diagrams list (`shippingbox` icon). With no package loaded, the row is still selectable but the preview pane shows a guide pointing to **Open Package…**.
3. Choose **PlantUML**, **Mermaid**, or **SVG** in the inspector strip's format picker. Test targets are excluded by default.
4. Click **Generate**.

The diagram shows:

- One **component box** per SPM target, with a `«component»` header band.
- A list of the target's public types as provided interfaces inside each component.
- **Dotted arrows** from a target to each of its `target_dependencies` entries.

The native SVG renderer arranges components in topological levels — consumer components at the top, leaf dependencies at the bottom — and is cycle-safe. The Mermaid fallback uses a `flowchart TD` with one subgraph per component (Mermaid has no dedicated component-diagram dialect).

In Explorer Mode, Component Diagram is not currently surfaced as a one-click suggestion; switch to Developer Mode to generate one.

---

## Reading the Results

### Class Diagram

Each Swift type appears as a node. Arrows indicate relationships:

| Arrow | Meaning |
|---|---|
| Solid `<\|--` | Inheritance (`class Dog: Animal`) |
| Dashed `<\|..` | Conformance to a protocol the sources declare, drawn or hidden (`protocol Pet {}` and `struct Dog: Pet`) |
| Dotted `<..` | Extension dependency, and each supertype an extension adds (`Codable <.. User0`) |
| `+--` (PlantUML only) | Nested type |

These are the arrows PlantUML and Mermaid write. Nomnoml's are listed under [Relationship Arrows](reference.md#relationship-arrows) in the reference.

A conformance to a protocol the sources do not declare, such as `Codable`, is labelled `inherits` and drawn with the arrow of the declaration that lists it. So `struct User: Codable` gives `Codable <|-- User : inherits`, and `enum Role: Codable` gives `Codable -- Role : inherits`. The [reference](reference.md#relationship-arrows) gives each kind's arrow, and the cases where a conformance to a protocol the sources declare is labelled `inherits` too.

The SVG canvas draws a conformance like inheritance, with a solid line and a hollow triangle. The exception is a supertype that an extension adds, which is dashed with an open arrowhead. An extension's box also has a dashed edge with an open arrowhead to the type it extends, as the `<..` arrow does, so the layout places each extension above its type. The canvas draws no edge to a type the diagram does not declare, so `struct User: Codable` alone is a lone `User` box, and an extension of `String` has no edge.

Stereotypes identify the Swift construct: `<<class>>`, `<<struct>>`, `<<protocol>>`, `<<enum>>`, `<<actor>>`, `<<extension>>`.

### Sequence Diagram

Participants are the types involved in the call chain. Each arrow is a call:

| Arrow | Meaning |
|---|---|
| `->` (PlantUML) / `->>` (Mermaid) | Synchronous call |
| `->>` (PlantUML) / `-->>` (Mermaid) | Async call (`await` or `async let`) |

Calls that cannot be resolved statically (e.g., `dependency.doWork()` where `dependency` is a variable) appear as **notes** in the diagram rather than arrows.

### Dependency Graph

Each node is a type name (Types mode) or a directory/module name (Modules mode). Edges are directed from the dependent toward the dependency.

| Edge label | Meaning |
|---|---|
| `inherits` | Class inherits from another class (Types mode) |
| `conforms` | Type conforms to a protocol (Types mode) |
| `imports` | File in source module imports the target module (Modules mode) |

Cyclic nodes — those involved in a dependency cycle — are annotated automatically:

| Format | Annotation |
|---|---|
| **Mermaid** | Node background filled red (`fill:#ffcccc, stroke:#cc0000`) |
| **PlantUML** | `note as CyclicDependencies` block listing affected node names |
| **Nomnoml** | Node filled red, with a red border (`fill=#ffcccc stroke=#cc0000`) |

### Activity Diagram

The diagram starts at the entry method and flows through its body. Decision nodes branch on `if`/`else` and `switch`. Loops are rendered as looped edges around the loop body. `do`/`try`/`catch` blocks show a protected region with a separate branch for the `catch` path. `async`/`await` steps and task-group fork/join points are called out distinctly so concurrent flow is readable at a glance.

### State Machine Diagram

Edges are the transitions found in the host type's functions, closures and accessors; nodes are the cases of the detected enum that they go between. The start marker points at the case the property is declared with, or at the enum's first case if none can be read there, unless it isn't known which states the transitions start from; they are then drawn from the marker itself. Any other case that no transition uses is left out, and so is the starting one when the marker doesn't point at it. A transition whose starting state is unknown is left out too, if other assignments to the same property have a known one. A banner above the preview names those cases and transitions, and says what the detection is missing if its confidence is medium or low.

### ER Diagram

Each entity appears as a box listing its attributes. Crow's-foot connectors derive from the cardinality at each endpoint (`||--o{` for one-to-many, `||--||` for one-to-one, etc.). Primary-key attributes are marked with a `PK` suffix (Mermaid) or a separator line above the rest (PlantUML). Unique attributes show `<<UK>>` or a `UK` suffix; transient attributes show `<<transient>>` or a `"transient"` annotation.

Core Data parent/child relationships render as a separate "is a" edge between the child and its `parentEntity`.

### Component Diagram

Each component appears as a box with a `«component»` header band and a list of the target's public types beneath it as provided interfaces. Dependencies between targets render as dotted arrows from the consumer to the dependency. The native SVG layout arranges components topologically — consumers at the top, leaf dependencies at the bottom — and is cycle-safe.

---

## Working With the Diagram

The native SVG renderer (the fastest format) supports interactive features that the WebView-based formats don't. These features apply to class diagrams and sequence diagrams; activity, state machine, ER, and component diagrams use the same canvas but are read-only.

### Zoom and Pan

A floating zoom toolbar sits in the top-trailing corner of the diagram canvas:

| Action | Toolbar | Shortcut |
|---|---|---|
| Zoom in | `+` button | ⌘= |
| Zoom out | `−` button | ⌘− |
| Fit to window | Compass arrows | ⌘9 |
| Actual size | Equal sign | ⌘0 |
| Reset (fit + center) | Reset arrow | ⇧⌘R |

The current zoom percentage is shown next to the toolbar. ⌘ + scroll-wheel also zooms — non-⌘ scroll falls through so trackpad pan still works.

### Selecting Nodes

Click a node on a class diagram, or a participant box on a sequence diagram, to select it. The selected node is drawn with an accent-colored ring. Click an empty area of the canvas to clear the selection.

When the canvas has keyboard focus, arrow keys move the selection to the spatially nearest node in the chosen direction (sequence diagrams only honor left/right since participants share a single row). Press **Esc** to clear the selection.

### Hover Tooltips

A floating tooltip appears in the top-leading corner of the canvas while you hover a node. It shows the node's stereotype, label, and (when available) the source location as `filename:line`.

### Reveal in Source

When a selected node has a known `sourceLocation`, a **Reveal in Source** floating button appears (⌘J also triggers it). Activating it opens the source file in Developer Mode's middle pane, scrolls to the declaration line, and highlights it in yellow. Source locations come from a SwiftSyntax `SourceLocationConverter` and are populated for class / struct / enum / actor / protocol / extension declarations.

### Exporting

A diagram-export menu in the top-trailing corner of the canvas saves the currently displayed diagram. Menu items adapt to what the active script supports:

| Format | Menu item | Notes |
|---|---|---|
| PDF | **Export as PDF…** | Vector via SwiftUI `ImageRenderer` + `CGContext` PDF consumer |
| PNG | **Export as PNG…** | Raster, 2× retina |
| SVG | **Export as SVG…** | Available when the active script's format is already `.svg` |
| Source text | **Export markup…** | Saves `.puml` / `.mmd` / `.nomnoml` for WebView-rendered formats |

---

## Copying the Diagram Markup

In Developer Mode, switch to the **Markup** tab in the right pane to see the raw PlantUML or Mermaid markup. To copy it:

1. Click inside the Markup tab.
2. Press **Cmd-A** to select all, then **Cmd-C** to copy.

You can paste the markup into:
- [planttext.com](https://www.planttext.com) or the PlantUML CLI for PlantUML diagrams.
- [mermaid.live](https://mermaid.live) or any Mermaid-compatible tool for Mermaid diagrams.
- A Markdown file — Mermaid blocks render natively on GitHub and in many editors.

---

## Diagram History

Every diagram you generate can be saved to history by clicking the **Save** button in the toolbar. Saved diagrams appear in the history section of the sidebar (in both Explorer and Developer modes).

Each history entry records:
- The diagram name (auto-generated from the selected file/folder names)
- The diagram mode (class, sequence, dependency, activity, state machine, ER, or component)
- The timestamp

Click a history entry to reload the diagram. You can also delete history entries by swiping or using the context menu.

History is stored in Core Data and persists between app launches.

---

## Pro Features

SwiftUML Studio uses a freemium model. The free tier provides the full Explorer Mode experience with class diagram generation. Pro unlocks advanced capabilities.

### What Pro Unlocks

| Feature | Free | Pro |
|---|---|---|
| Explorer Mode dashboard, insights, suggestions | Yes | Yes |
| Class diagrams (view only) | Yes | Yes |
| Sequence diagrams | — | Yes |
| Dependency graphs | — | Yes |
| State machine diagrams | — | Yes |
| Activity diagrams | — | Yes |
| Entity-Relationship diagrams (SwiftData / Core Data / GRDB / SQLite.swift) | — | Yes |
| Component diagrams (SPM targets + provided interfaces) | — | Yes |
| Format selection (PlantUML / Mermaid / Nomnoml / SVG) | — | Yes |
| Diagram markup export (copy/save) | — | Yes |
| Diagram export to PDF / PNG / SVG | — | Yes |
| Opening more than one project | — | Yes |
| Architecture change tracking (snapshots) | — | Yes |
| Review reminders | — | Yes |

### Paywall

When you attempt to use a Pro-only feature, a paywall sheet appears. It lists what Pro unlocks and offers monthly and annual subscription options, plus a **Restore Purchases** link for existing subscribers.

The paywall is informative, not aggressive — it appears only when you specifically try to access a gated feature.

### Architecture Change Tracking

Pro subscribers can save architecture snapshots that capture the state of your project at a point in time:

- **Type count**, **relationship count**, **module count**, **file count**
- **Type breakdown** (structs, classes, enums, protocols, actors)
- **Top connected types** (most-referenced types)

When you save a snapshot, the app compares it against the previous snapshot for the same set of files and shows an **Architecture Diff**:

- Delta values for types, relationships, modules, and files (color-coded: green for increases, red for decreases)
- Type breakdown deltas (e.g., "+3 structs, -1 class")
- Complexity changes for individual types

Snapshots appear in the sidebar under the **Snapshots** section in Explorer Mode.

### Review Reminders

Pro subscribers can enable optional reminders to review their architecture on a regular cadence. When enabled, the app sends a local notification every 14 days prompting you to check how your codebase has evolved.

Toggle this in the Snapshots section of the Explorer sidebar.

---

## Known Limitations

**Internet connection required for PlantUML rendering.** PlantUML diagrams are rendered server-side by planttext.com and require an active internet connection — and send your diagram source there, which is why the preview asks before the first upload (see [above](#plantuml-sends-your-diagram-source-to-a-third-party)). Mermaid and Nomnoml render locally from bundled copies of their JavaScript and work fully offline, with no CDN fallback. The raw markup (in Developer Mode's Markup tab) is always available offline regardless of format.

**Inferred property types are not shown.** `let items = [Item]()` shows with no type in both builds; the CLI's `classdiagram --sdk` resolves it (see [On inferred types](#app-store-and-direct-download-builds)).

**The App Store build cannot load Swift Packages.** It needs calls the App Sandbox forbids. See [App Store and Direct Download Builds](#app-store-and-direct-download-builds) for the full comparison.

**Variable-receiver calls are unresolved in sequence diagrams.** `dep.doWork()` where `dep` is a local variable or parameter cannot be resolved statically. Such calls appear as notes in the diagram, beside the type that made the call, and are not expanded further.

**A file nested more than 256 levels deep is read only up to that point.** SwiftParser follows nesting 256 levels deep, counting each `(`, `[`, `{`, generic `<` and `#if` it is inside, type and function bodies included. Past that it reads the rest of the file as unexpected text, so no declaration, call or import after that point is in any diagram. The parse still completes, and what came before it is drawn. When the code nested that deep is itself a type, the unread text can show up as part of that type. A generic `<` counts as a level, but a chain of `<` alone is read whole: reading stops only at another kind of nesting inside it. When that happens to a selected file, a banner above the diagram, **Part of a file is missing from this diagram**, lists each such file with the line and column where reading stopped.

**A `[` nested more than 10 deep in other `[` is read as a space.** In a chain of `[` such as `[[[1]]]` or `[[[Int]]]`, SwiftParser (since swift-syntax 602) and SourceKit take time that doubles with each `[`: a 26-deep chain took 14 s, and a 248-deep one never finished. So each `[` nested more than 10 deep, and the `]` that closes it, is read as a space, and the rest of the file is read as usual. A type written that deep shows spaces where those brackets were. When a selected file was read so, a banner above the diagram, **Deeply nested brackets read as spaces**, lists each such file with the line and column of its first cut bracket.

**No configuration file support in the GUI.** The GUI uses built-in defaults. Project-level `.swiftumlbridge.yml` settings (custom access levels, themes, extension display, etc.) are not applied. Use the CLI for configuration-file-driven generation.
