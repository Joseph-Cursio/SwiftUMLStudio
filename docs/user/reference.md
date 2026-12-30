# SwiftUMLBridge Reference Guide

Complete reference for all CLI options, YAML configuration fields, element kinds, relationship styles, themes, colors, and public framework types.

---

## Table of Contents

1. [CLI Reference](#cli-reference)
   - [Root Command](#root-command)
   - [Formats by Subcommand](#formats-by-subcommand)
   - [classdiagram](#classdiagram)
   - [sequence](#sequence)
   - [deps](#deps)
   - [activity](#activity)
   - [state](#state)
   - [er](#er)
   - [component](#component)
2. [Configuration File Schema](#configuration-file-schema) — one annotated
   example covering `files`, `elements`, `hideShowCommands`,
   `skinparamCommands`, `includeRemoteURL`, `theme`, `relationships`,
   `stereotypes`, `texts`, and `format`
3. [Diagram Formats](#diagram-formats)
   - [Class Diagrams](#class-diagrams)
   - [Sequence Diagrams](#sequence-diagrams)
   - [Dependency Graphs](#dependency-graphs)
4. [Element Kinds](#element-kinds)
5. [Access Levels](#access-levels)
6. [Relationship Arrows](#relationship-arrows)
7. [RelationshipStyle Properties](#relationshipstyle-properties)
8. [Themes](#themes)
9. [Colors](#colors)
10. [Output Destinations](#output-destinations)
11. [Glob Pattern Syntax](#glob-pattern-syntax)
12. [Framework API](#framework-api)
    - [ClassDiagramGenerator](#classdiagramgenerator)
    - [SequenceDiagramGenerator](#sequencediagramgenerator)
    - [DependencyGraphGenerator](#dependencygraphgenerator)
    - [ERDiagramGenerator](#erdiagramgenerator)
    - [ComponentExtractor](#componentextractor)
    - [DiagramFormat](#diagramformat)
    - [DepsMode](#depsmode)
    - [Configuration](#configuration)
    - [ConfigurationProvider](#configurationprovider)
    - [FileCollector](#filecollector)
    - [DiagramOutputting](#diagramoutputting)
    - [DiagramScript](#diagramscript)
    - [SequenceScript](#sequencescript)
    - [DepsScript](#depsscript)
    - [ERScript](#erscript)
    - [ComponentScript](#componentscript)
    - [DiagramPresenting](#diagrampresenting)
    - [BrowserPresenter](#browserpresenter)
    - [ConsolePresenter](#consolepresenter)
    - [CallGraph](#callgraph)
    - [CallEdge](#calledge)
    - [DependencyGraphModel](#dependencygraphmodel)
    - [DependencyEdge](#dependencyedge)
    - [DependencyEdgeKind](#dependencyedgekind)
    - [ImportEdge](#importedge)
    - [ERModel](#ermodel)
    - [EREntity](#erentity)
    - [ERAttribute](#erattribute)
    - [ERRelationship](#errelationship)
    - [ERCardinality](#ercardinality)
    - [ComponentModel](#componentmodel)
    - [Component](#component)
    - [ComponentDependency](#componentdependency)
    - [SPMPackageDescription](#spmpackagedescription)
    - [SPMTargetDescription](#spmtargetdescription)
    - [SPMPackageReader](#spmpackagereader)
    - [TypeInfo](#typeinfo)
    - [BridgeLogger](#bridgelogger)
13. [Version](#version)
14. [Studio App Reference](#studio-app-reference)
    - [App Modes](#app-modes)
    - [Diagram Modes](#diagram-modes)
    - [Project Analysis](#project-analysis)
    - [Subscription and Feature Gating](#subscription-and-feature-gating)
    - [SwiftData Entities](#swiftdata-entities)
    - [Architecture Diff](#architecture-diff)

---

## CLI Reference

### Root Command

```
swiftumlbridge [--version] [--help] <subcommand>
```

| Option | Description |
|---|---|
| `--version` | Print the tool version and exit (e.g. `1.0.0`) — the value of `Version.current` |
| `--help` | Print help and exit |

The default subcommand is `classdiagram`. Running `swiftumlbridge` with no verb is equivalent to `swiftumlbridge classdiagram`.

**Subcommands:** `classdiagram`, `sequence`, `deps`, `activity`, `state`, `er`, `component`.

**Deeply nested `[`.** Every subcommand reads a file with each `[` nested more than 10 deep in other `[`, and the `]` that closes it, as a space. In a chain such as `[[[1]]]` or `[[[Int]]]`, both SwiftParser (since swift-syntax 602) and SourceKit take time that doubles with each `[`, so a 26-deep chain took 14 s and a 248-deep one never finished. Everything else in the file is read, what follows the chain included, so the diagram is the same unless it shows the chain's own text: a type written that deep shows spaces where those brackets were. Brackets in comments and string literals do not count. For each such file, the command writes one line to stderr after its output, and before any error. The exit status is unchanged:

```
warning: Sources/Grid.swift:2:25: a `[` nested more than 10 deep in other `[`. It and each such `[` after it in the file were read as spaces, with their `]`, as each one doubles the time a parse takes
```

**Code nested more than 256 levels deep.** SwiftParser follows nesting 256 levels deep, counting each `(`, `[`, `{`, generic `<` and `#if` around a piece of code. Past that it reads nothing more of the file as code, so no type, call or import that follows is in any diagram, and what came before is drawn. When the code nested that deep is itself a type, the unread text can show up as part of that type. A generic `<` counts as a level, but a chain of `<` alone is read whole: reading stops only at another kind of nesting inside it. Every subcommand then writes one line for each such file, in the same way, with the line and column where reading stopped:

```
warning: Sources/Table.swift:2:523: code nested more than 256 levels deep, counting each `(`, `[`, `{`, generic `<` and `#if` around it. The rest of the file, from here on, was not read as code, so the types, calls and imports in it are missing from the diagram
```

---

### Formats by Subcommand

Every subcommand's `--format` accepts `plantuml`, `mermaid`, `nomnoml`, and `svg`. Not every diagram type has a Nomnoml or SVG emitter, though, and where one is missing the subcommand falls back to another language. This table shows what `--output consoleOnly` prints for each:

| Subcommand | `--format nomnoml` | `--format svg` |
|---|---|---|
| `classdiagram` | Nomnoml class diagram | SVG document; with `--package`, each target's types sit in a labelled grouping box |
| `sequence` | Mermaid `sequenceDiagram` (fallback) | SVG document |
| `activity` | Mermaid `flowchart TD` (fallback) | SVG document |
| `deps` | Nomnoml graph, in both `--types` and `--modules` mode | SVG document, in both `--types` and `--modules` mode; with `--package`, each target's types sit in a labelled grouping box (`--types`), or each target is stereotyped with its kind (`--modules`) |
| `state` | Mermaid `stateDiagram-v2` (fallback) | Mermaid `stateDiagram-v2` (fallback) |
| `er` | Mermaid `erDiagram` (fallback) | Mermaid `erDiagram` (fallback) |
| `component` | Mermaid `flowchart TD` (fallback) | SVG document |

`plantuml` and `mermaid` are native for every subcommand, except that `component --format mermaid` emits a `flowchart TD`, since Mermaid has no component dialect.

An SVG document is a complete, standalone `<svg …>` element, drawn from the same layout that SwiftUML Studio's native canvas renders, so you can redirect it straight to a file:

```bash
swiftumlbridge classdiagram Sources/ --format svg --output consoleOnly > classes.svg
swiftumlbridge deps Sources/ --modules --format svg --output consoleOnly > modules.svg
```

`classdiagram` and `deps` lay their SVG out with dagre, run in JavaScriptCore. If that layout fails, the boxes go on a plain grid instead, in the order the types were read. Every type and relationship is still drawn, but the edges are straight lines and there are no module boxes. The command then writes one line to stderr after the diagram, and the exit status is unchanged:

```
warning: the SVG layout failed (RangeError: Maximum call stack size exceeded.), so the boxes are on a grid
```

The error above is what an inheritance chain of about 8,400 classes or more gives: dagre recurses once per rank, past what JavaScriptCore allows. In the framework, `LayoutGraph.fallbackReason` holds the reason, and is `nil` when dagre laid the graph out.

With `--output browser` (the default) or `browserImageOnly`, where the diagram goes depends on the language the subcommand actually produced:

| Produced | Browser output |
|---|---|
| PlantUML | Opened at planttext.com, or not at all when the diagram is [too big](#diagrams-too-big-for-planttextcom) |
| SVG document | Written to `diagram.svg` in the temporary directory, replacing any earlier one, and opened with the app macOS has registered for `.svg` files |
| Nomnoml (`classdiagram`, `deps`) | Opened at nomnoml.com |
| Mermaid fallback from `--format nomnoml` (`sequence`, `activity`, `state`, `er`, `component`) or `--format svg` (`state`, `er`) | Opened at mermaid.live, as with `--format mermaid` |

#### Diagrams too big for planttext.com

A planttext.com address holds the whole diagram. When it would be longer than 8,000 characters, the command opens nothing, sends nothing, and exits with status 1:

```
Error: The diagram is too big for planttext.com: its address would have 27668 characters, and the limit is 8000. Nothing was opened or sent. Use --format svg to draw it on this Mac, or --output consoleOnly to print it.
```

For `state` and `er`, which have no SVG, the message names `--format mermaid` instead. The address holds compressed text, so the limit is often reached at 25,000 to 40,000 characters of PlantUML: a class diagram of a whole library is usually over it, and a `deps` graph rarely is.

RFC 9110 recommends that everything on the web support addresses of at least 8,000 bytes, and web servers' own defaults are close to that. What planttext.com accepts isn't documented. Up to v1.2.0 there was no limit, and the browser opened an address of any length.

---

### classdiagram

Generate a class diagram from Swift source files.

```
swiftumlbridge classdiagram [<paths>...] [options]
```

**Positional arguments:**

| Argument | Type | Description |
|---|---|---|
| `<paths>...` | `[String]` | Zero or more paths to `.swift` files or directories to scan recursively. Defaults to the current directory. A file that several paths reach is read once, and a path to nothing gets a warning. Ignored when `files.include` patterns are set in the config file. |

**Options:**

| Option | Type | Default | Description |
|---|---|---|---|
| `--config <path>` | `String?` | `nil` | Path to a custom `.swiftumlbridge.yml` file. When omitted, looks for `.swiftumlbridge.yml` in the current directory, then uses the built-in defaults. A file that cannot be used stops the run or is ignored with a warning; see [Configuration File Schema](#configuration-file-schema). |
| `--exclude <path>...` | `[String]` | `[]` | File or directory paths or [patterns](#glob-pattern-syntax) to exclude, taken from the current directory, also with `--package`. Takes precedence over positional path arguments. May be specified multiple times. |
| `--format <format>` | `DiagramFormat?` | `plantuml` | Diagram language. One of: `plantuml`, `mermaid`, `nomnoml`, `svg`. All four are native. Overrides the `format` field in the config file. See [Formats by Subcommand](#formats-by-subcommand). |
| `--output <output>` | `ClassDiagramOutput?` | `browser` | Output destination. One of: `browser`, `browserImageOnly`, `consoleOnly`. |
| `--sdk <path>` | `String?` | `nil` | macOS SDK path. With it, a stored property with no written type shows the type Swift infers (`var count = 0` is `~count : Int`); without it, only written types show. Each file is typechecked alone, so a type declared in another file stays unwritten. Typically `$(xcrun --show-sdk-path -sdk macosx)`. See [User Guide → Using an SDK Path](user-guide.md#using-an-sdk-path). |
| `--package <path>` | `String?` | `nil` | Path to a `Package.swift` directory. Activates module-aware mode: each type is tagged with its SPM target and rendered with an additional module stereotype. Overrides positional `<paths>` arguments; `files.include`, `files.exclude` and `--exclude` choose among the files of the package's targets. A relative path is read against the current directory, with each `..` removed by text as `cd` reads it, so `../MyPackage` works from a sibling directory. |
| `--show-extensions` | Flag | — | Show all extensions as separate nodes (overrides config file). |
| `--merge-extensions` | Flag | — | Fold extension members into parent type nodes, and draw the conformances extensions declare from them (overrides config file). |
| `--hide-extensions` | Flag | — | Remove all extensions from the diagram (overrides config file). |
| `--verbose` | Flag | `false` | Print the log on stderr, one line per message, such as `info: reading config file .swiftumlbridge.yml`. |
| `--help` | Flag | — | Print subcommand help and exit. |

**Extension flags override `elements.showExtensions`.** If more than one is passed, the last one wins. With none, the config file decides, and without that key, extensions are shown as separate nodes.

If the paths or the package, and the `files.include` / `files.exclude` / `--exclude` filters, leave no Swift files, the command fails with an error.

**Examples:**

```bash
# Diagram all Swift files in Sources/, open in browser (PlantUML, default)
swiftumlbridge classdiagram Sources/

# Generate Mermaid output and open in Mermaid Live editor
swiftumlbridge classdiagram Sources/ --format mermaid

# Print Mermaid markup to stdout
swiftumlbridge classdiagram Sources/ --format mermaid --output consoleOnly

# Use a custom config, write PlantUML to stdout
swiftumlbridge classdiagram Sources/ --config ./docs/diagram.yml --output consoleOnly

# Diagram with inferred property types, open PNG
swiftumlbridge classdiagram Sources/ \
  --sdk "$(xcrun --show-sdk-path -sdk macosx)" \
  --output browserImageOnly

# Exclude generated files
swiftumlbridge classdiagram Sources/ --exclude Sources/Generated/ --exclude Sources/Mocks/

# Merge extensions for a compact overview
swiftumlbridge classdiagram Sources/ --merge-extensions

# Module-aware diagram driven by an SPM package — each type is tagged with
# its owning target. Positional <paths> are ignored when --package is set.
swiftumlbridge classdiagram --package /path/to/MyPackage

# The same without one target's files, from inside the package
swiftumlbridge classdiagram --package . --exclude Sources/Mocks
```

---

### sequence

Generate a sequence diagram by statically tracing call edges from a named entry-point method.

```
swiftumlbridge sequence [<paths>...] --entry Type.method [options]
```

**Positional arguments:**

| Argument | Type | Description |
|---|---|---|
| `<paths>...` | `[String]` | Paths to `.swift` files or directories. Defaults to the current directory (`.`). |

**Required option:**

| Option | Type | Description |
|---|---|---|
| `--entry <Type.method>` | `String` | Entry point in `TypeName.methodName` form (e.g., `--entry ClassDiagramGenerator.generateScript`). Case-sensitive. A method declared in `extension Alias`, after `typealias Alias = Real`, is `Real.method`, and `Alias.method` means it too. A typed name has no file to rank from, so when `Alias` has several declarations it means the first with a body for the method, a top-level type of that name before a typealias, and a typealias before a nested type of that name or a type the files only extend; a protocol requirement has no body and does not count. When several have a body, name the aliased type to choose. That works only for a type with a name of its own: same-named aliased types cannot be told apart, and a nested type or extension that loses to a typealias with the method cannot be typed. A method of a nested type is typed with the type's whole name, the method being what follows the last dot: `Outer.Inner.method` reaches one in `Inner`'s own body, as `Inner.method` does, and one in `extension Outer.Inner`. An extension is filed under the name it is written with, so one in `extension O.Inner`, after `typealias O = Outer`, is `O.Inner.method`, the name the Studio's entry list gives it, and not `Outer.Inner.method`. A first part that is an alias of a type outside the diagram is followed, as for a whole alias: `extension Base.Inner`, after `typealias Base = Second`, is `Second.Inner.method`, and a typed `Base.Inner.method` reaches it too. A dotted target with a typealias before its last part, as `typealias Svc = O.Inner` after `typealias O = Outer`, reaches the type's own body as well as an `extension O.Inner`, and so does a typed `O.Inner.method`. A target with its own file's module first, as `typealias Svc = App.Real` in the module App, reaches the type too: no module is known by name, so a first part that the alias's file does not import, and that names no type or typealias of the project, is read as that module. A typed name with a module first, as `MyModule.Loader.load`, reads as a type `MyModule.Loader`, and a target of `any P` or `P & Q` is not followed. When the entry comes to no method with a body, as those do, the diagram is empty and a warning on stderr says so; name the type where one can be typed. A method named with a keyword, ``func `default`()``, is typed with or without its backticks, as `Keyed.default` or ``'Keyed.`default`'`` (quoted for the shell), as a call after a `.` may write it either way. The exceptions are `self`, `Self`, `init`, `Type` and `Protocol`, which are found only as they are declared: ``func `self`()`` is ``'Keyed.`self`'``, and `Keyed.self` draws an empty diagram, and the warning on stderr says so. `func Type()`, declared without backticks, is `Keyed.Type`. |

**Options:**

| Option | Type | Default | Description |
|---|---|---|---|
| `--depth <n>` | `Int` | `3` | Maximum call-graph depth to traverse from the entry point. |
| `--format <format>` | `DiagramFormat?` | `plantuml` | Diagram language. One of: `plantuml`, `mermaid`, `nomnoml`, `svg`. `nomnoml` falls back to Mermaid text. See [Formats by Subcommand](#formats-by-subcommand). |
| `--output <output>` | `ClassDiagramOutput?` | `browser` | Output destination. One of: `browser`, `browserImageOnly`, `consoleOnly`. |
| `--config <path>` | `String?` | `nil` | Path to a custom `.swiftumlbridge.yml` config file. |
| `--sdk <path>` | `String?` | `nil` | Reserved. Accepted and ignored: the sequence extractor reads no types from SourceKit. |
| `--help` | Flag | — | Print subcommand help and exit. |

**Call resolution rules:**

| Call pattern | Resolved as |
|---|---|
| `self.method()`, `Self.method()` | Same type as caller |
| `TypeName.method()` (uppercase receiver), `TypeName().method()` | `TypeName` |
| `TypeName()` | `TypeName`, as `init()` |
| `TypeName.shared.method()` | The type of `shared` |
| `.make()`, `.failed(1)` | The type expected there, if it is written near the call |
| `bareMethod()` (no receiver) | Same type as caller |
| `print()`, `aFunctionOutsideTypes()` | Unresolved — emitted as a note |
| `variable.method()` (lowercase receiver) | Unresolved — emitted as a note |
| `TypeName.make().method()`, `TypeName.all[0].method()` | Unresolved — emitted as a note |
| Closure (`completion()`, `self.onSave()`) / complex expression call | Unresolved — emitted as a note |

An enum case in a pattern and the condition of an `#if` aren't calls: see [Call resolution](#call-resolution).

Unresolved calls appear in the diagram as notes rather than arrows and are not expanded further during traversal.

**Order:** Calls are drawn in the order they run, as far as the source tells. See [Call order](#call-order).

**`await` detection:** These calls are marked as async and rendered with a distinct arrow style:

- The call that `await` is applied to, also when a property or an element of its result is read: `load()` in `await load()`, `await (load())` and `await load().count`. In `await (first(), second())` it is both.
- The value of an `async let`, in the same way: `async let total = load()`.
- Any other call that the `await` or `async let` covers, if its method has a body in the source and is declared `async`: `total()` in `await save(total())`.

In `await Task { … }.value` and `await Counter().total` the property is what is waited for, so `Task` and `Counter()` aren't marked. Nor is a method of the calling type that is declared without `async`, if the `await` can be for something else: `size()` in `await (size(), load())` or `await size().value`.

**Examples:**

```bash
# Trace ClassDiagramGenerator.generateScript up to depth 3 (default), open in browser
swiftumlbridge sequence Sources/ --entry ClassDiagramGenerator.generateScript

# Same entry point, Mermaid format, printed to stdout
swiftumlbridge sequence Sources/ \
  --entry ClassDiagramGenerator.generateScript \
  --format mermaid --output consoleOnly

# Deeper traversal
swiftumlbridge sequence Sources/ --entry MyService.handle --depth 5

# Multiple source directories
swiftumlbridge sequence Sources/ Tests/ --entry AuthService.login
```

---

### deps

Generate a dependency graph from Swift source files. Supports both type-level graphs (inheritance and conformance edges) and module-level graphs (import statement edges).

```
swiftumlbridge deps [<paths>...] [--modules] [--types] [--public-only] [--exclude <pattern>...] [--format <format>] [--output <output>] [--package <path>] [--config <path>]
```

**Positional arguments:**

| Argument | Type | Description |
|---|---|---|
| `<paths>...` | `[String]` | Paths to `.swift` files or directories. Defaults to the current directory. Ignored when `--package` is provided. |

**Flags:**

| Flag | Type | Description |
|---|---|---|
| `--modules` | `Bool` | Generate a module-level graph from import statements. Takes precedence over `--types` when both are set. |
| `--types` | `Bool` | Generate a type-level graph from inheritance and conformance relationships. This is the default when neither flag is set. |
| `--public-only` | `Bool` | Include only `open` and `public` types, a nested type by its own access level, as in class diagrams. Types mode only; has no effect in modules mode. |

**Options:**

| Option | Type | Default | Description |
|---|---|---|---|
| `--exclude <pattern>...` | `[String]` | `[]` | Exclude type or module names matching these glob patterns. A nested type is matched by its own name and by its name with the types around it, so `CodingKeys` hides every nested `CodingKeys`. The full name is the one its declaration has: a type in `extension ModA.Outer` is `ModA.Outer.Added`, not `Outer.Added`. In modules mode an import edge is dropped when either module matches, and with `--package` an excluded target is left out with its edges. In types mode with `--package`, a pattern also matches a type's name spelled with its module, which is how a split node is drawn, so `--exclude ModA.Base` hides ModA's `Base`, however it is written, and keeps ModB's. Replaces the config file's `elements.exclude` rather than adding to it. May be specified multiple times. |
| `--format <format>` | `DiagramFormat?` | `plantuml` | Diagram language. One of: `plantuml`, `mermaid`, `nomnoml`, `svg`. All four are native, in both `--types` and `--modules` mode. See [Formats by Subcommand](#formats-by-subcommand). |
| `--output <output>` | `ClassDiagramOutput?` | `browser` | Output destination. One of: `browser`, `browserImageOnly`, `consoleOnly`. |
| `--package <path>` | `String?` | `nil` | Path to a `Package.swift` directory. Activates module-aware mode: in `--modules` each SPM `target_dependencies` pair becomes an edge (authoritative — system frameworks are excluded); in `--types` each type is tagged with the SPM target that declares it (where two targets declare one name, the one the writer's file means through its imports, as `classdiagram` reads it; when both are edge ends they are two nodes, spelled with their modules as Swift does, `ModA.Base` and `ModB.Base`, the prefix being the module, not an enclosing type; a target's type and a same-named type outside the package, such as Swift's `Identifiable`, are likewise two nodes, the outside one keeping its plain name; an end written with its module, `ModB.Base`, meets ModB's node), rendered as a `<<Module>>` stereotype in PlantUML, Mermaid and Nomnoml, and in SVG as a labelled grouping box around each target's types; in `--modules` each target is labelled with its kind, `<<library>>` or `<<executable>>`, in every format; a type outside the package, one the writer's file sees no project type for, takes the first target, in path order (sorted by byte, so `Sources/Zed` comes before `Sources/app`), that extends it. Overrides `<paths>`. Test targets are excluded. A relative path is read against the current directory, with each `..` removed by text as `cd` reads it, so `../MyPackage` works from a sibling directory. |
| `--config <path>` | `String?` | `nil` | Path to a custom `.swiftumlbridge.yml` config file. |
| `--help` | Flag | — | Print subcommand help and exit. |

**Config file usage:** Only `format`, `elements.havingAccessLevel`, and `elements.exclude` are read from the config file. `--public-only` replaces only `elements.havingAccessLevel`, so the file's `elements.exclude` still applies; `--exclude` replaces only `elements.exclude`, so its patterns stand in place of the file's and the file's `elements.havingAccessLevel` still applies. `elements.exclude` applies in modules mode too, so a pattern there that also matches a module or target name hides it from `deps --modules`. All other fields (relationships, themes, stereotypes, etc.) are ignored by the `deps` subcommand.

**Examples:**

```bash
# Type-level dependency graph, PlantUML, open in browser
swiftumlbridge deps Sources/

# Module-level graph, Mermaid, print to stdout
swiftumlbridge deps Sources/ --modules --format mermaid --output consoleOnly

# Public types only, print to stdout
swiftumlbridge deps Sources/ --public-only --output consoleOnly

# Exclude standard library modules from a module-level graph
swiftumlbridge deps Sources/ --modules --exclude Foundation --exclude Swift

# Type-level graph excluding generated types
swiftumlbridge deps Sources/ --exclude "Generated*" --format mermaid

# SPM-aware module graph: edges come from target_dependencies, nodes carry
# <<library>> / <<executable>> stereotypes, in every format.
swiftumlbridge deps --package . --modules --output consoleOnly

# SPM-aware type graph: each type is tagged with its owning module.
swiftumlbridge deps --package . --output consoleOnly
```

---

### activity

Generate an activity diagram showing the control flow inside a single Swift method.

```
swiftumlbridge activity [<paths>...] --entry Type.method [options]
```

**Positional arguments:**

| Argument | Type | Description |
|---|---|---|
| `<paths>...` | `[String]` | Paths to `.swift` files or directories. Defaults to the current directory (`.`). |

**Required option:**

| Option | Type | Description |
|---|---|---|
| `--entry <Type.method>` | `String` | Entry point in `TypeName.methodName` form (e.g., `--entry AuthService.login`). Case-sensitive. A method declared in `extension Alias`, after `typealias Alias = Real`, is `Real.method`, and `Alias.method` means it too. A typed name has no file to rank from, so when `Alias` has several declarations it means the first with a body for the method, a top-level type of that name before a typealias, and a typealias before a nested type of that name or a type the files only extend; a protocol requirement has no body and does not count. When several have a body, name the aliased type to choose. That works only for a type with a name of its own: same-named aliased types cannot be told apart, and a nested type or extension that loses to a typealias with the method cannot be typed. A method of a nested type is typed with the type's whole name, the method being what follows the last dot: `Outer.Inner.method` reaches one in `Inner`'s own body, as `Inner.method` does, and one in `extension Outer.Inner`. An extension is filed under the name it is written with, so one in `extension O.Inner`, after `typealias O = Outer`, is `O.Inner.method`, the name the Studio's entry list gives it, and not `Outer.Inner.method`. A first part that is an alias of a type outside the diagram is followed, as for a whole alias: `extension Base.Inner`, after `typealias Base = Second`, is `Second.Inner.method`, and a typed `Base.Inner.method` reaches it too. A dotted target with a typealias before its last part, as `typealias Svc = O.Inner` after `typealias O = Outer`, reaches the type's own body as well as an `extension O.Inner`, and so does a typed `O.Inner.method`. A target with its own file's module first, as `typealias Svc = App.Real` in the module App, reaches the type too: no module is known by name, so a first part that the alias's file does not import, and that names no type or typealias of the project, is read as that module. A typed name with a module first, as `MyModule.Loader.load`, reads as a type `MyModule.Loader`, and a target of `any P` or `P & Q` is not followed. When the entry comes to no method with a body, as those do, the diagram is empty and a warning on stderr says so; name the type where one can be typed. A method named with a keyword, ``func `default`()``, is typed with or without its backticks, as `Keyed.default` or ``'Keyed.`default`'`` (quoted for the shell), as a call after a `.` may write it either way. The exceptions are `self`, `Self`, `init`, `Type` and `Protocol`, which are found only as they are declared: ``func `self`()`` is ``'Keyed.`self`'``, and `Keyed.self` draws an empty diagram, and the warning on stderr says so. `func Type()`, declared without backticks, is `Keyed.Type`. |

**Options:**

| Option | Type | Default | Description |
|---|---|---|---|
| `--format <format>` | `DiagramFormat?` | `plantuml` | Diagram language. One of: `plantuml`, `mermaid`, `nomnoml`, `svg`. `nomnoml` falls back to Mermaid text. See [Formats by Subcommand](#formats-by-subcommand). |
| `--output <output>` | `ClassDiagramOutput?` | `browser` | Output destination. One of: `browser`, `browserImageOnly`, `consoleOnly`. |
| `--config <path>` | `String?` | `nil` | Path to a custom `.swiftumlbridge.yml` config file. |
| `--help` | Flag | — | Print subcommand help and exit. |

**Control-flow constructs rendered:** `if` / `else if` / `else`, `switch`, `for` / `while` / `repeat` loops, `do` / `try` / `catch`, `async` / `await`, and task-group fork / join.

**Examples:**

```bash
# Activity diagram for AuthService.login, opened in browser (PlantUML)
swiftumlbridge activity Sources/ --entry AuthService.login

# Mermaid output to stdout
swiftumlbridge activity Sources/ --entry AuthService.login \
  --format mermaid --output consoleOnly

# Custom config file
swiftumlbridge activity Sources/ --entry MyService.run --config ./configs/diagram.yml
```

---

### state

Detect state machines in Swift source and render the selected one as a state diagram. A state machine is recognized when an `enum` with no associated values is held as a property on another type and assigned in that type's functions, closures or accessors. Assignments in a `switch` over the property give the higher confidence levels; see [the user guide](user-guide.md#generating-state-machine-diagrams).

```
swiftumlbridge state [<paths>...] [--list | --state HostType.EnumType] [options]
```

**Positional arguments:**

| Argument | Type | Description |
|---|---|---|
| `<paths>...` | `[String]` | Paths to `.swift` files or directories. Defaults to the current directory. |

**Flags:**

| Flag | Short | Description |
|---|---|---|
| `--list` | `-l` | List detected candidate state machines and exit. |
| `--state <HostType.EnumType>` | `-s` | Render the state machine with the name `--list` gives it. When omitted and `--list` is not given, the command lists candidates. |

**Options:**

| Option | Type | Default | Description |
|---|---|---|---|
| `--format <format>` | `DiagramFormat?` | `plantuml` | Diagram language. One of: `plantuml`, `mermaid`, `nomnoml`, `svg`. `nomnoml` and `svg` both fall back to Mermaid text. See [Formats by Subcommand](#formats-by-subcommand). |
| `--output <output>` | `ClassDiagramOutput?` | `browser` | Output destination. One of: `browser`, `browserImageOnly`, `consoleOnly`. |
| `--config <path>` | `String?` | `nil` | Path to a custom `.swiftumlbridge.yml` config file. |
| `--help` | Flag | — | Print subcommand help and exit. |

**Examples:**

```bash
# List candidate state machines
swiftumlbridge state Sources/ --list

# Short form
swiftumlbridge state Sources/ -l

# Render a specific state machine in PlantUML, open in browser
swiftumlbridge state Sources/ --state TrafficLight.Color

# One of two machines that would both be called Job.Phase
swiftumlbridge state Sources/ --state Job.Phase.upload

# Mermaid output to stdout
swiftumlbridge state Sources/ -s TrafficLight.Color \
  --format mermaid --output consoleOnly > state.mmd
```

A machine is called `HostType.EnumType` when no other has that name. When several do, each gets the types around its host (`LoginView.Model.State` and `PlayerView.Model.State`), and if they are still alike, its property (`Job.Phase.upload` and `Job.Phase.download`). `--state` takes a longer name too when a shorter one would do, and lists the choices if the name you give it could mean several machines. A name that `--list` prints always means that machine.

---

### er

Generate an Entity-Relationship diagram from persisted-model declarations. Sources may be Swift files (SwiftData `@Model`, GRDB record protocols, SQLite.swift `Table` declarations) and/or Core Data `.xcdatamodeld` bundles. A single run can mix all four — the extracted entities and relationships are merged into one ER model.

```
swiftumlbridge er [<paths>...] [options]
```

**Positional arguments:**

| Argument | Type | Description |
|---|---|---|
| `<paths>...` | `[String]` | Paths to Swift files, directories, and/or `.xcdatamodeld` bundles. Defaults to the current directory (`.`). Paths with the `.xcdatamodeld` suffix are routed to the Core Data extractor; everything else is parsed as Swift. |

**Options:**

| Option | Type | Default | Description |
|---|---|---|---|
| `--format <format>` | `DiagramFormat?` | `plantuml` | Diagram language. One of: `plantuml`, `mermaid`, `nomnoml`, `svg`. `nomnoml` and `svg` both fall back to Mermaid text. See [Formats by Subcommand](#formats-by-subcommand). |
| `--output <output>` | `ClassDiagramOutput?` | `browser` | Output destination. One of: `browser`, `browserImageOnly`, `consoleOnly`. |
| `--config <path>` | `String?` | `nil` | Path to a custom `.swiftumlbridge.yml` config file. |
| `--help` | Flag | — | Print subcommand help and exit. |

**Supported persistence stacks:**

| Stack | Detection signal | Cardinality source |
|---|---|---|
| **SwiftData** | `@Model` class; properties whose type is one, or with `@Relationship` | Type of the property and of its inverse (optional, array, scalar) |
| **Core Data** | `.xcdatamodeld` bundle (`.xccurrentversion` plist selects the active version) | `<relationship maxCount=…>` XML attribute; `parentEntity` becomes an "is a" edge |
| **GRDB** | Type conforms to `FetchableRecord` / `PersistableRecord` / similar | Typed associations: `belongsTo`, `hasOne`, `hasMany` |
| **SQLite.swift** | `Table("name")` value with `Expression<T>("col")` columns | Foreign-key columns matched by name |

A framework's own name may be written with its module: `@SwiftData.Model`, `GRDB.FetchableRecord` and `SQLite.Expression<Int64>("id")` are read as `@Model`, `FetchableRecord` and `Expression<Int64>("id")`. A name of the same spelling from another module, such as `@MyKit.Model`, is not. A member's `@SwiftData.Attribute`, `@SwiftData.Relationship` or `@SwiftData.Transient` is not read, because SwiftData's `@Model` macro does not read it either, so the property is persisted with no options. Write those attributes bare.

If no persisted models are found across all paths, the command fails with an error.

**Examples:**

```bash
# Mixed SwiftData + Core Data project, opened in browser
swiftumlbridge er Sources/ Resources/MyApp.xcdatamodeld

# SwiftData only, Mermaid markup printed to stdout
swiftumlbridge er Sources/Models/ --format mermaid --output consoleOnly

# Core Data bundle only, save the PlantUML markup
swiftumlbridge er Resources/MyApp.xcdatamodeld --output consoleOnly > er.puml
```

---

### component

Generate a PlantUML (or Mermaid fallback) Component diagram from a Swift Package. Components are SPM targets, edges come from `target_dependencies`, and provided interfaces are the public Swift types declared inside each target. The Mermaid output uses `flowchart TD` with subgraphs since Mermaid has no dedicated component-diagram dialect; `--format nomnoml` prints the same Mermaid text, since Nomnoml has no component dialect either.

```
swiftumlbridge component --package <path> [options]
```

**Required option:**

| Option | Type | Description |
|---|---|---|
| `--package <path>` | `String` | Path to a directory containing `Package.swift`. The CLI runs `swift package describe --type json` to enumerate targets. A relative path is read against the current directory, with each `..` removed by text as `cd` reads it, so `../MyPackage` works from a sibling directory. |

**Options:**

| Option | Type | Default | Description |
|---|---|---|---|
| `--format <format>` | `DiagramFormat?` | `plantuml` | Diagram language. One of: `plantuml`, `mermaid`, `nomnoml`, `svg`. `nomnoml` falls back to Mermaid text. See [Formats by Subcommand](#formats-by-subcommand). |
| `--output <output>` | `ClassDiagramOutput?` | `browser` | Output destination. One of: `browser`, `browserImageOnly`, `consoleOnly`. |
| `--include-test-targets` | Flag | `false` | Include `.testTarget` targets. By default test targets are filtered out so the diagram focuses on shipping components. |
| `--help` | Flag | — | Print subcommand help and exit. |

**Stereotypes (PlantUML):**

| SPM target kind | Rendered stereotype |
|---|---|
| `.executable` / `.executableTarget` | `<<executable>>` |
| `.library` / `.target` | `<<library>>` |
| `.testTarget` | `<<test>>` (only when `--include-test-targets` is set) |
| Other | (no stereotype) |

**Examples:**

```bash
# Component diagram of the SwiftUMLBridge package itself
swiftumlbridge component --package SwiftUMLBridge

# Mermaid flowchart fallback, printed to stdout
swiftumlbridge component --package SwiftUMLBridge \
  --format mermaid --output consoleOnly

# Include test targets in the diagram
swiftumlbridge component --package SwiftUMLBridge --include-test-targets
```

---

## Configuration File Schema

The configuration file is a YAML file named `.swiftumlbridge.yml`. All fields are optional, and any field you omit uses its built-in default, with two exceptions: a relationship `style` needs all of `lineStyle`, `lineColor` and `textColor`, and a stereotype's `spot` needs both `character` and `color`. A file with no settings in it, empty or only comments, is all defaults. `sequence`, `activity`, `state` and `er` use only `format` from the config file, and `deps` uses `format` and two `elements` keys (see [deps](#deps)); other fields (elements, relationships, etc.) are class-diagram–specific and are ignored by those subcommands. `component` reads no config file.

**When a file cannot be used.** A value the tool cannot read, such as `format: Mermaid` or `lineStyle: Dashed`, makes the whole file unusable, and the CLI says so with the key at fault:

- A file named with `--config` must load. If it is missing or cannot be used, the run stops with exit code 1 and, for example, `Error: --config dg.yml: invalid value at relationships.inheritance.style.lineColor: '#FF0000' is not a colour name this tool knows`. The current directory's `.swiftumlbridge.yml` is not read in its place.
- A `.swiftumlbridge.yml` found in the current directory that cannot be used is ignored, with `warning: ignoring .swiftumlbridge.yml: <reason>` on stderr, and the run goes on with the built-in defaults.

A key the schema does not have, such as a misspelt `elemnts`, is ignored without a message. Colour names are read in any case: see [Colors](#colors).

**Annotated full schema:**

```yaml
# ─── files ─────────────────────────────────────────────────────────────────
files:
  include:
    # Glob patterns relative to the current directory. Absolute and ~ paths
    # work too, but select only files under the current directory, or with
    # --package, files of the package's targets.
    # When non-empty, positional <paths> arguments are ignored.
    # Type: [String]  Default: []
    - "Sources/**/*.swift"

  exclude:
    # Glob patterns. Matched files are excluded even if they match 'include'.
    # Type: [String]  Default: []
    - "Sources/Generated/**"
    - "Tests/**/Mock*.swift"

# ─── elements ──────────────────────────────────────────────────────────────
elements:
  havingAccessLevel:
    # Which type declarations (classes, structs, etc.) to include in the diagram.
    # Type: [AccessLevel]
    # Values: open | public | package | internal | private | fileprivate
    # Default: [open, public, package, internal, private] (fileprivate is left out)
    - public
    - internal

  showMembersWithAccessLevel:
    # Which member declarations (vars, funcs) to show inside included types.
    # Type: [AccessLevel]  Default: [open, public, package, internal, private]
    # (fileprivate is left out)
    - public

  showMemberAccessLevelAttribute: true
    # When true, prefix each member with + (public/open), ~ (internal/package),
    # or - (private/fileprivate).
    # Type: Bool  Default: true

  showNestedTypes: true
    # When true, nested type declarations are shown as child nodes connected
    # by composition arrows (+-- in PlantUML; skipped in Mermaid).
    # Type: Bool  Default: true

  showGenerics: true
    # When true, generic type parameters (<T>, <Key, Value>) appear on type nodes,
    # and an extension of a bound generic type shows the arguments it binds:
    # extension Foo<Int> reads Foo<Int>, extension [Int] reads Array<Int>.
    # Type: Bool  Default: true

  showExtensions: merged
    # Controls how extension declarations are rendered.
    # Type: all | merged | none
    #   all    — each extension is a separate node (default)
    #   merged — extension members are folded into the parent type node,
    #            and the conformances extensions declare are drawn from it.
    #            When the diagram hides that type, its first extension
    #            keeps its node and the others fold into it, as under `all`
    #   none   — extensions are hidden entirely
    # Also accepts Boolean: true → all, false → none
    # Default: all

  mergedExtensionMemberIndicator: "^"
    # String appended, after a space, to member names that were merged from
    # an extension. Only applies when showExtensions: merged, and only
    # PlantUML writes it. "" removes it; null keeps the default.
    # Type: String?  Default: "<&bolt>" (PlantUML's OpenIconic bolt)

  exclude:
    # Glob patterns matched against type names (not file paths).
    # Matched types are excluded from the diagram. An extension is matched by
    # the type it extends, without generic arguments or sugar: "Foo" also
    # excludes extension Foo<Int>, and "Array" extension [Int]. A nested type
    # is matched by its own name and by its name with the types around it,
    # so "Inner" and "Outer.Inner" each exclude struct Inner in Outer and
    # extension Outer.Inner. A pattern matches a whole name: "B.C" matches
    # neither "C" nor "A.B.C".
    # Type: [String]  Default: []
    - "UIViewController"
    - "NS*"

# ─── hideShowCommands ──────────────────────────────────────────────────────
hideShowCommands:
  # Raw PlantUML 'hide' or 'show' directives inserted verbatim into the diagram.
  # Ignored when format is 'mermaid'. Class diagrams only.
  # Type: [String]  Default: ["hide empty members"]
  - "hide empty members"
  - "hide @unlinked"

# ─── skinparamCommands ─────────────────────────────────────────────────────
skinparamCommands:
  # Raw PlantUML 'skinparam' directives inserted verbatim into the diagram.
  # Ignored when format is 'mermaid'. Class diagrams only.
  # Type: [String]  Default: ["skinparam shadowing false"]
  - "skinparam shadowing false"
  - "skinparam sequenceMessageAlign center"

# ─── includeRemoteURL ──────────────────────────────────────────────────────
includeRemoteURL:
  # URL for a PlantUML '!include' directive. Useful for shared style libraries.
  # Ignored when format is 'mermaid'. Class diagrams only.
  # Type: String?  Default: nil
  "https://raw.githubusercontent.com/example/styles/main/custom.iuml"

# ─── theme ─────────────────────────────────────────────────────────────────
theme: minty
  # PlantUML theme name. A built-in theme's camelCase name (see Themes) is written in kebab-case.
  # Anything else PlantUML's !theme takes, such as "name from <url>", is passed as written.
  # Ignored when format is 'mermaid'. Class diagrams only.
  # Type: String?  Default: nil
  # See the Themes section for available values.

# ─── relationships ─────────────────────────────────────────────────────────
# A relationships block replaces the built-in inheritance and realize labels:
# restate `label` for each you want labelled. The extension edge stays
# labelled `ext` unless dependency.label sets another.
relationships:
  inheritance:
    # Solid arrow (<|--) for class inheritance (e.g., class Dog: Animal)
    label: "inherits from"    # Text label on the arrow. Type: String?  Default: nil
    exclude:
      # Supertype names whose edges are hidden. Accepts glob patterns, matched
      # against the name as written: `Container*` for `Container<Int>`. An
      # attribute, specifier or pair of parentheses is not part of it:
      # `Sendable` hides `@unchecked Sendable`, and `P` hides `nonisolated P`
      # and `(P)`. A suppressed conformance such as `~Copyable` is no
      # supertype, so it draws no edge to exclude. A supertype written through a typealias is also matched by
      # the type it aliases: after `typealias Q = Proto`, either `Q` or `Proto`
      # hides `struct S: Q`. A short name inside a type is also matched by the
      # nested type it means: in `enum Outer`, `Base` or `Outer.Base` hides
      # `class Near: Base`. A name written through its module is also
      # matched by the type it means, with --package or where the folder of
      # the package's target tells it: `Q` hides `struct S: ModA.Q`.
      # Pooled with realize.exclude: a name in either list hides every
      # inheritance or conformance edge to that class or protocol, whichever
      # arrow it is drawn with. Extension edges are dependency.exclude's.
      # Type: [String]  Default: []
      - "NSObject"
    style:
      # Relationship style is applied to PlantUML output only; ignored for Mermaid.
      lineStyle: plain        # bold | dashed | dotted | hidden | plain
      lineColor: DarkGray     # HTML color name recognized by PlantUML
      textColor: DarkGray

  realize:
    # Dashed arrow (<|..) for conformance to a protocol the sources declare,
    # drawn or hidden. A conformance to one they do not declare, such as
    # Codable, is labelled and styled as inheritance.
    label: "conforms to"
    exclude:
      # Pooled with inheritance.exclude (see above).
      - "Codable"
      - "Sendable"
    style:
      lineStyle: dashed
      lineColor: RoyalBlue
      textColor: RoyalBlue

  dependency:
    # Dotted arrow (<..) from an extension's box to the type it extends
    label: "extends"
    exclude:
      # Extended-type names whose extension edge is hidden, written without
      # generic arguments ("Foo" for extension Foo<Int>). An extension of a
      # nested type is matched with and without the types around it: "Inner"
      # and "Outer.Inner" both reach extension Outer.Inner. The type the
      # extension extends is matched as it is declared too, so "Real" hides
      # the edge of extension Alias after typealias Alias = Real, and
      # "Foo.Inner" that of extension ModA.Foo.Inner. The extension's box and
      # its own conformances stay. No effect on an extension that is
      # merged into its type or hidden.
      - "Generated*"
    style:
      lineStyle: dotted
      lineColor: DarkGreen
      textColor: DarkGreen

# ─── stereotypes ───────────────────────────────────────────────────────────
stereotypes:
  # Spot characters and colors apply to PlantUML output only.
  class:
    name: "class"             # Display name shown after the spot character. Type: String?
    spot:
      character: "C"          # Single character shown in the type spot circle. Type: String
      color: AliceBlue        # HTML color name for the spot circle. Type: String
  struct:
    spot:
      character: "S"
      color: AntiqueWhite
  extension:
    spot:
      character: "X"
      color: AntiqueWhite
  enum:
    spot:
      character: "E"
      color: AntiqueWhite
  protocol:
    spot:
      character: "P"
      color: AntiqueWhite

# ─── texts ─────────────────────────────────────────────────────────────────
texts:
  # Page text sections added to the diagram. All fields are optional.
  # PlantUML: rendered as header/title/legend/caption/footer blocks.
  # Mermaid: title, header, and footer are rendered as %% comment lines.
  #          legend and caption are not supported in Mermaid and are ignored.
  header: "CONFIDENTIAL"      # Top of every page
  title: "My Architecture"   # Diagram title
  legend: "Legend text"       # Legend box (PlantUML only)
  caption: "Fig. 1"          # Caption below the diagram (PlantUML only)
  footer: "Generated by swiftumlbridge"  # Bottom of every page

# ─── format ────────────────────────────────────────────────────────────────
format: plantuml
  # Diagram language for the generated output.
  # Type: plantuml | mermaid | nomnoml | svg  Default: plantuml
  # Can be overridden at runtime with the --format CLI flag.
  # Applies to every subcommand except component, which reads no config file.
  # See "Formats by Subcommand" for which diagram types fall back.
```

---

## Diagram Formats

This section describes the PlantUML and Mermaid output for class diagrams, sequence diagrams, and dependency graphs. For which subcommands also emit Nomnoml and SVG, see [Formats by Subcommand](#formats-by-subcommand).

### Class Diagrams

#### PlantUML (default)

Set `format: plantuml` or pass `--format plantuml`. The generated script is wrapped in `@startuml` / `@enduml` and uses PlantUML class diagram syntax.

**Browser output:** The script is encoded and opened at [planttext.com](https://www.planttext.com).

**Script structure:**
```
@startuml
[!theme <name>]
[!include <url>]
' STYLE START
hide empty members
skinparam shadowing false
' STYLE END
set namespaceSeparator none
[header/title/legend/caption/footer blocks]
[type nodes]
[relationship arrows]
@enduml
```

**PlantUML-specific features:** themes, skinparam commands, hide/show commands, remote include URL, custom spot stereotypes, relationship line styles/colors, nested type `+--` composition connections.

#### Mermaid

Set `format: mermaid` or pass `--format mermaid`. The generated script starts with `classDiagram` and uses [Mermaid.js](https://mermaid.js.org) class diagram syntax.

**Browser output:** The script is base64-encoded and opened at [mermaid.live](https://mermaid.live).

**Script structure:**
```
classDiagram
[%% title: ...]
[%% header: ...]
[%% footer: ...]
[type nodes]
[relationship arrows]
```

**Mermaid-specific notes:**
- `hideShowCommands`, `skinparamCommands`, `includeRemoteURL`, `theme`, and `stereotypes` settings are ignored.
- `texts.legend` and `texts.caption` are ignored (not supported by Mermaid classDiagram).
- `texts.title`, `texts.header`, and `texts.footer` are emitted as `%% key: value` comment lines.
- Nested type composition connections (`+--`) are omitted (not supported by Mermaid classDiagram).
- Relationship line styles and colors are omitted (not supported by Mermaid classDiagram).
- Member format: variables as `Type name`, methods as `name()`, static members with `$` classifier suffix, and `async` and `throws` after those.
- Mermaid shows what follows a method's `()` after a colon, as it does a return type: `load() async throws` is drawn as `load() : async throws`.

**Member syntax comparison:**

| Member | PlantUML | Mermaid |
|---|---|---|
| Instance variable | `name : Type` | `Type name` |
| Static variable | `{static} name : Type` | `Type name$` |
| Instance method | `name` | `name()` |
| Static method | `{static} name` | `name()$` |
| `async throws` method | `name async throws` | `name() async throws` |
| Static `async throws` method | `{static} name async throws` | `name()$ async throws` |
| Enum case | `name` | `name` |

---

### Sequence Diagrams

Sequence diagrams trace the static call graph from an entry-point method using SwiftSyntax. Both PlantUML and Mermaid output are supported.

#### PlantUML sequence format

**Script structure:**
```
@startuml
title EntryType.entryMethod
participant EntryType
participant CalleeType
...

EntryType -> CalleeType : resolvedMethod()
EntryType ->> CalleeType : asyncMethod()
note right of EntryType: Unresolved: variableCall()
@enduml
```

**Arrow styles:**

| Arrow | Meaning |
|---|---|
| `->` | Synchronous call |
| `->>` | Asynchronous call (`await` or `async let`) |

Unresolved calls (variable-receiver, closures) appear as `note right of <Caller>: Unresolved: expr()` and are not expanded further. `<Caller>` is the type whose method made the call, so the note sits on that participant's lifeline, not on the message before it.

**Browser output:** Same encoding as class diagrams — opened at planttext.com.

#### Mermaid sequence format

**Script structure:**
```
sequenceDiagram
%% title: EntryType.entryMethod
participant EntryType
participant CalleeType
...

EntryType->>CalleeType: resolvedMethod()
EntryType-->>CalleeType: asyncMethod()
Note right of EntryType: Unresolved: variableCall()
```

**Arrow styles:**

| Arrow | Meaning |
|---|---|
| `->>` | Synchronous call (solid arrowhead) |
| `-->>` | Asynchronous call (dashed, indicating async) |

Unresolved calls appear as `Note right of <Caller>: Unresolved: expr()`, beside the type whose method made the call. In SVG, and on Studio's canvas, the note is centred 60 points right of that type's lifeline.

**Browser output:** Same base64 JSON encoding as class diagrams — opened at mermaid.live.

#### Call resolution

The sequence extractor uses SwiftSyntax to walk function bodies. Only statically resolvable calls produce arrows. The following table summarizes resolution behavior:

| Source pattern | Resolved? | calleeType |
|---|---|---|
| `self.method()`, `Self.method()` | Yes | same as caller |
| `TypeName.method()` (uppercase), `TypeName().method()` | Yes | `TypeName` |
| `TypeName()`, `Self()` | Yes, as `init()` | `TypeName`, same as caller |
| `TypeName.shared.method()` | If the type of `shared` is told | the type of `shared` |
| `.make()`, `.failed(1)` | If the type expected there is written near it | that type |
| `bareMethod()` | Yes | same as caller, or a type around it |
| `aFunctionOutsideTypes()`, `print()` | No | `nil` — emitted as note |
| `completion()`, `self.onSave()`, for a closure | No | `nil` — emitted as note |
| `variable.method()` (lowercase) | No | `nil` — emitted as note |
| `TypeName.make().method()`, `TypeName.all[0].method()` | No | `nil` — emitted as note |
| `{ }()` or complex expression | No | `nil` — emitted as note |

**A bare name** is looked up as Swift does it. `log()` is one of these, in this order:

1. A closure in a parameter or local variable of the code around the call, which is unresolved, or a function declared there.
2. A method of the type around the call, of a supertype, or a static one of a type around that. If the name is a property's, it is a closure and is unresolved.
3. A function outside any type that takes what the call passes, or a closure in a variable there. No participant has it, so it is unresolved. The sources have to declare it, unless it is a common one of Swift's or Apple's, such as `print` or `fatalError`.
4. Failing all of those, a method of the calling type, as it can be inherited from a type that isn't in the sources. If one of the others has the name of such a method, the call goes there instead.

A name with a capital first, as `Mailer()` or `_Mailer()`, is a type's in place of the last, so it calls an initializer. That is also so for a C function such as `CFRelease()`, which can't be told from a type. The calls in an initializer aren't followed.

**A name with only a dot in front** belongs to the type that is expected there. It is found if it is written for the variable, parameter or function result that the value is given to, or for a property of the type around the call or a static one of a type around that: in `state = .failed(1)`, from `var state: State` or `var state = State.idle`. As an argument of a call, in a collection, in a comparison, or assigned to another value's property, as in `view.state = .failed(1)`, it is unresolved.

**A path of names from a type**, as `Store.shared.queue`, goes to the type of its last property. That is told by the property's written type, or by a value such as `Store()` or `State.idle`. If the sources tell nothing of a `shared`, `default`, `standard`, `main` or `current`, it is the type in front, so `FileManager.default.removeItem()` goes to `FileManager`. Any other is unresolved, and so is one whose type is an optional or a protocol of the sources.

A generic parameter or an associated type stands for any type, so a call to one, such as `Item.make()`, is unresolved. The sources have to declare it, unless it is one of a common type of Swift's or Apple's, such as `Element` in an extension of `Array`.

An enum case in a pattern, as in `case .failed(let code)`, isn't a call, and neither is the condition of an `#if`, such as `os(macOS)`. In a pattern, `.name()` and `Type.name()`, with or without values, are taken for enum cases, so a call to a static method written that way isn't drawn.

A resolved call is followed into the method that it names, whether that is in the type's own body or in an extension, also for a nested type: from `Order`'s body inside `Shop` into `extension Shop.Order`, and back. A bare call and one to `self` or `Self` stay in the type around them, if it has the method with an overload that fits.

Of several overloads, a call is followed into those that fit its argument labels and trailing closures. A trailing closure fits a parameter unless that has a type that is declared in the sources, or a common one such as `Int`. If a type isn't known, it may be a function's. The types of other arguments aren't compared, so for `charge(5)` both `charge(_ amount: Int)` and `charge(_ account: String)` are followed. `Order.pay(order)` can give the function that pays `order`, so if no static `pay` takes one value, each `pay` of an order is followed. If no overload fits, none is, as the method is then another one, such as a superclass's.

Any other call is matched by name, and nothing tells which type Swift means. If both a top-level `Order` and `Shop.Order` have a `log()`, the calls of both can be drawn for `Order.log()`. So can those of another type called `Order` for a bare `log()` that its own type doesn't declare, as when it is inherited.

A nested type is drawn under the name that each call has for it, so one type can be two participants, `Order` and `Shop.Order`. The calls of a method that is followed come from the participant that the call it is followed from went to (see [Call order](#call-order)). The type of the entry is named as its method is declared: `Order` in its own body, `Shop.Order` in an extension.

#### Call order

Time goes down in a sequence diagram, so calls are drawn in the order they run:

- What a call is made on and passes comes before it: `items()`, `total()`, `charge()` for `charge(items().total())`.
- The calls in a closure come after the call or subscript that it is passed to, and those in a `defer` at the end of the code around it.
- The calls of a method that is followed come right after the call to it. The calls in a closure that it is passed come after those.

The source doesn't tell when a stored or escaping closure runs, or which branch is taken. A closure that isn't passed to a call is drawn where it is written, and all branches are drawn, one after the other. A call written for an `@autoclosure` parameter, as in `assert(isReady())`, is drawn before the call like any other argument, though it runs inside it.

A method is followed once. If several calls reach it, that is from the one nearest to the entry point, and of those equally near, the first.

#### Sequence diagram limitations

- **Variable-receiver calls are unresolved.** `dep.doWork()` where `dep` is a local variable or parameter cannot be statically resolved.
- **No dynamic dispatch resolution.** A call through a value of a protocol type is unresolved, like one to a variable. A bare or `self` call to a protocol's method goes to the caller's own type, and isn't followed into the protocol's extension.
- **Some methods aren't followed.** These are a superclass's, those in an extension written with the module's name (`extension MyApp.Shop.Order`), and those of a type called by a nested typealias's name.
- **Entry point must exist.** If no functions match `Type.method` in the parsed sources, `SequenceScript.empty` is returned and the diagram is blank.
- **Depth applies per unique caller.** Each `Type.method` pair is visited at most once, regardless of depth.

---

### Dependency Graphs

Dependency graphs visualize how types or modules depend on one another. The `deps` subcommand produces one of two graph kinds depending on the mode flag:

- **Types mode** (default): edges represent inheritance (`inherits`) and protocol conformance (`conforms`). A nested type is drawn with the types around it, as `Outer.Inner`. A supertype's generic arguments are left out, so `Box<Int>` is `Box`.
- **Modules mode** (`--modules`): edges represent import statements (`imports`), with the source module name derived from the parent directory of each source file.

PlantUML, Mermaid, Nomnoml and SVG output are supported; this section describes the first three.

#### PlantUML dependency graph format

**Script structure:**

```
@startuml
Dog --> Animal : inherits
Report --> Printable : conforms
App --> Foundation : imports

note as CyclicDependencies
  Cyclic nodes: ModA, ModB
end note
@enduml
```

- Each edge is rendered as `From --> To : kind`, where `kind` is one of `inherits`, `conforms`, or `imports`.
- Cyclic nodes are detected via DFS and listed together in a `note as CyclicDependencies` block at the end of the script. The note is omitted when no cycles are detected.
- Browser output uses the same ZLIB deflate + custom base64 encoding as class and sequence diagrams, opened at planttext.com.

#### Mermaid dependency graph format

**Script structure:**

```
graph TD
    Animal["Animal"]
    Dog["Dog"]
    Printable["Printable"]
    Report["Report"]

    Dog --> Animal
    Report --> Printable

    style ModA fill:#ffcccc,stroke:#cc0000
    style ModB fill:#ffcccc,stroke:#cc0000
```

- Header is `graph TD`.
- Each unique node is declared as `SafeId["DisplayName"]`, with nodes sorted alphabetically.
- Edges are rendered as `FromId --> ToId` with no label (Mermaid flowchart graphs do not support per-edge labels in the same way PlantUML does).
- Cyclic nodes receive a `style SafeId fill:#ffcccc,stroke:#cc0000` line (red fill and border). Style lines are omitted when no cycles are detected.
- Node IDs are sanitized: spaces, dots, angle brackets, and hyphens are replaced with underscores to produce valid Mermaid identifiers.
- Browser output uses the same base64 JSON encoding as Mermaid class and sequence diagrams, opened at mermaid.live.

#### Nomnoml dependency graph format

**Script structure:**

```
#direction: down
#fontSize: 12
#spacing: 60
#edges: rounded

// Cyclic nodes: ModA, ModB
#.warning: fill=#ffcccc stroke=#cc0000
[<warning> ModA]
[<warning> ModB]

[App] --> [ModA]
[ModB] --> [ModA]
[ModA] --> [ModB]
```

- Each edge is rendered as `[From] arrow [To]`, with no label. The arrow is `-:>` for `inherits`, `--:>` for `conforms` and `-->` for `imports`.
- With `--package`, a node with a stereotype is written with it on every line, as `[Shape «Geometry»]` or `[Core «library»]`. nomnoml names a node by its text, so every line must spell a node the same way.
- When cycles are detected, the `#.warning` style is declared once, and each cyclic node is declared as a `[<warning> …]` box before the edges. nomnoml keeps the first box of each name, so the edges draw those red boxes. The `// Cyclic nodes:` comment lists the raw names. None of these lines is written when no cycles are detected.

---

## Element Kinds

SwiftUMLBridge recognizes these Swift declaration kinds:

| Kind | SourceKit Raw Value | Notes |
|---|---|---|
| `class` | `source.lang.swift.decl.class` | |
| `struct` | `source.lang.swift.decl.struct` | |
| `enum` | `source.lang.swift.decl.enum` | |
| `protocol` | `source.lang.swift.decl.protocol` | |
| `extension` | `source.lang.swift.decl.extension` | |
| `extensionClass` | `source.lang.swift.decl.extension.class` | |
| `extensionEnum` | `source.lang.swift.decl.extension.enum` | |
| `extensionProtocol` | `source.lang.swift.decl.extension.protocol` | |
| `extensionStruct` | `source.lang.swift.decl.extension.struct` | |
| `typealias` | `source.lang.swift.decl.typealias` | |
| `associatedtype` | `source.lang.swift.decl.associatedtype` | |
| `actor` | `source.lang.swift.decl.actor` | |
| `macro` | `source.lang.swift.decl.macro` | PlantUML: `note` block; Mermaid: `%% macro:` comment |
| `varInstance` | `source.lang.swift.decl.var.instance` | |
| `varStatic` | `source.lang.swift.decl.var.static` | |
| `varClass` | `source.lang.swift.decl.var.class` | |
| `functionMethodInstance` | `source.lang.swift.decl.function.method.instance` | |
| `functionMethodStatic` | `source.lang.swift.decl.function.method.static` | |
| `functionConstructor` | `source.lang.swift.decl.function.constructor` | |
| `enumcase` | `source.lang.swift.decl.enumcase` | Container for enum elements |
| `enumelement` | `source.lang.swift.decl.enumelement` | Individual case shown by name |

All other kinds are silently skipped during diagram generation.

**Diagram-renderable kinds:** `class`, `struct`, `enum`, `protocol`, `extension` (all variants), `actor`, `macro`.

---

## Access Levels

Access level values used in `havingAccessLevel` and `showMembersWithAccessLevel`:

| Value | Swift keyword | Indicator |
|---|---|---|
| `open` | `open` | `+` |
| `public` | `public` | `+` |
| `package` | `package` | `~` |
| `internal` | `internal` (default) | `~` |
| `fileprivate` | `fileprivate` | `-` |
| `private` | `private` | `-` |

Each member is prefixed with its indicator by default; `showMemberAccessLevelAttribute: false` removes them. The same `+`/`~`/`-` symbols are used in PlantUML, Mermaid, Nomnoml and SVG output.

**Default access level filter:** Every level except `fileprivate` is included by default, for types and members alike. List `fileprivate` explicitly to draw it. To show only public API:

```yaml
elements:
  havingAccessLevel:
    - public
    - open
```

---

## Relationship Arrows

Arrow notation used in generated class diagrams. Both PlantUML and Mermaid use the same arrow strings for inheritance, conformance, and extension connections.

| Arrow | Syntax | Meaning |
|---|---|---|
| Inheritance | `Parent <\|-- Child` | `class Dog: Animal` |
| Realization (conformance) | `Protocol <\|.. Type` | `protocol Pet {}` and `struct Dog: Pet` |
| Extension dependency | `Type <.. Extension` | Extension on a named type |
| Composition (nested) | `Outer +-- Inner` | Nested type declaration **(not drawn in Mermaid)** |
| Generic link | `A -- B` | An enum's raw type, or a supertype of an enum or actor that the sources do not declare: `enum Suit: String` |

An extension's edge goes to the type its name means where the extension is written: `extension Outer.Inner` to the nested type, and, of two types named `Foo`, the one in the extension's file or module, and with `--package` the one the file imports. Without `--package` no file has a module. A name in a `Sources`, `Source`, `src` or `srcs` folder never means a type outside that folder that is in a package's `Tests` folder, unless the file imports `XCTest` or `Testing`, as a test runner does, or a module named for a folder the type is in, as `Tests/Support` for `import Support`. A folder named for a common Apple module, such as `SwiftUI` or `Foundation`, does not count. `Tests` is a package's when a file was read from one of those source folders beside it. Of the same-named types left in other files the name means the one whose file shares the most leading directories with the writer's, compared whole, and when they share equally, outside the writer's own directory, one in a target the file imports whole that other targets can see, `public`, `open` or `package`, or `internal` with `@testable import`, then a protocol before any other type, a typealias after every type, and otherwise the first read. The target is a guess from SwiftPM's layout: the directory right after the last `Sources`, `Source`, `src`, `srcs`, `Tests` or `Plugins` in the path, as spelled, composed or decomposed, or as Swift names a target so spelled (`my-lib` for `import my_lib`). So with `import ModB`, of `Sources/ModA/Base.swift` and `Sources/ModB/Base.swift` the name means ModB's in either read order. A tie still goes by read order when any candidate equally near has no such directory past those it shares with the writer, as for folders of one target, such as `Sources/ModZ/Foundation` beside the writer's `Sources/ModZ/Views`, or folders outside that layout, such as an Xcode project's `Shared/`; when some of their targets come right after a `Sources` the writer shares and others after a deeper one, as for `src/Shared` beside the writer's `src/iOS` and a package's `src/Packages/ModB/Sources/ModB`; when the imported target's type is internal and the file imports it without `@testable`; and when a scoped import, such as `import class ModB.Base`, names one of the targets. Imports of Apple's SDKs and the toolchain, such as `Foundation`, `UIKit` and `SwiftUI`, never count, as a folder of that name under `Source/` is likelier grouping. Xcode folders right under `Sources/` with none deeper, such as `Sources/Models` beside the writer's `Sources/Views`, are still read as targets. Among same-named members that extensions add, a dotted name such as `Foo.X` keeps those of the `Foo` it starts at where the writer stands, and a `public` member of that `Foo`'s body, or a `public` one an extension in `Foo`'s own file adds outside any `#if`, when no other type is named `Foo`, comes before an extension's in another directory, since a file that sees both does not compile. A body member marked `@_spi` comes first only for a file that imports something with `@_spi(...)`, and an extension's never does. That is a guess at the module from where the files are: an extension's member in a sibling directory can still come before one the file imports from another file beside `Foo`'s. An extension written through a typealias is an extension of the aliased type: after `typealias Alias = Real`, `extension Alias` gets the edge `Real <.. Alias`, and `--merge-extensions` merges it into `Real`. An alias ranks with the types of its name, so a module's own `typealias Inner = Outer.Inner` shadows an imported `Inner`, and a `fileprivate` alias names its type only in its own file. An extension of a type the diagram hides or does not declare gets no edge. A name may start with a module: with `--package`, in ModB, `extension ModA.Foo` extends ModA's `Foo`, `extension ModA.Foo.Inner` its nested type, and `my_lib.Foo` a type in the target `my-lib`, which Swift names `my_lib`. As in Swift, the file must import the module or be in it, and a type named like the module comes first when the file can see it, in its own module or one it imports: `Networking.Request` is a `Request` nested in `enum Networking` when there is one. A module re-exported with `@_exported import` counts as imported, but a type the diagram does not declare, such as Foundation's `Calendar`, does not keep a target named `Calendar` from being read as a module. Of same-named types of different targets, a name means one of the file's own target or of a target the file imports, a scoped import such as `import class ModB.Base` shadowing a whole one, a target's own type shadowing a same-named one of a target it re-exports with `@_exported import`, unless it is marked `@_spi` and the file imports nothing with `@_spi`, or sits under an `#if`, and an available type shadowing another target's marked unavailable, as a stub `@available(*, unavailable, renamed:)` left by a rename is, on every platform or one alone, or through `obsoleted:`. A dotted name such as `Foo.V` means a member of the `Foo` it starts at, through a typealias too: one its body declares, or one another target's extension adds once any file of the writer's target imports that target. After `typealias Foo = ModA.Bar`, `Foo.V` is `Bar.V`, never the writer file's own `Bar.V` nor another target's, and with nested types hidden it is written `Bar.V`. Without `--package` the alias is followed too: after `typealias Q = Other`, at file scope or in a type around the writer, `Q.Foo` is a member of the very `Other` the alias names, even beside other types named `Other`, and never another target's `Q.Foo`. Where that type has no member of the name, as for one a superclass declares, the edge ends on a type of the name as written that the file can reach, or on no box. Without `--package`, a class diagram takes the folder right after `Sources`, `Source`, `src`, `srcs`, `Tests` or `Plugins` for the file's module, as Swift names a target so spelled, when a `Package.swift` sits beside that `Sources`. So where `ModA.Foo` means nothing else, it means the `Foo` in `Sources/ModA`, when the file imports ModA or is in it and can see that `Foo`: `public`, `open` or `package`, or `internal` from ModA itself or with `@testable import ModA`. A folder is no module when it is named for a common Apple module, such as `Foundation`, when one of its files imports the whole module of that name, or when a Swift file sits right in `Sources`. Only where an edge ends is read this way, and of typealiases only one that the file's own target declares as `ModA.Foo` itself, where a name outside any type uses it. These still need `--package`: a target whose folder has another name, a module that is only re-exported to the file, any other typealias of or in ModA, one of a composition such as `ModA.P & ModA.Q`, `ModA.Foo` where a type anywhere in the files read is named `ModA` too, or is nested so named when it is written inside a type, `ModA.Foo.Item` for a type that `Foo` inherits or that another target adds in `extension Foo`, `Foo.Item` for one added in `extension ModA.Foo`, a `Foo` that the diagram hides, `--merge-extensions` merging that extension into `Foo` (it keeps its own box, with an edge to `Foo`), and `deps --types`, which keeps `ModA.Foo` as written. A qualifier that names no target, such as `Swift` in `extension Swift.String`, is kept as part of the name. When the diagram hides a type but draws its extensions, an edge to the type ends on one of them: under `--merge-extensions` the box they merged into, which is the first that names the type without a module; drawn apart, the first spelled as the edge spells the type, else as the type's own name, else through its module, else through a typealias. A name written inside `extension ModA.Foo` is looked for among `Foo`'s members first, in every format. PlantUML, Mermaid and Nomnoml end a supertype edge on the box of the type the name means, as SVG does, even when another box has the name: `struct S: ModA.Q` ends on ModA's `Q`, and, after Lib's `typealias StoreType = Store`, `struct Cache: StoreType` ends on Lib's `Store`, not on App's own `Store` drawn first. Where SVG finds no box to end the edge on, they leave it out when a drawn box has the name, and otherwise write it to a node of its own, as for `Codable`. Sequence and activity diagrams, supertype edges in every format, and `deps --types` follow typealiases the same way: after `typealias Q = Proto`, `struct S: Q` is drawn exactly as `struct S: Proto` is.

A supertype edge goes to the type its name means where the type's clause is written, as Swift reads it: first a member of each type around the declaration, innermost first, then the file, then the module or, without `--package`, the nearest directory. In `enum Outer { class Base {}; class Near: Base {} }`, `Near`'s edge ends on `Outer.Base`, even beside a top-level `class Base`. A type in `extension Outer.Box` sees `Box`'s members, but not `Outer`'s. An extension's own clause, `extension Outer.Near: Shape`, is read at file scope, so there `Shape` is the top-level one. The superclass of an enclosing class is not looked in.

A type outside the diagram has no box of its own, so an edge to it ends on a drawn extension of that type, and a typealias means what it means to the file that writes it. With `typealias Base = NSException` and `extension Base` in ModA, and `typealias Base = NSObject` and `extension Base` in ModB, each target's extension gets its own box, and ModB's `class U: Base` ends on ModB's. With no extension of `NSObject` drawn, the edge is written to `NSObject`, as a node of its own. A dotted name through such an alias is followed the same way, with or without `--package`: with `typealias Base = First` and `extension Base.Inner` in ModA, and `typealias Base = Second` and `extension Base.Inner` in ModB, ModB's `struct U: Base.Inner` ends on ModB's box, and `--merge-extensions` keeps the two apart. With no `Base.Inner` extension in ModB, the edge is written to `Second.Inner`. Inside an extension of a type outside the diagram, as `extension Host`, where `Base` may be Host's own member, the name is read as written, with or without `--package`, unless the project itself declares `Base` there, as a `typealias Base = First` in its own `extension Host`. Read as written, a name that is a drawn box's name, as `Array.V` beside `extension [Int] { class V {} }`, leaves the edge out. Without `--package` it is also read as written when it comes to a member the project itself declares, as `extension Second { protocol Inner {} }` does. Without `--package`, nothing says which directories a file sees, so an alias of the same name in another directory, such as a `typealias Second = First` beside ModA's files, may be followed instead, and the edge can end on that directory's `extension First.Inner`, as it does for a whole alias.

Nomnoml writes the same edges child first, with its own arrows: `[Child] -:> [Parent]`, `[Type] --:> [Protocol]`, `[Extension] --> [Type]` and `[Outer] +- [Outer.Inner]`. An enum's or actor's supertypes use `-`, as in `[Suit] - [String]`. nomnoml reads a label only beside the arrow, so that is where it goes: `[Dog] -:> inherits [Animal]`. Each node is declared under the id its edges use, with the type's header as its title, as in `[<extension id=Dog0> Dog|~bark()]`.

A conformance is labelled and styled as realization only when the sources declare the protocol, whether the diagram draws it or hides it: an edge to a hidden protocol, ending on its stand-in or on its name, is a conformance too. Where the diagram cannot tell what the name means, the edge is labelled and styled as inheritance, unless it ends on a protocol's own box. When a file sees a bare name in more than one target, as when the sources are read without `--package`, and they declare it as different kinds, the diagram cannot tell which one is meant. With `elements.showNestedTypes: false`, nested types are not looked up at all. And outside package mode, a module-qualified name, such as `MyModule.P`, is followed only by the folder of its target, as described above for `ModA.Foo`. A typealias is followed to its type, and one of a composition to each part: after `typealias PR = P & R`, `struct S: PR` has an arrow to `P` and one to `R`. Excluding `PR` hides both. A type named through such a typealias, as `PR.Inner`, is not followed. A conformance to one the sources do not declare, such as `Codable`, is labelled and styled as inheritance: `struct User: Codable` gives `Codable <|-- User : inherits`. SVG class diagrams honour `relationships.inheritance.exclude` and `relationships.realize.exclude`, but not relationship labels, styles or `dependency.exclude`.

Each declaration draws its supertype edges from its own box, with its own kind's arrow: `<|--` from a class or struct, `<|..` from a protocol, `<..` from an extension and `--` from an enum or actor. A supertype the sources declare as a protocol takes `<|..` from any of them. So `struct User {}` with `extension User: Codable {}` gives `Codable <.. User0 : inherits`, from the extension's box, and when two `#if` branches each declare `class PlatformView`, each box draws its own superclass. Nomnoml's arrows for the same are `-:>`, `--:>`, `-->` and `-`.

A type also draws the conformances its macro adds, unless its clause already names them: `@Observable` adds `Observable`, and SwiftData's `@Model` adds `Observable` and `PersistentModel`. So `@Model final class Item {}` gives `Observable <|-- Item : inherits` and `PersistentModel <|-- Item : inherits`, in PlantUML, Mermaid and Nomnoml but not SVG. Each macro may be written with its module, as `@Observation.Observable` or `@SwiftData.Model`; a macro of the same name from another module adds nothing. The conformance is the framework's protocol, as the macro's expansion writes it, `Observation.Observable`, so it never ends on a target's own `protocol Observable`. The macro's name, as written, is also the type's stereotype, such as `<<SwiftData.Model>>`.

For sequence diagram arrows, see [Sequence Diagrams](#sequence-diagrams).

---

## RelationshipStyle Properties

Each of `relationships.inheritance`, `relationships.realize`, and `relationships.dependency` accepts an optional `style` block. Style properties apply to PlantUML output only and are ignored when `format: mermaid`.

### lineStyle

Controls the line stroke:

| Value | Appearance |
|---|---|
| `plain` | Solid line (default) |
| `bold` | Thicker solid line |
| `dashed` | Dashed line |
| `dotted` | Dotted line |
| `hidden` | Line is invisible (layout only) |

### lineColor and textColor

One of the HTML colour names under [Colors](#colors), in any case: `RoyalBlue`, `royalBlue` and `royalblue` are the same colour. A hex value such as `#4169E1` is not accepted. Common values:

| Color Name | Hex |
|---|---|
| `Black` | `#000000` |
| `White` | `#FFFFFF` |
| `Red` | `#FF0000` |
| `Green` | `#008000` |
| `Blue` | `#0000FF` |
| `DarkGray` | `#A9A9A9` |
| `DarkGreen` | `#006400` |
| `DarkViolet` | `#9400D3` |
| `RoyalBlue` | `#4169E1` |
| `AliceBlue` | `#F0F8FF` |
| `AntiqueWhite` | `#FAEBD7` |

See the [Colors](#colors) section for a broader list.

**Example style block:**

```yaml
relationships:
  inheritance:
    style:
      lineStyle: dashed
      lineColor: RoyalBlue
      textColor: RoyalBlue
```

This emits: `#line:royalBlue;line.dashed;text:royalBlue` inline on the PlantUML relationship arrow. The tool always writes a colour by its own name, `royalBlue`, however the file spells it.

---

## Themes

Set a PlantUML built-in theme with the `theme` key. A built-in theme's camelCase name is converted to PlantUML's kebab-case (e.g., `carbonGray` → `carbon-gray`); it must be written exactly so, as `CarbonGray` is not converted. Any other value is written after `!theme` as it is. This setting is ignored when `format: mermaid`.

**Preferred themes (tested):**

| Config Value | PlantUML Theme |
|---|---|
| `default` | Default light theme |
| `minty` | Light pastel |
| `hacker` | Dark green on black |
| `materia` | Material Design light |
| `cyborg` | Dark with blue accents |
| `sketchy` | Hand-drawn look |
| `sketchyOutline` | `sketchy-outline` |
| `carbonGray` | `carbon-gray` |
| `reddressDarkblue` | Dark blue header style |
| `reddressDarkorange` | Dark orange header style |
| `reddressDarkred` | Dark red header style |
| `reddressDarkgreen` | Dark green header style |
| `reddressLightblue` | Light blue header style |
| `spacelab` | Bootstrap-inspired |
| `amiga` | Retro Amiga palette |
| `cerulean` | Blue-gray |
| `superhero` | Dark with purple accents |

**Using a custom or remotely hosted theme:**

```yaml
theme: "hacker from https://example.com/themes"
```

The value is written after `!theme` as it is, so anything PlantUML's `!theme` directive takes works here, including a `from` clause for a theme hosted elsewhere.

---

## Colors

A colour value in the config file is one of the HTML colour names, in any case: `Firebrick`, `fireBrick` and `FIREBRICK` are all read. A representative set:

### Reds
`Red`, `DarkRed`, `Crimson`, `Firebrick`, `IndianRed`, `LightCoral`, `Salmon`, `Tomato`, `OrangeRed`

### Oranges
`Orange`, `DarkOrange`, `Coral`, `SandyBrown`, `Peru`, `Chocolate`, `Sienna`, `SaddleBrown`

### Yellows
`Yellow`, `Gold`, `Goldenrod`, `DarkGoldenrod`, `PaleGoldenrod`, `Khaki`, `DarkKhaki`

### Greens
`Green`, `DarkGreen`, `LimeGreen`, `Lime`, `ForestGreen`, `SeaGreen`, `MediumSeaGreen`, `SpringGreen`, `YellowGreen`, `OliveDrab`, `Olive`, `DarkOliveGreen`

### Blues
`Blue`, `DarkBlue`, `MediumBlue`, `Navy`, `RoyalBlue`, `CornflowerBlue`, `SteelBlue`, `DodgerBlue`, `DeepSkyBlue`, `SkyBlue`, `LightSkyBlue`, `LightBlue`, `AliceBlue`, `CadetBlue`

### Purples/Violets
`Purple`, `DarkViolet`, `DarkMagenta`, `Magenta`, `Violet`, `Orchid`, `MediumOrchid`, `MediumPurple`, `BlueViolet`, `Indigo`, `SlateBlue`, `MediumSlateBlue`

### Grays
`Black`, `DarkGray`, `Gray`, `DimGray`, `LightGray`, `Silver`, `Gainsboro`, `WhiteSmoke`, `White`

### Whites/Neutrals
`AntiqueWhite`, `Beige`, `Bisque`, `BlanchedAlmond`, `Cornsilk`, `FloralWhite`, `Ivory`, `Linen`, `MintCream`, `MistyRose`, `OldLace`, `Seashell`, `Snow`

> **Complete list:** See the [PlantUML color reference](https://plantuml.com/color) for the full set of recognized names.

---

## Output Destinations

Controlled by the `--output` CLI flag, on every subcommand.

| Value | PlantUML behavior | Mermaid behavior |
|---|---|---|
| `browser` | Opens interactive planttext.com editor, unless the diagram is [too big](#diagrams-too-big-for-planttextcom) | Opens Mermaid Live editor (`mermaid.live`) |
| `browserImageOnly` | Opens a PNG render at planttext.com, with the same limit | Same as `browser` for Mermaid |
| `consoleOnly` | Prints raw PlantUML to stdout | Prints raw Mermaid to stdout |

Nomnoml output opens at nomnoml.com for both browser values, and `consoleOnly` prints the Nomnoml text. SVG output is written to `diagram.svg` in the temporary directory and opened for both browser values, and `consoleOnly` prints the SVG document. See [Formats by Subcommand](#formats-by-subcommand) for which subcommands produce each.

**PlantUML encoding:** ZLIB deflate followed by PlantUML's custom base64 alphabet (`0-9A-Za-z-_=`).

**Mermaid encoding:** The script text and a theme config object are JSON-encoded and then base64-encoded, per the Mermaid Live URL format.

---

## Glob Pattern Syntax

Used in `files.include`, `files.exclude`, `elements.exclude`, and `relationships.*.exclude`.

| Pattern | Matches |
|---|---|
| `*` | Any sequence of characters (not path separators in single `*`) |
| `**` | Any sequence including path separators (recursive) |
| `?` | Any single character |
| `{a,b}` | Either `a` or `b` (brace expansion): the entry stands for one entry per option, so `Sources/{App,Core}/*.swift` means `Sources/App/*.swift` and `Sources/Core/*.swift`. Options can hold wildcards and further groups. In `files.include` and `files.exclude` only: elsewhere `{` and `}` match themselves |
| Plain string | In `files.include` and `files.exclude`: the file or directory it names, taken from the working directory, and everything inside it. `Sources/App` does not reach `Sources/AppKit/` or `Sources/AppDelegate.swift`. Elsewhere: exactly that name |

**Examples:**

```yaml
files:
  include:
    - "Sources/**/*.swift"          # all .swift under Sources/
    - "Sources/App/**"              # everything under Sources/App/

  exclude:
    - "**/Generated/**"             # any Generated/ directory at any depth
    - "Tests/**/Mock*.swift"        # files starting with Mock in any Tests/ subdir
    - "**/{Mock*,*Stub}.swift"      # files starting with Mock or ending in Stub, anywhere
    - "**/__Snapshots__/**"         # snapshot test directories

elements:
  exclude:
    - "NS*"                         # any type starting with NS
    - "UI*"                         # any type starting with UI
    - "Generated*"                  # generated types

relationships:
  inheritance:
    exclude:
      - "Codable"                   # exact match
      - "NS*"                       # wildcard match
  realize:
    exclude:
      - "Sendable"                  # pooled with inheritance.exclude
  dependency:
    exclude:
      - "Generated*"                # extension edges to these types
```

**`elements.exclude` patterns match against type names (not file paths).** `files.include` and `files.exclude` patterns match against file paths: a relative pattern is taken from the working directory, whose own path is matched as written even when it contains `*`, `?` or `[`; an absolute or `~` one as written. Symlinks, `.` and `..` in a pattern's directories, up to its first wildcard, are resolved before matching.

---

## Framework API

SwiftUMLBridge is also usable as a Swift Package library (`SwiftUMLBridgeFramework`). Add it to your `Package.swift`:

```swift
.package(path: "../SwiftUMLBridge"),

// In your target:
.product(name: "SwiftUMLBridgeFramework", package: "SwiftUMLBridge"),
```

---

### ClassDiagramGenerator

```swift
public struct ClassDiagramGenerator
```

Top-level orchestrator for class diagrams. Stateless — all state accumulates in `DiagramScript` and `DiagramContext`.

**Methods:**

```swift
// Generate from file paths (async, with presenter)
func generate(
    for paths: [String],
    with configuration: Configuration,
    presentedBy presenter: any DiagramPresenting,
    sdkPath: String?
) async

// Generate from source string (useful for testing / in-memory use, async)
func generate(
    from content: String,
    with configuration: Configuration,
    presentedBy presenter: any DiagramPresenting
) async

// Generate a DiagramScript synchronously from file paths (for GUI integration)
func generateScript(
    for paths: [String],
    with configuration: Configuration,
    sdkPath: String?
) -> DiagramScript

// Module-aware diagram driven by a parsed SPM package. Each type is tagged
// with its owning target and rendered with an additional module stereotype.
func generateScript(
    forPackage description: SPMPackageDescription,
    packageRoot: URL,
    with configuration: Configuration,
    sdkPath: String?
) -> DiagramScript

// Lightweight type analysis without rendering — used by the Studio app's
// Project Dashboard, InsightEngine, and SuggestionEngine.
func analyzeTypes(
    for paths: [String],
    sdkPath: String?
) -> [TypeInfo]
```

**Example (CLI/async):**

```swift
import SwiftUMLBridgeFramework

let generator = ClassDiagramGenerator()
var config = Configuration.default
config.format = .mermaid
let presenter = ConsolePresenter()

await generator.generate(
    for: ["Sources/"],
    with: config,
    presentedBy: presenter,
    sdkPath: nil
)
```

**Example (GUI/synchronous):**

```swift
let script = ClassDiagramGenerator().generateScript(
    for: ["/path/to/Sources"],
    with: Configuration(format: .mermaid)
)
print(script.text)
```

---

### SequenceDiagramGenerator

```swift
public struct SequenceDiagramGenerator
```

Generates sequence diagrams by walking Swift source files with SwiftSyntax, building a call graph, and rendering a `SequenceScript`.

**Methods:**

```swift
// Generate a SequenceScript synchronously
func generateScript(
    for paths: [String],
    entryType: String,
    entryMethod: String,
    depth: Int = 3,
    with configuration: Configuration = .default
) -> SequenceScript
```

**Example:**

```swift
import SwiftUMLBridgeFramework

var config = Configuration.default
config.format = .mermaid

let script = SequenceDiagramGenerator().generateScript(
    for: ["Sources/"],
    entryType: "AuthService",
    entryMethod: "login",
    depth: 4,
    with: config
)
print(script.text)
```

When no matching entry point is found, returns `SequenceScript.empty` (blank diagram text).

---

### DependencyGraphGenerator

```swift
public struct DependencyGraphGenerator
```

Top-level orchestrator for dependency graphs. Stateless — produces a `DepsScript` from source paths and a mode.

**Methods:**

```swift
public init()

public func generateScript(
    for paths: [String],
    mode: DepsMode,
    with configuration: Configuration = .default
) -> DepsScript
```

**Types mode behavior:** Uses `FileCollector` and `SyntaxStructure.create()` to parse Swift declarations. Applies `configuration.elements.havingAccessLevel` and `configuration.elements.exclude` filters. Class elements produce `.inherits` edges; struct, enum, actor, and protocol elements produce `.conforms` edges. Compound conformance annotations such as `A & B` are split into individual edges.

**Modules mode behavior:** Reads each file as a plain string and runs `ImportExtractor`. The source module name is the last path component of the file's parent directory. An import edge is dropped when either module matches `configuration.elements.exclude`; the access-level filter does not apply in modules mode.

**Example:**

```swift
import SwiftUMLBridgeFramework

var config = Configuration.default
config.format = .mermaid

let script = DependencyGraphGenerator().generateScript(
    for: ["Sources/"],
    mode: .types,
    with: config
)
print(script.text)
```

---

### ERDiagramGenerator

```swift
public struct ERDiagramGenerator
```

Generates Entity-Relationship diagrams from Swift sources and/or Core Data `.xcdatamodeld` bundles. Mixed inputs are merged into a single `ERModel` so a project that combines stacks renders as one diagram.

**Methods:**

```swift
public init()

public func generateScript(
    for paths: [String],
    with configuration: Configuration = .default
) -> ERScript
```

**Path routing:**

- Paths ending in `.xcdatamodeld` are dispatched to the Core Data extractor (XML inside the bundle, with the active version chosen via `.xccurrentversion`).
- All other paths are walked by `FileCollector` and parsed twice: by `ERModelExtractor` (SwiftData `@Model`), which reads them together, as a relationship can be to a model in another file, and by `PersistenceSchemaExtractor` (GRDB / SQLite.swift), file by file. The two extractors look for mutually-exclusive signals so a file is only ever an entity in one of them.

When no entities are produced from any source, returns `ERScript.empty`.

**Example:**

```swift
import SwiftUMLBridgeFramework

let script = ERDiagramGenerator().generateScript(
    for: ["Sources/Models/", "Resources/MyApp.xcdatamodeld"],
    with: Configuration(format: .mermaid)
)
print(script.text)
```

---

### ComponentExtractor

```swift
public enum ComponentExtractor
```

Builds a `ComponentModel` from a parsed `SPMPackageDescription`. Each non-test target becomes one `Component`; public Swift types in the target become its provided interfaces; `target_dependencies` become directed edges. Test targets are excluded by default.

**Methods:**

```swift
public static func extract(
    package description: SPMPackageDescription,
    packageRoot: URL,
    analyzer: ClassDiagramGenerator = ClassDiagramGenerator(),
    includeTestTargets: Bool = false
) -> ComponentModel
```

`analyzer` is injected so callers can substitute a stub during testing. Public-type discovery uses `ClassDiagramGenerator.analyzeTypes(for:)` over the absolute paths of each target's source files; only types with access level `public` or `open` are listed as provided interfaces.

**Example:**

```swift
import SwiftUMLBridgeFramework

let packageRoot = URL(fileURLWithPath: "/path/to/MyPackage")
let description = try SPMPackageReader.describe(at: packageRoot)
let model = ComponentExtractor.extract(package: description, packageRoot: packageRoot)
let script = ComponentScript(model: model)
print(script.text)
```

---

### DepsMode

```swift
public enum DepsMode: String, CaseIterable, Sendable
```

Controls whether `DependencyGraphGenerator` builds a type-level or module-level graph.

| Case | Raw value | Description |
|---|---|---|
| `.types` | `"Types"` | Type-level graph: inheritance and conformance edges derived from Swift declarations. |
| `.modules` | `"Modules"` | Module-level graph: import edges derived from `import` statements in each file. |

Pass to `DependencyGraphGenerator.generateScript(for:mode:with:)` or select via the `--modules` / `--types` CLI flags.

---

### DiagramFormat

```swift
public enum DiagramFormat: String, Codable, Sendable, CaseIterable
```

The diagram language for generated output. Used across every diagram type.

| Case | Raw value | Description |
|---|---|---|
| `.plantuml` | `"plantuml"` | PlantUML syntax (default) |
| `.mermaid` | `"mermaid"` | Mermaid.js syntax |
| `.nomnoml` | `"nomnoml"` | Nomnoml syntax. Native for class diagrams and dependency graphs; other diagram types fall back to Mermaid. |
| `.svg` | `"svg"` | A standalone SVG document laid out by the framework's native renderer, which also fills the script's layout property for Studio's `Canvas` views. Native for class, sequence, activity, dependency, and component diagrams; state and ER diagrams fall back to Mermaid text. |

The CLI's `--format` flag accepts all four values on every subcommand. [Formats by Subcommand](#formats-by-subcommand) lists what each subcommand produces for `nomnoml` and `svg`. In the Studio app the same cases appear in the Format picker: Nomnoml renders inside the in-app WebView, and SVG output feeds the native Canvas renderer.

Set on `Configuration.format` programmatically, with the `format` key in `.swiftumlbridge.yml`, or with the `--format` CLI flag.

---

### Configuration

```swift
public struct Configuration: Codable, Sendable
```

The complete configuration object.

| Property | Type | Default |
|---|---|---|
| `files` | `FileOptions` | Empty include/exclude |
| `elements` | `ElementOptions` | Every access level but `fileprivate`, generics on, nested types on, all extensions |
| `hideShowCommands` | `[String]?` | `["hide empty members"]` |
| `skinparamCommands` | `[String]?` | `["skinparam shadowing false"]` |
| `includeRemoteURL` | `String?` | `nil` |
| `theme` | `Theme?` | `nil` |
| `relationships` | `RelationshipOptions` | Default labels and styles |
| `stereotypes` | `Stereotypes` | Default spot characters and colors |
| `texts` | `PageTexts?` | `nil` |
| `format` | `DiagramFormat` | `.plantuml` |

```swift
// Built-in defaults
static let `default`: Configuration
```

**Example — Mermaid configuration:**

```swift
var config = Configuration.default
config.format = .mermaid
```

Or via the memberwise initializer:

```swift
let config = Configuration(format: .mermaid)
```

---

### ConfigurationProvider

```swift
public struct ConfigurationProvider
```

Loads a `Configuration` from YAML.

```swift
// Load config from an optional explicit path, falling back to CWD search and defaults
func getConfiguration(for path: String?) -> Configuration

// Look for .swiftumlbridge.yml in the current working directory
func readSwiftConfig() -> Configuration

// Decode a specific YAML file
func decodeYml(config: URL) -> Configuration?

// Load a specific YAML file, or say why it cannot be used
public func loadConfiguration(at url: URL) throws -> Configuration

// Default file name and path
var defaultYmlPath: URL     // <CWD>/.swiftumlbridge.yml
var defaultConfig: Configuration
```

`getConfiguration(for:)` never throws. A named file that cannot be used falls back to `.swiftumlbridge.yml` in the current directory, and that to `Configuration.default`. `loadConfiguration(at:)` throws a `ConfigurationLoadError` instead, whose `path` and `reason` say which file and which key, and treats a file with no settings in it as `Configuration.default`. The CLI loads its config with it.

---

### FileCollector

```swift
public struct FileCollector
```

Enumerates `.swift` files from paths. Respects `FileOptions` include/exclude globs. Skips hidden files and `.build/` directories.

```swift
// Collect files from paths relative to a directory, applying FileOptions
func getFiles(for paths: [String], in directory: String, honoring fileOptions: FileOptions?) -> [URL]

// Collect files from paths relative to a directory (no filter)
func getFiles(for paths: [String], in directory: String) -> [URL]

// Recursively collect all .swift files under a URL
func getFiles(for url: URL) -> [URL]

// The paths, as written, that name no file or directory
func missingPaths(among paths: [String], in directory: String) -> [String]
```

---

### DiagramOutputting

```swift
public protocol DiagramOutputting: Sendable
```

The shared protocol for all diagram output types. `DiagramScript` (class diagrams), `SequenceScript` (sequence diagrams), and `DepsScript` (dependency graphs) all conform to this protocol. Use it when your code needs to handle any diagram type without specializing.

```swift
var text: String { get }          // The raw diagram markup
var format: DiagramFormat { get } // .plantuml or .mermaid
func encodeText() -> String       // PlantUML URL encoding (ZLIB + custom base64)
```

**Custom presenter example using the protocol:**

```swift
struct FileSaver: DiagramPresenting {
    let url: URL

    func present(script: any DiagramOutputting) async {
        try? script.text.write(to: url, atomically: true, encoding: .utf8)
    }
}
```

**Format-aware file saver:**

```swift
struct SmartFileSaver: DiagramPresenting {
    let directory: URL

    func present(script: any DiagramOutputting) async {
        let ext = script.format == .mermaid ? "mmd" : "puml"
        let file = directory.appendingPathComponent("diagram.\(ext)")
        try? script.text.write(to: file, atomically: true, encoding: .utf8)
    }
}
```

---

### DiagramScript

```swift
public struct DiagramScript: @unchecked Sendable, DiagramOutputting
```

Builds the complete class diagram text from a `[SyntaxStructure]` list and a `Configuration`.

```swift
// Build the script
init(items: [SyntaxStructure], configuration: Configuration)

// The full diagram text (PlantUML or Mermaid depending on configuration.format)
var text: String

// The diagram language
var format: DiagramFormat

// PlantUML URL-encoded form (ZLIB deflate + custom base64). Used for planttext.com URLs.
func encodeText() -> String
```

---

### SequenceScript

```swift
public struct SequenceScript: Sendable, DiagramOutputting
```

Holds a rendered sequence diagram. Produced by `SequenceDiagramGenerator`. Conforms to `DiagramOutputting` and can be passed directly to any presenter.

```swift
var text: String          // The sequence diagram markup
var format: DiagramFormat // .plantuml, .mermaid or .svg; .nomnoml falls back to .mermaid
func encodeText() -> String  // PlantUML URL encoding

// Returned when the entry point doesn't match any source, or when traversal yields nothing
static let empty: SequenceScript
```

**Participant ordering:** Participants appear in the order they are first seen in the traversal — the entry type is always listed first.

**PlantUML output sample:**

```
@startuml
title MyService.process
participant MyService
participant Database

MyService -> Database : fetchRecord()
MyService ->> Database : asyncFlush()
note right of MyService: Unresolved: completion()
@enduml
```

**Mermaid output sample:**

```
sequenceDiagram
%% title: MyService.process
participant MyService
participant Database

MyService->>Database: fetchRecord()
MyService-->>Database: asyncFlush()
Note right of MyService: Unresolved: completion()
```

---

### DepsScript

```swift
public struct DepsScript: Sendable, DiagramOutputting
```

Holds a rendered dependency graph. Produced by `DependencyGraphGenerator`. Conforms to `DiagramOutputting` and can be passed directly to any presenter.

```swift
var text: String          // The dependency graph markup
var format: DiagramFormat // .plantuml or .mermaid
func encodeText() -> String  // Same ZLIB + custom base64 encoding as DiagramScript
```

**PlantUML output sample:**

```
@startuml
Dog --> Animal : inherits
Report --> Printable : conforms

note as CyclicDependencies
  Cyclic nodes: ModA, ModB
end note
@enduml
```

**Mermaid output sample:**

```
graph TD
    Animal["Animal"]
    Dog["Dog"]
    Printable["Printable"]
    Report["Report"]

    Dog --> Animal
    Report --> Printable

    style ModA fill:#ffcccc,stroke:#cc0000
    style ModB fill:#ffcccc,stroke:#cc0000
```

---

### ERScript

```swift
public struct ERScript: Sendable, DiagramOutputting
```

Holds a rendered Entity-Relationship diagram. Produced by `ERDiagramGenerator` or constructed directly from an `ERModel`.

```swift
public let text: String
public let format: DiagramFormat
public func encodeText() -> String

public static let empty: ERScript

public init(model: ERModel, configuration: Configuration)
```

**Format routing inside `ERScript`:**

| `configuration.format` | What `ERScript` produces |
|---|---|
| `.plantuml` | PlantUML `entity` blocks with primary-key separators and `<<UK>>`/`<<transient>>` stereotypes |
| `.mermaid` | Mermaid `erDiagram` with crow's-foot connectors derived from `ERCardinality` |
| `.nomnoml` | Falls through to the Mermaid text and reports `.mermaid` (Nomnoml has no ER dialect) |
| `.svg` | Falls through to the Mermaid text and reports `.mermaid` (no native ER layout) |

**PlantUML output sample:**

```
@startuml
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
@enduml
```

**Mermaid output sample:**

```
erDiagram
    Author ||--o{ Book : books
    Author {
        UUID identifier PK
        String name
    }
    Book {
        UUID identifier PK
        String title
    }
```

---

### ComponentScript

```swift
public struct ComponentScript: Sendable, DiagramOutputting
```

Holds a rendered Component diagram. PlantUML is the primary output (standard `component` syntax with `<<library>>` / `<<executable>>` / `<<test>>` stereotypes); Mermaid falls back to a `flowchart TD` with subgraphs because Mermaid has no component-diagram dialect. `.nomnoml` produces that same Mermaid text and reports `.mermaid`, since Nomnoml has no component dialect either.

```swift
public let text: String
public let format: DiagramFormat
public func encodeText() -> String

public static let empty: ComponentScript

public init(model: ComponentModel, configuration: Configuration = .default)
```

**PlantUML output sample:**

```
@startuml
component "SwiftUMLBridgeFramework" as SwiftUMLBridgeFramework <<library>> {
  [ClassDiagramGenerator]
  [Configuration]
  [DependencyGraphGenerator]
}
component "swiftumlbridge" as swiftumlbridge <<executable>> {
}
swiftumlbridge ..> SwiftUMLBridgeFramework
@enduml
```

**Mermaid output sample:**

```
flowchart TD
    subgraph SwiftUMLBridgeFramework["SwiftUMLBridgeFramework"]
        SwiftUMLBridgeFramework_ClassDiagramGenerator["ClassDiagramGenerator"]
        SwiftUMLBridgeFramework_Configuration["Configuration"]
    end
    subgraph swiftumlbridge["swiftumlbridge"]
    end
    swiftumlbridge -.-> SwiftUMLBridgeFramework
```

---

### DiagramPresenting

```swift
public protocol DiagramPresenting: Sendable
```

Implement this protocol to create a custom output target. The `present(script:)` method accepts any `DiagramOutputting` value — `DiagramScript`, `SequenceScript`, and `DepsScript` all conform.

```swift
func present(script: any DiagramOutputting) async
```

Both `BrowserPresenter` and `ConsolePresenter` implement this protocol. `ClassDiagramGenerator` and `SequenceDiagramGenerator` both call `await presenter.present(script:)` after generating the script.

---

### BrowserPresenter

```swift
public struct BrowserPresenter: DiagramPresenting
```

Opens the diagram via `NSWorkspace`. Format-aware: routes PlantUML to planttext.com, Mermaid to mermaid.live, and Nomnoml to nomnoml.com, and writes SVG to a temporary `diagram.svg` that it opens with the app registered for `.svg` files. Works for every diagram type.

```swift
// Available render formats (PlantUML only; Mermaid always opens mermaid.live)
public enum BrowserPresentationFormat {
    case `default`    // Interactive planttext.com editor
    case png          // Direct PNG render at planttext.com
    case svg          // Direct SVG render at planttext.com
}

init(format: BrowserPresentationFormat = .default)
```

**URL patterns:**

| `script.format` | `BrowserPresentationFormat` | URL |
|---|---|---|
| `.plantuml` | `.default` | `https://www.planttext.com/?text=<encoded>` |
| `.plantuml` | `.png` | `https://www.planttext.com/api/plantuml/png/<encoded>` |
| `.plantuml` | `.svg` | `https://www.planttext.com/api/plantuml/svg/<encoded>` |
| `.mermaid` | any | `https://mermaid.live/view#base64:<base64json>` |
| `.nomnoml` | any | `https://nomnoml.com/#view/<percent-encoded>` |
| `.svg` | any | `diagram.svg` in the temporary directory, where the script text is written first |

A PlantUML address longer than `PlantTextURL.maximumLength` (8,000 characters) isn't opened: the presenter logs an error and returns. To handle that yourself, ask for the address first:

```swift
public enum PlantTextURL {
    static let maximumLength: Int
    // nil when the script isn't PlantUML
    static func url(for script: any DiagramOutputting, as format: BrowserPresentationFormat) throws(TooLong) -> URL?

    struct TooLong: Error, Equatable { let length: Int }
}
```

---

### ConsolePresenter

```swift
public struct ConsolePresenter: DiagramPresenting
```

Prints the raw diagram text to stdout with `print(script.text)`. Works for both PlantUML and Mermaid output, and for both class and sequence diagrams.

```swift
init()
```

---

### CallGraph

```swift
public struct CallGraph: Sendable
```

An in-memory graph of `CallEdge` values extracted from Swift source. Used internally by `SequenceDiagramGenerator`. Available for direct use when embedding the framework.

```swift
init(edges: [CallEdge])
var edges: [CallEdge]

// The edges reachable from the given entry point, in the order the calls run; stops at maxDepth.
func traverse(from entryType: String, entryMethod: String, maxDepth: Int) -> [CallEdge]
```

**Traversal rules:**
- Each `Type.method` pair is visited at most once (cycle protection).
- Unresolved edges (`isUnresolved == true`) are included in the result but are not expanded further.
- Traversal stops when `maxDepth` is reached.

---

### CallEdge

```swift
public struct CallEdge: Sendable, Hashable
```

A single directed call relationship extracted from a function body by `CallGraphExtractor`.

```swift
public internal(set) var callerType: String     // Type that contains the calling method
public let callerMethod: String   // Name of the calling method
public internal(set) var calleeType: String?    // Type of the callee; nil when unresolved
public internal(set) var calleeMethod: String // Name of the called method
public internal(set) var isAsync: Bool // true for a call that `await` or `async let` waits for
public internal(set) var isUnresolved: Bool // true when the callee type cannot be statically determined
```

---

### DependencyGraphModel

```swift
public struct DependencyGraphModel: Sendable
```

An in-memory model of dependency edges, with built-in cycle detection. Produced internally by `DependencyGraphGenerator` and available for direct use when embedding the framework.

```swift
public let edges: [DependencyEdge]
public init(edges: [DependencyEdge])

// Cycle detection — returns all node names involved in at least one cycle.
// Self-cycles (A → A) are detected. Nodes that merely feed into a cycle
// but are not themselves part of one are not included.
public func detectCycles() -> Set<String>
```

Cycle detection finds strongly connected components with Tarjan's algorithm. A node is included in the result set when its component has more than one node, or when it has an edge to itself. The answer does not depend on edge or start order, and the search keeps its own stack rather than recursing, so a chain or cycle of any length is safe to analyse on a small (cooperative-thread) stack.

---

### DependencyEdge

```swift
public struct DependencyEdge: Sendable, Hashable
```

A single directed dependency relationship between two named nodes.

```swift
public let from: String              // Dependent node name (the type or module that depends)
public let toNode: String            // Depended-upon node name (the parent, conformance target, or imported module)
public let kind: DependencyEdgeKind  // The nature of the dependency
```

---

### DependencyEdgeKind

```swift
public enum DependencyEdgeKind: String, Sendable, CaseIterable
```

The kind of dependency represented by a `DependencyEdge`.

| Case | Raw value | Produced by |
|---|---|---|
| `.inherits` | `"inherits"` | Class inheritance (`class Dog: Animal`) |
| `.conforms` | `"conforms"` | Protocol conformance on struct, enum, actor, or protocol |
| `.imports` | `"imports"` | An `import` statement in a source file (modules mode) |

In PlantUML output, the raw value appears as the label on each edge arrow. In Mermaid output, no label is emitted.

---

### ImportEdge

```swift
public struct ImportEdge: Sendable, Hashable
```

A single module import relationship extracted from a Swift source file. Used internally by `DependencyGraphGenerator` in modules mode.

```swift
public let sourceModule: String    // Parent directory name of the source file (derived module name)
public let importedModule: String  // Module name from the import statement
```

---

### ERModel

```swift
public struct ERModel: Sendable, Hashable
```

A whole-project ER model — the IR between extractors (SwiftData, Core Data, GRDB, SQLite.swift) and the `ERScript` emitter.

```swift
public let entities: [EREntity]
public let relationships: [ERRelationship]

public init(entities: [EREntity] = [], relationships: [ERRelationship] = [])

public var isEmpty: Bool   // True when no entities were discovered
```

---

### EREntity

```swift
public struct EREntity: Sendable, Hashable
```

One persisted type. Has a name and an ordered list of attributes.

```swift
public let name: String
public let attributes: [ERAttribute]

public init(name: String, attributes: [ERAttribute] = [])
```

---

### ERAttribute

```swift
public struct ERAttribute: Sendable, Hashable
```

A single attribute on an ER entity.

```swift
public let name: String
public let type: String
public let isOptional: Bool
public let isPrimaryKey: Bool
public let isUnique: Bool
public let isTransient: Bool

public init(
    name: String,
    type: String,
    isOptional: Bool = false,
    isPrimaryKey: Bool = false,
    isUnique: Bool = false,
    isTransient: Bool = false
)
```

The `isUnique` flag surfaces in PlantUML as a `<<UK>>` stereotype (skipped when `isPrimaryKey` is also true) and in Mermaid as a `UK` suffix. `isTransient` renders as a `<<transient>>` stereotype (PlantUML) or a `"transient"` annotation (Mermaid).

---

### ERRelationship

```swift
public struct ERRelationship: Sendable, Hashable
```

A directed relationship between two ER entities. Both endpoints carry a cardinality so the emitter can render crow's-foot connectors without re-deriving them.

```swift
public let from: String
public let toEntity: String
public let fromCardinality: ERCardinality
public let toCardinality: ERCardinality
public let label: String
public let inverseLabel: String?

public init(
    from: String,
    toEntity: String,
    fromCardinality: ERCardinality,
    toCardinality: ERCardinality,
    label: String,
    inverseLabel: String? = nil
)
```

---

### ERCardinality

```swift
public enum ERCardinality: String, Sendable, Hashable
```

The cardinality of one endpoint of an `ERRelationship`.

| Case | Raw value | Mermaid (left/right) | Meaning |
|---|---|---|---|
| `.zeroOrOne` | `"zeroOrOne"` | `\|o` / `o\|` | Optional to-one (e.g. `var author: Author?`) |
| `.exactlyOne` | `"exactlyOne"` | `\|\|` / `\|\|` | Required to-one (e.g. `var author: Author`) |
| `.zeroOrMany` | `"zeroOrMany"` | `}o` / `o{` | Optional to-many (e.g. `var books: [Book]`) |
| `.oneOrMany` | `"oneOrMany"` | `}\|` / `\|{` | Required to-many (rare in SwiftData; reserved for emitters that distinguish "must have at least one") |

---

### ComponentModel

```swift
public struct ComponentModel: Sendable, Hashable
```

The IR for a Component diagram. One `Component` per SPM target plus the directed `target_dependencies` edges between them.

```swift
public let components: [Component]
public let dependencies: [ComponentDependency]

public init(components: [Component] = [], dependencies: [ComponentDependency] = [])

public var isEmpty: Bool
```

---

### Component

```swift
public struct Component: Sendable, Hashable, Identifiable
```

One SPM target rendered as a UML component box.

```swift
public let id: String                       // == name
public let name: String
public let kind: Kind
public let providedInterfaces: [String]     // Public Swift type / protocol names

public enum Kind: String, Sendable, Hashable {
    case executable
    case library
    case test
    case other
}

public init(name: String, kind: Kind, providedInterfaces: [String] = [])
```

`providedInterfaces` lists the public Swift types declared inside the target — what callers can reach from outside. Populated by `ComponentExtractor` via `ClassDiagramGenerator.analyzeTypes`.

---

### ComponentDependency

```swift
public struct ComponentDependency: Sendable, Hashable
```

A `target_dependencies` edge between two components.

```swift
public let from: String
public let toComponent: String

public init(from: String, toComponent: String)
```

---

### SPMPackageDescription

```swift
public struct SPMPackageDescription: Sendable, Equatable
```

A parsed view of `swift package describe --type json` output. Captures the package name and the targets.

```swift
public let name: String
public let targets: [SPMTargetDescription]

public init(name: String, targets: [SPMTargetDescription])

// Build a [absoluteFilePath: moduleName] map across all non-test targets.
public func sourceFileToModuleMap(packageRoot: URL) -> [String: String]

// The package with only the source files the globs choose, which start at `directory`.
public func choosingSources(honoring fileOptions: FileOptions?, packageRoot: URL, in directory: String) -> Self
```

---

### SPMTargetDescription

```swift
public struct SPMTargetDescription: Sendable, Equatable
```

A single target inside an `SPMPackageDescription`.

```swift
public let name: String
public let kind: Kind
public let path: String              // Source root, relative to the package root
public let sources: [String]         // File names relative to `path`
public let dependencies: [String]    // target_dependencies entries

public enum Kind: String, Sendable, Equatable {
    case executable
    case library
    case test
    case other
}
```

---

### SPMPackageReader

```swift
public enum SPMPackageReader
```

Reads SPM package descriptions. The `parse` step is pure (and unit-testable); `describe(at:)` shells out to `swift package describe --type json`.

```swift
public enum ReadError: Error, Equatable {
    case swiftToolFailed(exitStatus: Int32, stderr: String)
    case malformedJSON(String)
}

public static func parse(_ data: Data) throws -> SPMPackageDescription
public static func describe(at packageRoot: URL) throws -> SPMPackageDescription
```

`describe(at:)` runs `/usr/bin/env swift package describe --type json` with `currentDirectoryURL` set to `packageRoot`. A non-zero exit throws `.swiftToolFailed`; malformed JSON throws `.malformedJSON`.

---

### TypeInfo

```swift
public struct TypeInfo: Sendable
```

Lightweight representation of a parsed Swift type. Returned by `ClassDiagramGenerator.analyzeTypes(for:sdkPath:)` and used by Studio's project analysis pipeline.

```swift
public let name: String                  // e.g. "UserViewModel"
public let kind: String                  // "class" | "struct" | "enum" | "protocol" | "actor" | "extension" | "macro"
public let accessLevel: String?          // "public" | "internal" | etc., or nil if unknown
public let inheritedTypeNames: [String]  // Inherited and conformed types
public let attributeNames: [String]      // Macro / attribute names (e.g. ["Observable", "MainActor"])
public let memberCount: Int              // Direct properties + methods
```

---

### BridgeLogger

```swift
public final class BridgeLogger
```

Singleton logger backed by `os.Logger`. All messages are logged with `.public` privacy so they appear in Console.app without a configuration profile.

```swift
static let shared: BridgeLogger

func info(_ message: String)
func error(_ message: String)
func warning(_ message: String)
func debug(_ message: String)
```

Subsystem: `name.JosephCursio.SwiftUMLBridge`

### SourceReadNotices

```swift
public enum SourceReadNotices
```

What the parsers did not read as written: each file whose `[` nested more than 10 deep were read as spaces, and each whose rest was not read after code nested more than 256 levels deep (see [Root Command](#root-command)). Each notice is one line, `<file>:<line>:<column>: <what was done>`. A file read by several passes gives one notice, and each is also logged through `BridgeLogger` as a warning.

A run that binds `collector` gets the notices its own parses find, and no other run's, so two runs at once (two Studio windows) each get their own. A parse on the Bridge's big-stack parsing thread records into the caller's collector too. A detached task takes no task-locals from the task that starts it, so bind the collector inside it. Without a collector, the notices are kept for the whole process until `drain()`, which is how the CLI reads them.

```swift
@TaskLocal static var collector: SourceReadNoticeCollector?   // where the current task's notices go
static func drain() -> [String]   // the notices recorded with no collector since the last call, in the order found; clears them
```

```swift
public enum Kind: CaseIterable, Sendable {   // SourceReadNotices.Kind
    case restOfFileUnread       // nothing from the notice's place to the end of the file was read
    case bracketsReadAsSpaces   // the `[` nested more than 10 deep were read as spaces
    public init?(notice: String)   // the kind of one of the notices, or nil for other text
}
```

```swift
public final class SourceReadNoticeCollector: Sendable {
    public init()
    public var notices: [String]   // the run's notices so far, once each, in the order found
}
```

```swift
let collector = SourceReadNoticeCollector()
let script = SourceReadNotices.$collector.withValue(collector) {
    ClassDiagramGenerator().generateScript(for: paths, with: .default)
}
print(collector.notices)
```

---

## Version

```swift
public struct Version {
    public let value: String
    public static let current: Version   // e.g. Version(value: "1.0.0")
}
```

The CLI version string. Displayed by `swiftumlbridge --version`.

---

## Studio App Reference

The SwiftUML Studio macOS app is a GUI front-end for SwiftUMLBridgeFramework. For usage instructions, see the [Studio User Guide](studio-user-guide.md).

### App Modes

```swift
enum AppMode: String, CaseIterable
```

| Case | Description |
|---|---|
| `.explorer` | Simplified, insight-driven interface (default for new users) |
| `.developer` | Full-featured interface with file browsing, markup editing, and fine-grained diagram controls |

Persisted in `@AppStorage`.

---

### Diagram Modes

```swift
enum DiagramMode: String, CaseIterable, Identifiable
```

| Case | Raw Value | Pro Required |
|---|---|---|
| `.classDiagram` | `"Class Diagram"` | No |
| `.sequenceDiagram` | `"Sequence Diagram"` | Yes |
| `.dependencyGraph` | `"Dependency Graph"` | Yes |
| `.stateMachine` | `"State Machine"` | Yes |
| `.activityDiagram` | `"Activity Diagram"` | Yes |
| `.erDiagram` | `"ER Diagram"` | Yes |

---

### Project Analysis

#### ProjectSummary

Produced by `ProjectAnalyzer.analyze(paths:)`. Drives the dashboard, insights, and suggestions.

| Property | Type | Description |
|---|---|---|
| `totalFiles` | `Int` | Number of `.swift` files found |
| `totalTypes` | `Int` | Total type declarations |
| `typeBreakdown` | `[String: Int]` | Count per type kind (structs, classes, enums, protocols, actors) |
| `totalRelationships` | `Int` | Total inheritance and conformance edges |
| `moduleImports` | `[String: Set<String>]` | Import statements grouped by source module |
| `topConnectedTypes` | `[(String, Int)]` | Types ranked by number of connections |
| `cycleWarnings` | `[String]` | Detected dependency cycles |
| `entryPoints` | `[(String, String)]` | Detected `(TypeName, methodName)` pairs for sequence diagrams |

#### InsightEngine

```swift
enum InsightEngine
```

Generates `[Insight]` from a `ProjectSummary`. Each `Insight` has:

| Property | Type | Description |
|---|---|---|
| `icon` | `String` | SF Symbol name |
| `title` | `String` | Short heading |
| `description` | `String` | Plain-language explanation |
| `severity` | `Severity` | `.info`, `.noteworthy`, or `.warning` |

#### SuggestionEngine

```swift
enum SuggestionEngine
```

Generates `[DiagramSuggestion]` from a `ProjectSummary`. Each suggestion has:

| Property | Type | Description |
|---|---|---|
| `icon` | `String` | SF Symbol name |
| `title` | `String` | User-facing label |
| `description` | `String` | What the diagram will show |
| `action` | `SuggestionAction` | `.classDiagram`, `.sequenceDiagram`, or `.dependencyGraph` |
| `requiresPro` | `Bool` | Whether this suggestion requires a Pro subscription |

---

### Subscription and Feature Gating

#### SubscriptionManager

```swift
@Observable @MainActor final class SubscriptionManager
```

Manages StoreKit 2 transactions and entitlement state.

| Property / Method | Type | Description |
|---|---|---|
| `isProUnlocked` | `Bool` | `true` when user has an active Pro subscription |
| `products` | `[Product]` | Available StoreKit products |
| `purchase(_:)` | `async throws` | Initiates a StoreKit purchase |
| `restorePurchases()` | `async` | Restores previously purchased subscriptions |
| `checkEntitlement()` | `async` | Verifies current entitlement status |

**Product IDs:** `pro_monthly`, `pro_annual`

#### ProFeature

```swift
enum ProFeature: String, CaseIterable
```

Features gated behind a Pro subscription:

| Case | Description |
|---|---|
| `.sequenceDiagrams` | Sequence diagram generation |
| `.dependencyGraphs` | Dependency graph generation |
| `.stateMachines` | State machine diagram generation |
| `.activityDiagrams` | Activity diagram generation |
| `.erDiagrams` | Entity-Relationship diagram generation (SwiftData / Core Data / GRDB / SQLite.swift) |
| `.exportMarkup` | Copying/saving raw PlantUML, Mermaid, or Nomnoml markup |
| `.formatSelection` | Choosing between PlantUML, Mermaid, Nomnoml, and SVG |
| `.unlimitedProjects` | Opening more than one project |
| `.architectureTracking` | Saving and comparing architecture snapshots |

`FeatureGate.isUnlocked(_:manager:)` is the @MainActor accessor used throughout the Studio app to decide whether to show a paywall instead of the requested feature.

---

### SwiftData Entities

Studio persistence is backed by SwiftData (`@Model` classes). The model container is created by `PersistenceController` with the schema `[DiagramEntity.self, ProjectSnapshot.self]`.

#### DiagramEntity

```swift
@Model
final class DiagramEntity
```

Stores saved diagram history.

| Property | Type | Description |
|---|---|---|
| `identifier` | `UUID` | Unique identifier |
| `name` | `String?` | Auto-generated from selected file/folder names |
| `mode` | `String?` | `DiagramMode` raw value |
| `format` | `String?` | `DiagramFormat` raw value |
| `entryPoint` | `String?` | Entry method (sequence / activity) or `DepsMode` raw value |
| `sequenceDepth` | `Int` | Traversal depth for sequence diagrams |
| `paths` | `Data?` | JSON-encoded `[String]` of selected paths |
| `scriptText` | `String?` | Generated PlantUML, Mermaid, or Nomnoml markup |
| `timestamp` | `Date?` | When the diagram was saved |

#### ProjectSnapshot

```swift
@Model
final class ProjectSnapshot
```

Stores architecture state at a point in time (Pro only).

| Property | Type | Description |
|---|---|---|
| `identifier` | `UUID` | Unique identifier |
| `timestamp` | `Date?` | When the snapshot was taken |
| `typeCount` | `Int` | Total number of types |
| `relationshipCount` | `Int` | Total number of relationships |
| `moduleCount` | `Int` | Number of modules |
| `fileCount` | `Int` | Number of `.swift` files |
| `typeBreakdown` | `Data?` | JSON-encoded `[String: Int]` |
| `topConnectedTypes` | `Data?` | JSON-encoded `[[String: Int]]` |
| `projectPaths` | `Data?` | JSON-encoded `[String]` |

`ProjectSnapshot` exposes `decodedTypeBreakdown: [String: Int]` and `decodedTopConnectedTypes: [(name: String, connectionCount: Int)]` convenience accessors that handle JSON decoding from the stored `Data` fields.

---

### Architecture Diff

```swift
struct ArchitectureDiff
```

Computed by `SnapshotManager.computeDiff()` when comparing the current project state against a previous `ProjectSnapshot`.

| Property | Type | Description |
|---|---|---|
| `previousTimestamp` | `Date` | When the baseline snapshot was taken |
| `typeDelta` | `Int` | Change in type count |
| `relationshipDelta` | `Int` | Change in relationship count |
| `moduleDelta` | `Int` | Change in module count |
| `fileDelta` | `Int` | Change in file count |
| `typeBreakdownDeltas` | `[String: Int]` | Per-kind deltas (e.g., "+3 structs, -1 class") |
| `complexityChanges` | `[(String, Int)]` | Per-type connectivity changes |
