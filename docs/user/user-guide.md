# SwiftUMLBridge User Guide

SwiftUMLBridge is a command-line tool and Swift Package that generates architectural diagrams from Swift source code. It writes **PlantUML**, **Mermaid**, **Nomnoml** and **SVG** for seven diagram types, though some draw Nomnoml or SVG as Mermaid (see [Formats by Subcommand](reference.md#formats-by-subcommand)):

- **Class diagrams** — structural overview of types, members, and relationships
- **Sequence diagrams** — static call-graph traces from a named entry-point method
- **Dependency graphs** — directed graphs of type-level or module-level dependencies
- **Activity diagrams** — control flow inside a single method (decisions, loops, async, error handling)
- **State machine diagrams** — transitions auto-detected from an enum-typed property
- **Entity-Relationship diagrams** — entities and relationships from SwiftData `@Model`, Core Data `.xcdatamodeld`, GRDB record types, and SQLite.swift `Table` declarations
- **Component diagrams** — SPM targets and their `target_dependencies`, with public types listed as provided interfaces

> **Prefer a GUI?** [SwiftUML Studio](studio-user-guide.md) is a macOS app that wraps the same engine with project insights, one-click suggestions, native Canvas rendering, and architecture change tracking — no terminal required.

---

## Table of Contents

1. [Requirements](#requirements)
2. [Installation](#installation)
   - [GitHub Actions](#github-actions)
   - [Xcode Cloud](#xcode-cloud)
   - [Fastlane](#fastlane)
3. [Quick Start](#quick-start)
4. [Generating Class Diagrams](#generating-class-diagrams)
   - [Specifying Input Paths](#specifying-input-paths)
   - [Choosing a Diagram Format](#choosing-a-diagram-format)
   - [Choosing an Output Destination](#choosing-an-output-destination)
   - [Using an SDK Path](#using-an-sdk-path)
   - [Controlling Extension Display](#controlling-extension-display)
   - [Module-Aware Mode (`--package`)](#module-aware-mode---package)
5. [Generating Sequence Diagrams](#generating-sequence-diagrams)
   - [Entry Point Syntax](#entry-point-syntax)
   - [Controlling Traversal Depth](#controlling-traversal-depth)
   - [How Calls Are Resolved](#how-calls-are-resolved)
   - [Async Calls](#async-calls)
   - [Unresolved Calls](#unresolved-calls)
6. [Generating Dependency Graphs](#generating-dependency-graphs)
   - [Types Mode](#types-mode)
   - [Modules Mode](#modules-mode)
   - [Filtering and Exclusion](#filtering-and-exclusion)
   - [Cycle Detection](#cycle-detection)
   - [Format and Output](#format-and-output)
7. [Generating Activity Diagrams](#generating-activity-diagrams)
8. [Generating State Machine Diagrams](#generating-state-machine-diagrams)
9. [Generating ER Diagrams](#generating-er-diagrams)
10. [Generating Component Diagrams](#generating-component-diagrams)
11. [Configuration File](#configuration-file)
   - [File Discovery](#file-discovery)
   - [Overriding Defaults](#overriding-defaults)
12. [Output Destinations](#output-destinations)
13. [Understanding Class Diagrams](#understanding-class-diagrams)
    - [Element Types](#element-types)
    - [Relationships](#relationships)
    - [Access Level Indicators](#access-level-indicators)
    - [Format Differences](#format-differences)
14. [Known Limitations](#known-limitations)
15. [Troubleshooting](troubleshooting.md)
16. [Getting Help](#getting-help)

---

## Requirements

| Requirement | Minimum Version |
|---|---|
| macOS | 15.0 (Sequoia) for the CLI / Swift Package; 26.2 for the SwiftUML Studio app |
| Xcode | 26.0 |
| Swift | 6.2 (strict concurrency / Swift 6 language mode) |
| Swift toolchain | Current or one prior major release |

The package targets `.macOS(.v15)` and compiles with `swiftLanguageMode(.v6)`. The Bridge surface is Foundation + SourceKitten + swift-syntax + Yams + JavaScriptCore — none of which require macOS 26 — so the CLI runs on Sequoia hosts (and on the GitHub Actions `macos-latest` runner). The SwiftUML Studio app stays at macOS 26 because it adopts the macOS 26 `Tab` API and other newer SwiftData features. Linux support is not currently shipped; see `Package.swift` for the authoritative platform list.

---

## Installation

SwiftUMLBridge ships as a CLI binary, a Homebrew formula, and a reusable GitHub Action. Pick the route that fits your workflow.

### Homebrew (recommended for local use)

```bash
brew install Joseph-Cursio/tap/swiftumlbridge
```

Use the full name the first time: it adds the tap and trusts the formula, and Homebrew 7 refuses a bare `brew install swiftumlbridge` from a tap it does not trust yet. The formula builds from source on first install and tracks the latest tagged Bridge release. Upgrade with `brew upgrade swiftumlbridge`.

### Build from source

```bash
git clone https://github.com/Joseph-Cursio/SwiftUMLStudio.git
cd SwiftUMLStudio/SwiftUMLBridge
swift build -c release
cp .build/release/swiftumlbridge /usr/local/bin/swiftumlbridge
```

Best when you're hacking on the Bridge itself or running an unreleased revision.

### GitHub Actions

[`swiftumlbridge-action`](https://github.com/Joseph-Cursio/swiftumlbridge-action) wraps the CLI for CI pipelines. macOS runners only:

```yaml
jobs:
  diagram:
    runs-on: macos-latest
    steps:
      - uses: actions/checkout@v4
      - uses: Joseph-Cursio/swiftumlbridge-action@v0.1.0
        with:
          command: classdiagram
          args: Sources --output consoleOnly
```

See the action's README for the input reference, version pinning, and additional examples.

### Xcode Cloud

Xcode Cloud has no marketplace-action equivalent, so the CLI is invoked from a
[custom build script](https://developer.apple.com/documentation/xcode/writing-custom-build-scripts).
Add an executable `ci_scripts/ci_post_clone.sh` at your repository root — Xcode
Cloud runs it after checkout, before the build:

```bash
#!/bin/sh
set -e

# Xcode Cloud images have no Homebrew, so build the CLI from source.
git clone --depth 1 --branch v1.0.0 \
  https://github.com/Joseph-Cursio/SwiftUMLStudio.git "$CI_DERIVED_DATA_PATH/swiftumlbridge-src"
swift build -c release \
  --package-path "$CI_DERIVED_DATA_PATH/swiftumlbridge-src/SwiftUMLBridge" \
  --product swiftumlbridge

BRIDGE="$CI_DERIVED_DATA_PATH/swiftumlbridge-src/SwiftUMLBridge/.build/release/swiftumlbridge"

# Emit diagrams next to the build artifacts so they're downloadable from the
# build summary. CI_PRIMARY_REPOSITORY_PATH is your checkout.
mkdir -p "$CI_DERIVED_DATA_PATH/diagrams"
"$BRIDGE" classdiagram "$CI_PRIMARY_REPOSITORY_PATH/Sources" \
  --format mermaid --output consoleOnly \
  > "$CI_DERIVED_DATA_PATH/diagrams/classes.mmd"
```

Three things worth knowing:

- **Always pass `--output consoleOnly`.** The default presenter opens a browser
  window, which on a headless CI machine either hangs or silently does nothing.
  This applies to every CI system, not just Xcode Cloud.
- **Pin the version.** `--branch v1.0.0` above; tracking `main` means your build
  output can change without you changing anything.
- **The source-build step is slow the first time** (five to ten minutes to
  compile swift-syntax). Xcode Cloud caches derived data between builds of the
  same workflow, so subsequent runs reuse it.

Note that Xcode Cloud's macOS image ships a specific Xcode version — check that
it is 26.0 or newer, since the package manifest declares
`swift-tools-version: 6.2` and older toolchains cannot parse it.

### Fastlane

There is no plugin; call the CLI from a lane with `sh`. A lane that regenerates
diagrams and fails the build when the architecture changed:

```ruby
desc "Regenerate architecture diagrams and fail if they drifted"
lane :diagrams do
  sh("swiftumlbridge classdiagram ../Sources --format mermaid --output consoleOnly > ../docs/architecture.mmd")
  sh("swiftumlbridge deps ../Sources --modules --format mermaid --output consoleOnly > ../docs/modules.mmd")

  # git diff --exit-code returns 1 when the committed diagrams are stale.
  sh("git diff --exit-code ../docs/*.mmd") do |status|
    UI.user_error!("Diagrams are out of date — run `fastlane diagrams` and commit the result.") unless status.success?
  end
end
```

`sh` runs relative to the `fastlane/` directory, which is why the paths above
are prefixed with `../`. As with Xcode Cloud, `--output consoleOnly` is required
so the lane doesn't try to open a browser.

### Verify the installation

```bash
swiftumlbridge --version
# 1.0.0   (whatever version you installed)
```

---

## Quick Start

**Class diagram** — parse Swift files and open in your browser:

```bash
swiftumlbridge classdiagram Sources/
```

**Class diagram, Mermaid format:**

```bash
swiftumlbridge classdiagram Sources/ --format mermaid
```

**Sequence diagram** — trace calls from an entry point:

```bash
swiftumlbridge sequence Sources/ --entry MyService.process
```

**Sequence diagram, Mermaid, printed to stdout:**

```bash
swiftumlbridge sequence Sources/ --entry MyService.process \
  --format mermaid --output consoleOnly
```

**Dependency graph — type-level (inheritance and conformance):**

```bash
swiftumlbridge deps Sources/
```

**Dependency graph — module-level (import statements):**

```bash
swiftumlbridge deps Sources/ --modules
```

**Activity diagram for a single method:**

```bash
swiftumlbridge activity Sources/ --entry AuthService.login
```

**State machine — list candidates, then render one:**

```bash
swiftumlbridge state Sources/ --list
swiftumlbridge state Sources/ --state TrafficLight.Color
```

**Entity-Relationship diagram (SwiftData / Core Data / GRDB / SQLite.swift):**

```bash
swiftumlbridge er Sources/Models/ Resources/MyApp.xcdatamodeld
```

**Component diagram from a Swift Package:**

```bash
swiftumlbridge component --package /path/to/MyPackage
```

---

## Generating Class Diagrams

The `classdiagram` subcommand is the primary entry point for structural diagrams. Because it is also the default subcommand, running `swiftumlbridge` with no verb is equivalent to `swiftumlbridge classdiagram`.

```
swiftumlbridge classdiagram [<paths>...] [options]
```

### Specifying Input Paths

Pass one or more paths as positional arguments. Paths may be individual `.swift` files or directories — directories are searched recursively.

```bash
# Single directory
swiftumlbridge classdiagram Sources/

# Multiple directories
swiftumlbridge classdiagram Sources/ Tests/

# Specific files
swiftumlbridge classdiagram Sources/MyApp/Models/User.swift Sources/MyApp/Models/Account.swift

# Current directory (default when no paths are given)
swiftumlbridge classdiagram
```

When a `.swiftumlbridge.yml` configuration file includes `files.include` patterns, those patterns take precedence over the positional path arguments. See [Configuration File](#configuration-file).

**Excluding files:**

Use `--exclude` to skip specific files or directories. The `--exclude` flag takes precedence over positional arguments:

```bash
swiftumlbridge classdiagram Sources/ --exclude Sources/Generated/
```

Multiple `--exclude` values are supported:

```bash
swiftumlbridge classdiagram Sources/ --exclude Sources/Generated/ --exclude Sources/Stubs/
```

A file that two paths reach, as in `classdiagram Sources Sources/App`, is read once. A path to nothing gets a warning on stderr.

If the paths, `files.include`, and the exclusions leave no Swift files at all, `classdiagram` exits with an error. See [Troubleshooting](troubleshooting.md#classdiagram-exits-with-no-swift-files-were-found).

### Choosing a Diagram Format

The `--format` flag selects the diagram language. It overrides the `format` key in the config file.

| Value | Output language | Browser destination |
|---|---|---|
| `plantuml` | PlantUML class diagram (default) | [planttext.com](https://www.planttext.com) |
| `mermaid` | Mermaid.js class diagram | [mermaid.live](https://mermaid.live) |
| `nomnoml` | Nomnoml class diagram | [nomnoml.com](https://nomnoml.com) |
| `svg` | Standalone SVG document, laid out by SwiftUMLBridge itself | Written to a temporary `diagram.svg` and opened with your default app for `.svg` files |

> Every subcommand accepts all four values, but not every diagram type has its own Nomnoml or SVG emitter. `classdiagram` and `deps` emit real Nomnoml; `classdiagram`, `sequence`, `activity`, `deps`, and `component` emit real SVG. The rest fall back to Mermaid text. See [Formats by Subcommand](reference.md#formats-by-subcommand) for the full table.

```bash
# PlantUML (default — equivalent to --format plantuml)
swiftumlbridge classdiagram Sources/

# Mermaid
swiftumlbridge classdiagram Sources/ --format mermaid

# Mermaid, raw markup to stdout
swiftumlbridge classdiagram Sources/ --format mermaid --output consoleOnly

# SVG, saved to a file (if the layout fails, a warning goes to stderr; see the reference)
swiftumlbridge classdiagram Sources/ --format svg --output consoleOnly > classes.svg

# Persist the format preference in the config file
echo "format: mermaid" >> .swiftumlbridge.yml
```

### Choosing an Output Destination

The `--output` flag controls where the diagram goes, regardless of format:

| Value | Behavior |
|---|---|
| `browser` | Opens the diagram editor in your default browser (default). SVG is written to a temporary `diagram.svg` and opened instead. |
| `browserImageOnly` | For PlantUML: opens a direct PNG render. For every other format: same as `browser`. |
| `consoleOnly` | Prints the raw markup, or the SVG document, to stdout |

```bash
# Interactive browser editor (default)
swiftumlbridge classdiagram Sources/ --output browser

# Direct PNG in browser (PlantUML)
swiftumlbridge classdiagram Sources/ --output browserImageOnly

# Raw markup to stdout (useful for CI or piping to a file)
swiftumlbridge classdiagram Sources/ --output consoleOnly > diagram.puml
swiftumlbridge classdiagram Sources/ --format mermaid --output consoleOnly > diagram.mmd
```

### Using an SDK Path

Without `--sdk`, a member shows only the type written in the source: `var count = 0` is drawn `~count`. Pass the macOS SDK path with `--sdk` to add the type Swift infers, so it is drawn `~count : Int`. For each stored property with no written type, SourceKit typechecks the file against the SDK and returns the inferred type.

```bash
swiftumlbridge classdiagram Sources/ \
  --sdk "$(xcrun --show-sdk-path -sdk macosx)"
```

What to expect:

- **A type declared in another file stays unwritten**, as each file is typechecked alone. `var cache = Cache()`, with `Cache` in another file, is drawn `~cache`, not with a placeholder.
- **SourceKit's spelling is used.** `[String: Int]()` is drawn `[String : Int]`, and `Notification.Name("x")` is drawn `NSNotification.Name`.
- **It takes seconds, not tenths.** Each file with an untyped property is typechecked: about 3 s for the Bridge's own 124 files, against 0.2 s without `--sdk`.
- **SourceKit may print `error: no such module` on stderr** for an import it cannot load, such as a package dependency. The diagram is unaffected, and types from that module stay unwritten.
- **A file with a `[` nested more than 10 deep** (see [Known Limitations](#known-limitations)) is not typechecked, and shows only its written types.

Only `classdiagram` reads `--sdk`.

### Controlling Extension Display

Extensions are shown as separate nodes by default. Three flags change this behavior:

| Flag | Effect |
|---|---|
| `--show-extensions` | Show each extension as a separate node (default) |
| `--merge-extensions` | Fold extension members back into the parent type node, and draw the conformances extensions declare from it. When the diagram hides that type, its first extension keeps its node and the others fold into it |
| `--hide-extensions` | Remove all extensions from the diagram |

```bash
# Cleaner diagram with extension members merged into parent types
swiftumlbridge classdiagram Sources/ --merge-extensions

# Strip all extensions for a minimal overview
swiftumlbridge classdiagram Sources/ --hide-extensions
```

These flags override the `elements.showExtensions` setting in the configuration file. If more than one is passed, the last one wins.

When extensions are merged, a conformance an extension declares is drawn from its type's box, exactly as the type's own clause would draw it: `struct Foo {}` with `extension Foo: Codable {}` draws what `struct Foo: Codable {}` draws. A conformance written the same way twice, as in both clauses of an `#if`, is drawn once.

An extension written with generic arguments or sugar is an extension of the type it names. `extension Foo<Int>` is drawn, linked to `Foo`, merged into `Foo` and excluded with `Foo` exactly as `extension Foo where T == Int` is; `extension [Int]`, `extension [String: Int]` and `extension Int?` are extensions of `Array`, `Dictionary` and `Optional`. While `elements.showGenerics` is on, the extension's box also shows the arguments it binds (`Foo<Int>`, `Array<Int>`). A nested type and its extensions are excluded together by either name: `Inner` and `Outer.Inner` each hide `struct Inner` in `Outer` and `extension Outer.Inner`.

### Module-Aware Mode (`--package`)

When you point `classdiagram` at a Swift Package via `--package`, the CLI runs `swift package describe --type json` to discover the package's targets and tags every parsed type with its owning module. PlantUML, Mermaid, and Nomnoml output render the module as an additional stereotype on the type node (e.g. `<<class>> <<Networking>>`), making cross-target architecture visible at a glance. With `--format svg`, the layout engine instead clusters each target's types together and draws a tinted, labelled grouping box around them — the same module-grouped layout the Studio app's native canvas uses.

```bash
# Module-aware diagram of a local SPM package
swiftumlbridge classdiagram --package /path/to/MyPackage

# Same, with explicit format
swiftumlbridge classdiagram --package /path/to/MyPackage --format mermaid --output consoleOnly
```

`--package` overrides any positional `<paths>` arguments — the file list is derived from each target's `sources` array, and the files are read in path order, so the same package gives the same diagram on every run. Test targets are excluded.

`files.include`, `files.exclude` and `--exclude` choose among those files. Their patterns start at the current directory, not at the package: from inside the package, `--package . --exclude Sources/Mocks`, and from beside it, `--package MyPackage --exclude MyPackage/Sources/Mocks`. A leading `**` starts there too, so for a package elsewhere write `--exclude '../MyPackage/**/Mocks/**'`. A type that only a left-out file declares is drawn as one from outside the package.

A `.swiftumlbridge.yml` in the current directory applies as well: `include: ["Sources/**/*.swift"]` leaves out a target with a path outside `Sources`, and every file of a package elsewhere. `--config /dev/null` turns it off, and `--verbose` prints the filters in use.

Without `--package`, nothing says which module a file belongs to. Code in a `Sources` folder is taken not to reach a type in a package's `Tests` folder, unless its file imports `XCTest`, `Testing`, or a module of the package's own named for a folder the type is in. A name written through its module, such as `ModA.Foo`, means the `Foo` in the package's folder `Sources/ModA`, when the file imports ModA. When several files declare a type of one name, an edge ends on the type in the writer's file, else on the one whose file shares the most leading directories with the writer's. Of those sharing equally, it ends on a type other targets can see in a SwiftPM target the writer's file imports, such as `Sources/ModB` after `import ModB`, else on the first read, a protocol coming before other types and a typealias after them. Among same-named members that extensions add, a dotted name such as `Foo.X` keeps those of the `Foo` it starts at where the writer stands, and a `public` member of that `Foo`'s body comes before an extension's in another directory. That keeps a scan of several packages' edges within each package when each package is its own directory tree, but it is a guess: a directory's name only suggests a module, and only `--package` knows each file's module.

---

## Generating Sequence Diagrams

The `sequence` subcommand traces a static call graph from a named Swift method and renders it as a sequence diagram.

```
swiftumlbridge sequence [<paths>...] --entry Type.method [options]
```

SwiftSyntax is used to parse function bodies — this gives access to actual call sites inside method implementations, which SourceKitten alone cannot provide.

### Entry Point Syntax

`--entry` is required and takes the form `TypeName.methodName`:

```bash
# Trace ClassDiagramGenerator.generateScript
swiftumlbridge sequence Sources/ --entry ClassDiagramGenerator.generateScript

# Trace AuthService.login
swiftumlbridge sequence Sources/ --entry AuthService.login

# Trace across multiple directories
swiftumlbridge sequence Sources/ Tests/ --entry DataPipeline.run
```

The type and method names are case-sensitive and must exactly match the Swift source code. If no functions match, `SequenceScript.empty` is returned and the diagram is blank.

A method declared in an extension of a bound generic type is entered under the type it extends, without the arguments: `Foo.run` for `extension Foo<Int> { func run() }`, `Array.run` for `extension [Int]`.

The method is what follows the last dot, so a method of a nested type is entered with the type's whole name: `--entry Outer.Inner.run` for `run` in `Inner`'s body or in `extension Outer.Inner`. A name with no dot, or with an empty part (`Loader.`, `Loader..load`), is rejected. A module in front (`MyModule.Loader.load`) reads as a type named `MyModule.Loader` and draws an empty diagram.

### Controlling Traversal Depth

`--depth` sets the maximum number of hops to follow from the entry point. Default is `3`.

```bash
# Shallow trace — only direct calls from the entry method
swiftumlbridge sequence Sources/ --entry MyService.run --depth 1

# Deeper trace
swiftumlbridge sequence Sources/ --entry MyService.run --depth 6
```

Each `Type.method` pair is visited at most once regardless of depth, so cycles in the call graph are safe.

Calls are drawn in the order they run: the calls of a method come right after the call to it, and those in a call's arguments come before it. See [Call order](reference.md#call-order).

### How Calls Are Resolved

The extractor analyzes each `FunctionCallExprSyntax` node found in a function body. Resolution is static and pattern-based:

| Call pattern | Resolution |
|---|---|
| `self.method()`, `Self.method()` | Resolved — same type as caller |
| `TypeName.method()` (uppercase first letter), `TypeName().method()` | Resolved — `TypeName` |
| `TypeName()` | Resolved — `TypeName`, as `init()` |
| `TypeName.shared.method()` | Resolved — the type of `shared` |
| `.make()`, `.failed(1)` | Resolved — the type expected there, if it is written near the call |
| `bareMethod()` (no receiver) | Resolved — same type as caller |
| `print()`, `aFunctionOutsideTypes()` | Unresolved — emitted as a note |
| `variable.method()` (lowercase first letter) | Unresolved — emitted as a note |
| `TypeName.make().method()`, `TypeName.all[0].method()` | Unresolved — emitted as a note |
| Closure call (`completion()`, `self.onSave()`) or complex expression | Unresolved — emitted as a note |

See [Call resolution](reference.md#call-resolution) for how each is told.

An enum case in a pattern, as in `case .failed(let code)`, isn't a call, and neither is the condition of an `#if`, such as `os(macOS)`.

A nested type is drawn under the name that each call has for it. If some calls say `Order` and others `Shop.Order`, the diagram has a participant for each.

Calls inside free functions (not inside a type declaration) are skipped — there is no `callerType` to assign to them.

### Async Calls

A call that `await` is applied to, or that is the value of an `async let`, is marked `isAsync = true` and rendered with a distinct arrow:

| Format | Sync arrow | Async arrow |
|---|---|---|
| PlantUML | `->` | `->>` |
| Mermaid | `->>` | `-->>` |

```swift
// Source — detected as async
func process() async {
    await self.flush()       // isAsync = true
    async let size = count() // isAsync = true
    self.log("done")         // isAsync = false
}
```

Any other call that the `await` covers, such as `total()` in `await save(total())`, is asynchronous if its method has a body in the source and is declared `async`. See [`await` detection](reference.md#sequence) for the details.

### Unresolved Calls

When a call cannot be resolved statically, it is included in the diagram as a note rather than an arrow, and its callees are not explored further:

**PlantUML:**
```
note right of Caller: Unresolved: completion()
```

**Mermaid:**
```
Note right of Caller: Unresolved: completion()
```

`Caller` is the type whose method made the call. The note sits beside that participant in every format, even when the message before it went to another type, or was sent by another method.

This keeps the diagram honest about what is and is not known statically.

---

## Generating Dependency Graphs

The `deps` subcommand builds a directed dependency graph from Swift source files. Unlike `classdiagram` and `sequence`, it does not require an entry point — it scans all the source files you provide and reports relationships between types or between modules.

```
swiftumlbridge deps [<paths>...] [--modules] [--types] [--public-only] [--exclude <pattern>...] [--format <format>] [--output <output>] [--config <path>]
```

### Types Mode

Types mode is the default. It extracts inheritance and protocol conformance edges from the SourceKitten-parsed `SyntaxStructure.inheritedTypes` field of each declaration:

- `class` declarations produce `.inherits` edges (solid arrows).
- `struct`, `enum`, `actor`, and `protocol` declarations produce `.conforms` edges (dashed arrows).

A nested type has edges of its own, under its name with the types around it, as `Outer.Inner`. A supertype's generic arguments are left out, so `class IntBox: Box<Int>` has an edge to `Box`.

```bash
# Type-level dependency graph, opened in browser
swiftumlbridge deps Sources/

# Explicit flag (equivalent to the default)
swiftumlbridge deps Sources/ --types
```

**PlantUML output example:**

```
@startuml
Dog --> Animal : inherits
Report --> Printable : conforms
@enduml
```

**Mermaid output example:**

```
graph TD
    Animal["Animal"]
    Dog["Dog"]
    Printable["Printable"]
    Report["Report"]

    Dog --> Animal
    Report --> Printable
```

### Modules Mode

`--modules` switches to an import-based graph. SwiftSyntax scans each source file for `import` statements and records an edge from the importing module to the imported module. The module name of each source file is derived from the name of its immediate parent directory.

```bash
# Module-level dependency graph
swiftumlbridge deps Sources/ --modules

# Module graph, printed to stdout
swiftumlbridge deps Sources/ --modules --output consoleOnly
```

When `--modules` is specified, `--public-only` has no effect (import statements have no access level).

### Filtering and Exclusion

**`--public-only`** (types mode only) restricts the graph to `open` and `public` declarations. `internal`, `package`, `private`, and `fileprivate` types are omitted.

```bash
# Show only public API dependencies
swiftumlbridge deps Sources/ --public-only
```

**`--exclude`** skips type names (in types mode) or module names (in modules mode) that match the given pattern. In modules mode an import edge is dropped when either module matches, and with `--package` an excluded target is left out along with its edges. The flag can be repeated, and pattern matching follows the same glob rules as `elements.exclude` in the configuration file. Its patterns replace the config file's `elements.exclude` rather than adding to it, as `classdiagram --exclude` replaces `files.exclude`; repeat the file's patterns on the command line to keep them. `--public-only` changes only the access levels, so the file's `elements.exclude` still applies with it.

```bash
# Exclude generated code from the graph
swiftumlbridge deps Sources/ --exclude "Generated*"

# Exclude multiple patterns
swiftumlbridge deps Sources/ --exclude "Generated*" --exclude "Stub*"

# Exclude a nested type by its own name, whatever types are around it
swiftumlbridge deps Sources/ --exclude "CodingKeys"

# Exclude a specific module from the module graph
swiftumlbridge deps Sources/ --modules --exclude "Foundation"
```

### Cycle Detection

Both modes automatically detect cycles in the dependency graph. When a cycle is found, all nodes that participate in the cycle are annotated in the output so you can identify and break the circular dependency.

**PlantUML — cycle annotation:**

```
@startuml
ModA --> ModB : imports
ModB --> ModA : imports

note as CyclicDependencies
  Cyclic nodes: ModA, ModB
end note
@enduml
```

**Mermaid — cycle annotation:**

```
graph TD
    ModA --> ModB
    ModB --> ModA

    style ModA fill:#ffcccc,stroke:#cc0000
    style ModB fill:#ffcccc,stroke:#cc0000
```

**Nomnoml — cycle annotation:**

```
#direction: down
#fontSize: 12
#spacing: 60
#edges: rounded

// Cyclic nodes: ModA, ModB
#.warning: fill=#ffcccc stroke=#cc0000
[<warning> ModA]
[<warning> ModB]

[ModB] --> [ModA]
[ModA] --> [ModB]
```

In PlantUML output, cyclic nodes are listed in a `note` block at the bottom of the diagram. In Mermaid output, each cyclic node is highlighted with a red background using an inline `style` directive. In Nomnoml output, each cyclic node is declared as a red `warning` box before the edges. With `--package` the box carries the node's stereotype, as in `[<warning> Shape «Geometry»]`, so it is the same box the edges draw.

### Format and Output

The `--format` and `--output` flags work as they do for `classdiagram`. Dependency graphs have their own Nomnoml and SVG emitters, so all four formats produce real output in both `--types` and `--modules` mode.

```bash
# Mermaid format, opened in browser
swiftumlbridge deps Sources/ --format mermaid

# PlantUML, raw markup to stdout
swiftumlbridge deps Sources/ --output consoleOnly > deps.puml

# Mermaid module graph, raw markup to stdout
swiftumlbridge deps Sources/ --modules --format mermaid --output consoleOnly > deps.mmd

# Module graph as an SVG file
swiftumlbridge deps Sources/ --modules --format svg --output consoleOnly > deps.svg

# Custom config file
swiftumlbridge deps Sources/ --config ./configs/diagram.yml
```

---

## Generating Activity Diagrams

The `activity` subcommand renders the control flow inside a single Swift method as an activity diagram. It parses the named method's body and emits nodes for decisions (`if`/`else`, `switch`), loops (`for`/`while`/`repeat`), protected blocks (`do`/`try`/`catch`), async steps (`async`/`await`), and task-group fork/join points.

An `#if` block is drawn as a decision labelled `#if`, with one branch per clause labelled as written (`#if DEBUG`, `#elseif os(iOS)`, `#else`). The conditions are not evaluated, so every clause is drawn. When there is no `#else`, an empty `#else` branch skips the block. A `switch` case inside `#if` is drawn as a branch of its switch.

```
swiftumlbridge activity [<paths>...] --entry Type.method [options]
```

### Entry Point Syntax

`--entry` is required and takes the same `TypeName.methodName` form used by `sequence`:

```bash
swiftumlbridge activity Sources/ --entry AuthService.login
swiftumlbridge activity Sources/ --entry ClassDiagramGenerator.generateScript
```

The type and method names are case-sensitive. If no method matches, the resulting diagram is empty.

### Format and Output

The `--format` and `--output` flags behave as they do for `classdiagram`, with one exception: activity diagrams have an SVG emitter but no Nomnoml one, so `--format nomnoml` falls back to Mermaid text.

```bash
# PlantUML (default), opened in browser
swiftumlbridge activity Sources/ --entry MyService.run

# Mermaid, printed to stdout
swiftumlbridge activity Sources/ --entry MyService.run \
  --format mermaid --output consoleOnly

# Custom config
swiftumlbridge activity Sources/ --entry MyService.run --config ./configs/diagram.yml
```

---

## Generating State Machine Diagrams

The `state` subcommand auto-detects state machines in your source and renders their transitions. The detection heuristic looks for three pieces of evidence:

1. An `enum` with no associated values whose cases represent states.
2. A property on another type, with that enum written as its type.
3. Mutations of that property through a `switch`, such as `switch self.prop { case .x: self.prop = .y }` or `self.prop = switch self.prop { case .x: .y … }`.

When all three are present, the candidate is reported as HIGH confidence. Partial matches produce lower ones:

- **Medium**: the property has no written type, so the enum is taken from its initial value, as in `var state = Light.red`.
- **Low**: the tool can't tell which state any assignment starts from, usually because none is in a `switch` over the property. The diagram draws those transitions from `[*]`, the start marker.

The three can be in different files, as when `Job+Phase.swift` has an extension with the enum. Of several types that a name can mean, one in the property's own file is taken first, even if the property's type has a nested one in another file. Otherwise a nested one is taken before one at the top of a file, and of those alike the one in the nearest folder. What is `private` or `fileprivate`, or belongs to a module that the file doesn't import, isn't considered. A folder only counts as a module if one of the files you pass imports it. If the function's file has a type of its own with the name of the enum that is meant, the assignments in that file can be left out without a note. So can a value written through a typealias of the enum that is in another file, as in `phase = Mode.running`, unless the property is written with that typealias too. So pass the folder with all of the files, and not only the one with the functions.

A type that is declared in several files, such as one for each platform, is still one candidate. It gets the lowest of their confidences.

A property can be assigned as `phase`, `self.phase` or `self?.phase`. If the value is a conditional, `if` or `switch` expression, each case that it can give is a transition: two for `phase = isReady ? .running : .failed`. In `phase = switch phase { case .idle: .running … }`, each starts from the case that it is given in, and one in `default:` has no known start. A value that isn't written as a case, such as `next()`, makes none.

The assignment can be anywhere in the type: in a function, in a closure of a SwiftUI `body`, in a property's `set` or `didSet`. The transition is labelled with the function that it is in, as `start()`, or else with the property, as `body`, or with `init()`, `deinit` or `subscript`. So two buttons of one `body` that set the same state are one transition, unless a `switch` over the property says that they start from different ones. An assignment directly in an initializer sets the first state and is no transition, but one in a closure there is. Outside a function, a local variable with the property's name counts only if it is handed on to the property, as in `self.phase = phase`, and a `switch` over one says something of the property only if it is a copy of it, as in `let phase = phase`, or is handed on.

The exact rules are in [detection.feature](../../SwiftUMLBridge/Specs/Features/state/detection.feature), as scenarios that run as tests.

Code inside `#if` is read in every clause, since `swiftumlbridge` does not know which conditions hold. An enum case inside `#if` is a state, and an associated value in any clause rules the enum out. The same transition found more than once, for example in both branches of an `if` or in each clause of an `#if`, is drawn once.

```
swiftumlbridge state [<paths>...] [--list | --state HostType.EnumType] [options]
```

### Listing Candidates

Use `--list` (or `-l`) to print every detected candidate and exit:

```bash
swiftumlbridge state Sources/ --list
```

Each candidate prints as `HostType.EnumType` along with its confidence. If you run `swiftumlbridge state` without either `--list` or `--state`, it defaults to listing candidates — picking a specific machine is always explicit.

A machine is called `HostType.EnumType` when no other has that name. When several do, each gets the types around its host (`LoginView.Model.State` and `PlayerView.Model.State`), and if they are still alike, its property (`Job.Phase.upload` and `Job.Phase.download`). `--state` takes a longer name too when a shorter one would do, and lists the choices if the name you give it could mean several machines. A name that `--list` prints always means that machine.

### Rendering a Specific State Machine

Pass `--state HostType.EnumType` (or `-s`) to render that candidate:

```bash
swiftumlbridge state Sources/ --state TrafficLight.Color
```

The diagram's edges are the transitions found, and its nodes are the enum cases they go between, plus the one the start marker points at. That is the case the property is declared with, as in `var phase: Phase = .running`, or the enum's first case if none can be read there, as when an `init` sets it or its value is `isNew ? .idle : .running`. If the property starts as different cases in different `#if` clauses or files, the marker points at each. A computed property starts as the one that stores its value. The marker points at none if the transitions themselves start there. Any other case is left out. That doesn't lower the confidence, but `--list` prints a note that names it.

A transition whose starting state is unknown, such as an assignment outside a `switch` over the property or in its `default:`, is drawn from the start marker if no assignment to the same property has a known one. Otherwise it is left out, and `--list` prints a note that names it. A state that it may leave isn't drawn as final.

### Format and Output

The `--format`, `--output`, and `--config` flags behave as they do for `classdiagram`, except that state diagrams have no Nomnoml or SVG emitter: `--format nomnoml` and `--format svg` both fall back to Mermaid `stateDiagram-v2` text.

```bash
# Mermaid, stdout
swiftumlbridge state Sources/ --state TrafficLight.Color \
  --format mermaid --output consoleOnly > state.mmd

# Custom config
swiftumlbridge state Sources/ --state TrafficLight.Color --config ./configs/diagram.yml
```

---

## Generating ER Diagrams

The `er` subcommand produces an Entity-Relationship diagram from any combination of the four supported persistence stacks. Inputs may be Swift files (SwiftData `@Model`, GRDB record protocols, SQLite.swift `Table` declarations) or Core Data `.xcdatamodeld` bundles. A single run can mix all of them — the discovered entities and relationships are merged into one diagram.

```
swiftumlbridge er [<paths>...] [options]
```

### Supported Stacks

| Stack | Detected from | Cardinality |
|---|---|---|
| **SwiftData** | `@Model` class; properties whose type is one, or with `@Relationship` | Type of the property and of its inverse (`Author?` → optional to-one, `[Book]` → to-many) |
| **Core Data** | `.xcdatamodeld` bundle (active version selected via `.xccurrentversion`) | `<relationship maxCount=…>` XML attribute; `parentEntity` becomes an "is a" edge |
| **GRDB** | Type conforms to `FetchableRecord` / `PersistableRecord` (or related) | Typed associations: `belongsTo`, `hasOne`, `hasMany` |
| **SQLite.swift** | `Table("name")` value with `Expression<T>("col")` columns | Foreign-key columns matched by name |

A framework's own name may be written with its module: `@SwiftData.Model`, `GRDB.FetchableRecord` and `SQLite.Expression<Int64>("id")` are read as `@Model`, `FetchableRecord` and `Expression<Int64>("id")`. A name of the same spelling from another module, such as `@MyKit.Model`, is not. A member's `@SwiftData.Attribute`, `@SwiftData.Relationship` or `@SwiftData.Transient` is not read, because SwiftData's `@Model` macro does not read it either, so the property is persisted with no options. Write those attributes bare.

Only the properties SwiftData stores are drawn: stored instance properties, including those with `willSet` / `didSet`. A computed, `static` or `class` property is left out. A `@Transient` property is drawn as a column marked transient, never as a relationship or a key, whatever its type or its other attributes. As in `@Model`, only the first `@Attribute` and the first `@Relationship` on a property are read.

A property with no written type gets the type its initial value tells: `var pages = 0` is an `Int`, and `var books = [Book]()` is a relationship to `Book`. This works for literals, for a call to a type's name (an initializer that can fail, your own or one such as `Int(text)`, can be drawn as if it couldn't), for `as`, for simple arithmetic, for a case of an enum in the same sources and for a few constants such as `Date.now`. The source isn't compiled, so any other value, such as `makeCode()` or `Defaults.title`, gives a column of type `Any`. Write the type to see it.

A property is a relationship if its type is a `@Model` class, in any file of the paths given: `Author`, `Author?`, `[Author]` and `[Author]?`, also written as `Library.Author` or through a typealias without parameters. With `@Relationship` it is one even if the class isn't found. Two properties that are each other's inverse are drawn as one line, whose ends say how many each holds. They are inverses if `@Relationship(inverse:)` on either side says so. If neither does, SwiftData can still pair them. It takes an optional, `Author?` or `[Author]?`, if that is the only property from its model to the other, its model names no inverse itself, and the other model has just one property back that isn't required and doesn't have `inverse: nil`. So `var books: [Book]` and `var author: Author?` are one relationship, and with `var author: Author` they are two, as they are with `@Relationship(inverse: nil)` on either. An optional property to its own model, such as `var next: Page?`, is its own inverse if it is the only one, so it is drawn one to one. SwiftData doesn't document this rule, and with several models its answer can depend on the order in which the schema lists them, so name the inverse to be sure. Without an inverse, the end that no property describes is assumed: one for an array, and any number otherwise.

Members and attributes inside `#if` are read in every clause, as the class diagram reads them. This covers SwiftData properties and attributes (`@Model` included), GRDB columns and SQLite.swift tables and columns. A property, column or table declared in more than one clause is drawn once, from the first clause, or for a SwiftData property the first that tells its type. Where an `#if` chooses between attributes, the first `@Attribute` of each clause is read, so an `@Attribute(.unique)` in the `#else` clause makes the property unique even when the `#if` clause has an `@Attribute` without it.

The extractors look for mutually-exclusive signals so a single source file is never represented twice.

### Examples

```bash
# Mixed SwiftData + Core Data project
swiftumlbridge er Sources/ Resources/MyApp.xcdatamodeld

# SwiftData only, Mermaid markup printed to stdout
swiftumlbridge er Sources/Models/ --format mermaid --output consoleOnly

# Core Data bundle, save the PlantUML markup
swiftumlbridge er Resources/MyApp.xcdatamodeld --output consoleOnly > er.puml
```

If no entities are discovered across any of the inputs, the command exits with an error.

### Output

The Mermaid emitter produces an `erDiagram` block with crow's-foot connectors derived from the cardinality of each relationship endpoint. The PlantUML emitter produces `entity` blocks with primary-key separators and `<<UK>>` / `<<transient>>` stereotypes. ER diagrams have no Nomnoml or SVG emitter, so `--format nomnoml` and `--format svg` both fall back to the Mermaid `erDiagram` text. See the [Reference Guide](reference.md#erscript) for sample output.

---

## Generating Component Diagrams

The `component` subcommand produces a UML Component diagram from a Swift Package. Components are SPM targets, edges come from `target_dependencies`, and provided interfaces are the public Swift types declared inside each target.

```
swiftumlbridge component --package <path> [options]
```

### Required Option

`--package <path>` is required. The CLI runs `swift package describe --type json` against the directory to enumerate targets, sources, and dependencies.

### Format Output

| Format | What's emitted |
|---|---|
| `plantuml` (default) | Standard `component` syntax with `<<library>>` / `<<executable>>` / `<<test>>` stereotypes |
| `mermaid` | `flowchart TD` with one `subgraph` per component (Mermaid has no dedicated component-diagram dialect) |
| `nomnoml` | Falls back to the Mermaid `flowchart TD` output (Nomnoml has no component dialect either) |
| `svg` | Standalone SVG document with each component's provided interfaces drawn inside it |

### Test Target Filtering

By default, `.testTarget` targets are excluded — they rarely belong on an architecture diagram. Pass `--include-test-targets` to include them; they render with a `<<test>>` stereotype.

### Examples

```bash
# Component diagram of an SPM package, opened in browser
swiftumlbridge component --package /path/to/MyPackage

# Mermaid flowchart fallback printed to stdout
swiftumlbridge component --package /path/to/MyPackage \
  --format mermaid --output consoleOnly

# Include test targets in the diagram
swiftumlbridge component --package /path/to/MyPackage --include-test-targets
```

If `swift package describe` fails (the package directory does not contain a valid `Package.swift`, or the toolchain is missing), the command exits with the underlying error.

---

## Configuration File

For repeatable, project-specific settings, place a `.swiftumlbridge.yml` file in the root of your project. Every subcommand except `component` reads it. `sequence`, `activity`, `state` and `er` read only the `format` key. `deps` reads `format`, `elements.havingAccessLevel` and `elements.exclude`. Every other key applies to `classdiagram` only, and the other subcommands silently ignore it. `component` takes no `--config`, so pass it `--format` instead. `elements.exclude` applies in modules mode too, so a pattern there that also matches a module or target name hides it from `deps --modules`.

**Minimal example:**

```yaml
elements:
  showExtensions: merged
  showMembersWithAccessLevel:
    - public
    - internal
```

**Mermaid-first project:**

```yaml
format: mermaid

elements:
  havingAccessLevel:
    - public
    - internal
  showMembersWithAccessLevel:
    - public
  showMemberAccessLevelAttribute: true
```

**Full PlantUML example:**

```yaml
files:
  include:
    - "Sources/**/*.swift"
  exclude:
    - "Sources/Generated/**"

elements:
  havingAccessLevel:
    - public
    - internal
  showMembersWithAccessLevel:
    - public
  showMemberAccessLevelAttribute: true
  showGenerics: true
  showNestedTypes: true
  showExtensions: merged

hideShowCommands:
  - "hide empty members"

skinparamCommands:
  - "skinparam shadowing false"

theme: hacker

relationships:
  inheritance:
    label: "inherits from"
    exclude:
      - "Codable"
      - "Hashable"
  realize:
    label: "conforms to"

texts:
  title: "My Architecture"
  footer: "Generated by swiftumlbridge"
```

See the [Reference Guide](reference.md) for the full YAML schema.

### File Discovery

The configuration file is located in this order:

1. The path passed via `--config <path>`
2. `.swiftumlbridge.yml` in the current working directory
3. Built-in defaults (no file required)

```bash
# Explicit config path
swiftumlbridge classdiagram Sources/ --config ./configs/diagram.yml
swiftumlbridge sequence Sources/ --entry MyService.run --config ./configs/diagram.yml
```

### Overriding Defaults

You do not need to include all keys. Any key you omit keeps its built-in default. For example, to only set the diagram format:

```yaml
format: mermaid
```

---

## Output Destinations

### Browser (interactive)

The default mode. For PlantUML, the markup is encoded and opened at [planttext.com](https://www.planttext.com). For Mermaid, the script is base64-encoded and opened at [mermaid.live](https://mermaid.live). Both editors let you view and export the diagram. Nomnoml opens at [nomnoml.com](https://nomnoml.com). SVG is written to `diagram.svg` in the temporary directory, replacing any earlier one, and opened with your default app for `.svg` files.

A PlantUML diagram too big for a web address isn't opened: the command says so and exits with status 1. A class diagram of a whole library is usually that big. Use `--format svg`, which is drawn on your Mac, or draw fewer files. See [Reference → Diagrams too big for planttext.com](reference.md#diagrams-too-big-for-planttextcom).

### Browser (image only)

`--output browserImageOnly` opens a direct PNG render from planttext.com for PlantUML diagrams. For every other format, this behaves identically to `browser`.

### Console

`--output consoleOnly` is useful for CI pipelines or when you want to pipe the output to a file or another tool:

```bash
# Save PlantUML class diagram to a file
swiftumlbridge classdiagram Sources/ --output consoleOnly > class-diagram.puml

# Save Mermaid class diagram
swiftumlbridge classdiagram Sources/ --format mermaid --output consoleOnly > class-diagram.mmd

# Save PlantUML sequence diagram
swiftumlbridge sequence Sources/ --entry MyService.run --output consoleOnly > sequence.puml

# Save Mermaid sequence diagram
swiftumlbridge sequence Sources/ --entry MyService.run \
  --format mermaid --output consoleOnly > sequence.mmd

# Save PlantUML type dependency graph
swiftumlbridge deps Sources/ --output consoleOnly > deps.puml

# Save Mermaid module dependency graph
swiftumlbridge deps Sources/ --modules --format mermaid --output consoleOnly > deps.mmd

# Save an SVG class diagram
swiftumlbridge classdiagram Sources/ --format svg --output consoleOnly > class-diagram.svg

# Render PlantUML locally if you have PlantUML installed
swiftumlbridge classdiagram Sources/ --output consoleOnly | plantuml -pipe > diagram.png
```

---

## Understanding Class Diagrams

### Element Types

Each Swift type appears as a node with a stereotype indicating its kind.

| Swift Construct | Stereotype | PlantUML node | Mermaid node |
|---|---|---|---|
| `class` | `<<class>>` | `class "Name" as Alias <<(C,color)>>` | `class Alias["Name"] { <<class>> }` |
| `struct` | `<<struct>>` | `class "Name" as Alias <<(S,color) struct>>` | `class Alias["Name"] { <<struct>> }` |
| `protocol` | `<<protocol>>` | `class "Name" as Alias <<(P,color) protocol>>` | `class Alias["Name"] { <<protocol>> }` |
| `enum` | `<<enum>>` | `class "Name" as Alias <<(E,color) enum>>` | `class Alias["Name"] { <<enum>> }` |
| `extension` | `<<extension>>` | `class "Name" as Alias <<(X,color) extension>>` | `class Alias["Name"] { <<extension>> }` |
| `actor` | `<<actor>>` | `class "Name" as Alias <<(A,color) actor>>` | `class Alias["Name"] { <<actor>> }` |
| `macro` | — | `note as Name ...` | `%% macro: Name` comment |

### Relationships

Arrows between elements represent Swift relationships. The same arrow notation is used in both PlantUML and Mermaid output.

| Arrow | Meaning | Example |
|---|---|---|
| `<\|--` (solid) | Inheritance | `class Dog: Animal` |
| `<\|..` (dashed) | Protocol conformance | `protocol Pet {}` and `struct Dog: Pet` |
| `<..` (dotted) | Extension of a type the sources declare | `struct Cat {}` and `extension Cat { ... }` |
| `--` (solid, no head) | An enum's raw type, or a supertype of an enum or actor that the sources do not declare | `enum Suit: String` |
| `+--` (composition) | Nested type **(PlantUML only)** | `struct Outer { struct Inner {} }` |

A conformance to a protocol the sources do not declare, such as `Codable`, is labelled and styled as inheritance: `struct User: Codable` gives `Codable <|-- User : inherits`. A protocol the sources declare is a conformance whether the diagram draws it or hides it. The [reference](reference.md#relationship-arrows) lists the names the diagram cannot follow, such as one other modules declare as different kinds, which are labelled as inheritance.

Each declaration draws its supertypes from its own box. An extension draws them with `<..`, whether or not the diagram declares the type it extends: `struct User {}` with `extension User: Codable {}` gives `Codable <.. User0 : inherits`, from the extension's box `User0`. A supertype the sources declare as a protocol, drawn or hidden, is drawn with `<|..` from any declaration.

### Access Level Indicators

By default each member displays a prefix; `showMemberAccessLevelAttribute: false` removes it. The same symbols are used in PlantUML, Mermaid, Nomnoml and SVG.

| Prefix | Access Level |
|---|---|
| `+` | `open` or `public` |
| `~` | `internal` or `package` |
| `-` | `private` or `fileprivate` |

### Format Differences

A few things render differently between PlantUML and Mermaid:

| Feature | PlantUML | Mermaid |
|---|---|---|
| Member variable format | `name : Type` | `Type name` |
| Static members | `{static} name` | `name$` suffix |
| `async` and `throws` methods | `load async throws` | `load() async throws`, drawn as `load() : async throws` |
| Nested types | `Outer +-- Inner` connection | Not rendered |
| Macros | `note` block | `%% macro:` comment |
| Page texts | `title`/`header`/`footer`/`legend`/`caption` blocks | `%% title:`/`header:`/`footer:` comments only |
| Visual styling | Themes, skinparam, line colors | Not applicable |

---

## Known Limitations

**Macros parsed as their underlying type in class diagrams.** `@Observable`, `@Bindable`, and similar attribute macros expand to their synthesized type (class/struct), not as `source.lang.swift.decl.macro`.

**Sequence diagram: variable-receiver calls are unresolved.** `dep.doWork()` where `dep` is a local variable or parameter cannot be statically resolved. These calls appear as notes (`Unresolved: doWork()`) and are not expanded further. `self.x()`, `Self.x()`, `TypeName.x()`, `TypeName().x()`, `TypeName.shared.x()`, `TypeName()` and bare `x()` calls are resolved, and `.x()` where its type is written near it.

**Sequence diagram: entry point must exist.** If no function matches `TypeName.methodName` exactly in the parsed sources, the diagram is empty.

**A file nested more than 256 levels deep is read only up to that point.** SwiftParser follows nesting 256 levels deep, counting each `(`, `[`, `{`, generic `<` and `#if` it is inside, type and function bodies included. Past that it reads the rest of the file as unexpected text, so no declaration, call or import after that point is in any diagram. The parse still completes, and what came before it is drawn. When the code nested that deep is itself a type, the unread text can show up as part of that type. A generic `<` counts as a level, but a chain of `<` alone is read whole: reading stops only at another kind of nesting inside it. Each command prints a warning on stderr naming the file, and the line and column where reading stopped (see [CLI Reference → Root Command](reference.md#root-command)).

**A `[` nested more than 10 deep in other `[` is read as a space.** In a chain of `[` such as `[[[1]]]` or `[[[Int]]]`, SwiftParser (since swift-syntax 602) and SourceKit take time that doubles with each `[`: a 26-deep chain took 14 s, and a 248-deep one never finished. So each `[` nested more than 10 deep, and the `]` that closes it, is read as a space, and the rest of the file is read as usual. A type written that deep shows spaces where those brackets were. Each command prints a warning on stderr naming the file, line and column (see [CLI Reference → Root Command](reference.md#root-command)).

---

## Getting Help

```bash
# Top-level help
swiftumlbridge --help

# Subcommand help
swiftumlbridge classdiagram --help
swiftumlbridge sequence --help
swiftumlbridge deps --help
swiftumlbridge activity --help
swiftumlbridge state --help
swiftumlbridge er --help
swiftumlbridge component --help

# Version
swiftumlbridge --version
```

Report issues at the project repository or file a bug in Xcode.

---

## See Also

- [SwiftUML Studio User Guide](studio-user-guide.md) — macOS GUI with Explorer Mode, project dashboard, and architecture change tracking
- [Tutorial](tutorial.md) — step-by-step walkthrough of all diagram types (CLI and Studio app)
- [Reference Guide](reference.md) — complete CLI options, YAML schema, framework API
- [Troubleshooting](troubleshooting.md) — common errors and remediation steps
- [Samples](../samples/) — runnable mini-projects, one per diagram type, with the exact CLI command to invoke
