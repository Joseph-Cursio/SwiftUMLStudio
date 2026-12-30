# Migrating from SwiftPlantUML

SwiftUMLBridge is a Swift 6 evolution of [SwiftPlantUML](https://github.com/MarcoEidinger/SwiftPlantUML). The class-diagram surface is broadly compatible — same YAML configuration vocabulary, same PlantUML output — but the CLI has been restructured into subcommands and a handful of behaviors changed. This page is a cheatsheet for SwiftPlantUML users who want to switch over.

If you started with SwiftUMLBridge directly, you don't need this page — see [user-guide.md](user-guide.md) and [reference.md](reference.md) instead.

---

## At a glance

| | SwiftPlantUML | SwiftUMLBridge |
|---|---|---|
| Binary | `swiftplantuml` | `swiftumlbridge` |
| Diagram types | Class only | Class, sequence, activity, state, deps, ER, **component** (7 total) |
| Output formats | PlantUML | PlantUML, Mermaid, Nomnoml, SVG (varies by diagram type) |
| Config file | `.swiftplantuml.yml` | `.swiftumlbridge.yml` |
| Toolchain | Swift 5.x | Swift 6.2 (strict concurrency) |
| Parser | SourceKitten only | SwiftSyntax primary + SourceKitten for declarations |
| Macros / actors / async | Not aware | First-class (`@Observable`, `@Model`, `actor`, `async`, etc.) |
| Library product | `SwiftPlantUMLFramework` | `SwiftUMLBridgeFramework` |

---

## CLI: subcommands replace the top-level invocation

SwiftPlantUML had one command that always produced a class diagram. SwiftUMLBridge groups every diagram type under a subcommand, so the same kind of class-diagram invocation now needs the `classdiagram` token explicitly:

```diff
- swiftplantuml ./Sources/MyLib --output browser
+ swiftumlbridge classdiagram ./Sources/MyLib --output browser
```

Subcommand list:

```
swiftumlbridge classdiagram   # Was the only mode in SwiftPlantUML
swiftumlbridge sequence       # New: call-graph sequence diagrams (--entry)
swiftumlbridge activity       # New: control-flow inside a single method (--entry)
swiftumlbridge state          # New: enum-driven state machines
swiftumlbridge deps           # New: type-level / module-level import dep graphs
swiftumlbridge er             # New: SwiftData / Core Data / GRDB / SQLite.swift ER
swiftumlbridge component      # New: SPM target graph
```

Run `swiftumlbridge <subcommand> --help` for the per-subcommand flag list, or read the [reference](reference.md).

---

## Class-diagram flag map

For the `classdiagram` subcommand, the SwiftPlantUML flag → SwiftUMLBridge flag mapping is:

| SwiftPlantUML | SwiftUMLBridge | Notes |
|---|---|---|
| _positional paths_ | _positional paths_ | Unchanged. Accepts files or directories. |
| `--config` | `--config` | Unchanged. Defaults search to `.swiftumlbridge.yml` (was `.swiftplantuml.yml`). |
| `--sdk` | `--sdk` | Unchanged: adds inferred property types. It added none from 0.3.0 to 1.1.0 (#147). |
| `--exclude <path>` | `--exclude <path>` | Unchanged. Its patterns replace the config file's `files.exclude` rather than adding to it. |
| `--output browser` / `browserImageOnly` / `consoleOnly` | Same values | A PlantUML diagram [too big for planttext.com](reference.md#diagrams-too-big-for-planttextcom) is an error; use `--format svg` or `consoleOnly` there. Otherwise unchanged. |
| _(no format option)_ | `--format <format>` | New. One of `plantuml` (the default), `mermaid`, `nomnoml` or `svg`. The config file's `format` key does the same. |
| `--show-extensions` / `--merge-extensions` / `--hide-extensions` | Same flags | Same three meanings, and `--show-extensions` is still the default. A flag now overrides the config file's `elements.showExtensions`; SwiftPlantUML applied it only when the file left that key out. |
| _(no module support)_ | `--package <Package.swift-dir>` | New module-aware mode. Each type is stamped with its owning SPM target and gets a module stereotype. |
| `--verbose` | `--verbose` | Unchanged. Prints the log on stderr, such as which config file is read. `classdiagram` only. |

---

## YAML configuration

The configuration shape is mostly the same. Rename your file from `.swiftplantuml.yml` to `.swiftumlbridge.yml` and the existing fields keep working. Colour names are read in any case, so SwiftPlantUML's `DarkGray` and `LightBlue` still work:

```yaml
files:
  exclude:
    - "Tests/**"
elements:
  havingAccessLevel:
    - public
    - internal
hideShowCommands:
  - "hide empty members"
skinparamCommands:
  - "skinparam shadowing false"
stereotypes:
  protocol:
    spot:
      character: P
      color: LightBlue
theme: amiga
texts:
  title: "MyLib"
includeRemoteURL: null
```

What's new on top:

- **`format:`** — top-level field, `plantuml` (default), `mermaid`, `nomnoml` or `svg`. Equivalent to passing `--format` on the CLI. Every subcommand except `component` reads it.

What changed:

- **Default `hideShowCommands` / `skinparamCommands`** — same defaults as SwiftPlantUML (`hide empty members`, `skinparam shadowing false`), but the entries are now explicit defaults you can override. Passing an empty list clears them entirely.
- **`theme:`** — still a string, still maps to the bundled PlantUML themes. Unchanged.
- **A file that cannot be used is reported.** A value the tool cannot read, such as `format: Mermaid`, stops a run that names the file with `--config`, with the key at fault, and a `.swiftumlbridge.yml` in the current directory is ignored with a warning. SwiftPlantUML dropped such a file without a word. See [Reference → Configuration File Schema](reference.md#configuration-file-schema).
- **`stereotypes:`** — same shape, but new stereotypes are recognized for macro-detected conformances (e.g. `<<Observable>>`, `<<Model>>`) so you can theme them.

What's gone:

- Nothing intentional. If you find a field that SwiftPlantUML accepted and SwiftUMLBridge silently drops, please file an issue.

---

## Output: PlantUML output is broadly compatible

Class-diagram PlantUML output from SwiftUMLBridge is intended to render identically to SwiftPlantUML's. Differences you may notice:

- **Macro stereotypes**. SwiftUMLBridge surfaces synthetic conformances from macros (`@Observable` → `<<Observable>>`, `@Model` → `<<Model>>`, `@Resolver` → `<<Resolver>>`, etc.) via the `MacroConformanceTable`. SwiftPlantUML predates macros and doesn't emit these.
- **Actor / async**. An `actor` gets its own `<<actor>>` stereotype, and class diagrams show a method's `async` and `throws`. SwiftPlantUML can't distinguish these.
- **Module stereotypes**. When `--package` is used, each type gets a second stereotype with its owning SPM target name (`<<class>> <<Networking>>`). No SwiftPlantUML equivalent.
- **Identifier quoting**. SwiftUMLBridge consistently quotes element names that contain `-`, `.`, or `+` in identifier positions (aliases). Diff-ing against SwiftPlantUML output you may see additional quotes.

---

## API: framework migration

If you embed the framework programmatically (rather than shelling out to the CLI), the import and entry-point have moved:

```diff
- import SwiftPlantUMLFramework
- ClassDiagramGenerator().generateScript(...)
+ import SwiftUMLBridgeFramework
+ ClassDiagramGenerator().generateScript(for: paths, with: .default, sdkPath: nil)
```

The Swift API itself is now Sendable-clean and prefers async/await for IO-bound surfaces (presenters, package describe). See [reference.md § Framework API](reference.md#framework-api) for the current shape.

---

## Where to go from here

- [user-guide.md](user-guide.md) — full walkthrough for every subcommand.
- [reference.md](reference.md) — every flag, every YAML field, every public type.
- [studio-user-guide.md](studio-user-guide.md) — the macOS app that wraps the same engine if you don't want to live in a terminal.
- File an issue if you find a SwiftPlantUML workflow that doesn't have an obvious SwiftUMLBridge equivalent — those are bugs in the migration story.
