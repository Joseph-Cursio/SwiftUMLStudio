# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

This repository contains two related products built around the same diagram-generation engine:

- **SwiftUMLBridge** — a Swift-native CLI (`swiftumlbridge`) and Swift Package that generates architectural diagrams from Swift source. A modern, Swift 6 evolution of SwiftPlantUML with support for actors, async/await, macros, and multi-format output.
- **SwiftUMLStudio** — a macOS SwiftUI application that embeds SwiftUMLBridge and provides an interactive workspace with persistent snapshots, native-canvas rendering, architectural insights, and a paid (StoreKit) tier.

**Status (2026-11)**: v1.2.0 shipped 2026-11-06 (tag + GitHub release, Bridge and Studio together), after v1.1.0 on 2026-08-16 and v1.0.0 on 2026-05-11. M0–M12 and M15 are complete. M13 and M14 are partially done — the sandboxing audit landed and the public tap `Joseph-Cursio/homebrew-tap` is at v1.2.0, but the App Store submission and the announcement are outstanding. See PRD §9.2 for the exact split. Everything since v1.2.0 sits in `CHANGELOG.md`'s `[Unreleased]`, awaiting **the next release cut** — `homebrew/README.md` documents the procedure. Not started: M16 (DOT/GraphViz emitter), M17 (macro expansion fidelity). See `docs/internal/SwiftUML Studio PRD.md` for the canonical spec — sections 5 (Bridge) and 6 (Studio) — and `CHANGELOG.md` for shipped scope.

## Build & Test Commands

### macOS Studio app (Xcode project)

```bash
# Build
xcodebuild -scheme SwiftUMLStudio -destination 'generic/platform=macOS' build

# Run all tests
xcodebuild test -scheme SwiftUMLStudio -destination 'platform=macOS,arch=arm64'

# Run a single unit test
xcodebuild test -scheme SwiftUMLStudio -destination 'platform=macOS,arch=arm64' \
  -only-testing:SwiftUMLStudioTests/SwiftUMLStudioTests/<TestName>

# Run a single UI test
xcodebuild test -scheme SwiftUMLStudio -destination 'platform=macOS,arch=arm64' \
  -only-testing:SwiftUMLStudioUITests/SwiftUMLStudioUITests/<TestName>
```

Without a "Mac Development" signing certificate for the project's team, every
`xcodebuild test` above fails at the signing step before running a single test.
Append the same flags CI uses to work around it:

```bash
CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO
```

### SwiftUMLBridge package (CLI + framework)

```bash
# Build & test the package directly (faster iteration than xcodebuild)
swift build --package-path SwiftUMLBridge
swift test  --package-path SwiftUMLBridge

# Run the CLI from a checkout
swift run --package-path SwiftUMLBridge swiftumlbridge classdiagram <paths...>
```

- **Studio target platform**: macOS 26.2+, `SDKROOT = macosx`
- **Bridge target platform**: macOS 15+ (per `Package.swift`). Lower than Studio because nothing in the Bridge requires macOS 26 — kept at 15 so the CLI and the package still run on Sequoia hosts. CI no longer runs on macOS 15: the deployment target still makes the compiler reject newer APIs used without `#available`, but nothing runs the tests there.
- **Swift toolchain**: Swift 6.0 strict concurrency enabled across all targets
- **Bundle ID**: `name.JosephCursio.SwiftUMLStudio`
- **Build configs**: `Debug` / `Release` (direct distribution, unsandboxed) plus `AppStoreRelease`, which defines `APP_STORE_BUILD` and enables App Sandbox. The flag gates every subprocess/`dlopen` path — SourceKit typename supplementation and `Open Package…` are both disabled under it (see M14 in `CHANGELOG.md`).
- **Checks run locally; GitHub CI is manual-only.** No push or PR starts CI, and `main` requires no checks, so nothing on GitHub stops an untested merge. Before merging a branch, run on it: `swiftlint lint`, `swift test --package-path SwiftUMLBridge`, and the Studio tests (`-only-testing:SwiftUMLStudioTests` leaves out the UI tests, which take over the screen).
- **To run CI by hand**, for example before a release: `gh workflow run CI --ref <branch>`. `.github/workflows/ci.yml` builds and tests the Bridge and the Studio app, unsigned, on the `xcode-27` runner with the newest stable Xcode 27. CI became manual in December 2026 because jobs were often cancelled with no runner free. The runner is a preview image: the GA images stop at Xcode 26.6 / Swift 6.3, so move to the GA image with Xcode 27 when one ships. It's a standard GitHub-hosted runner, free because the repo is public. Ask before making the repo private or moving a job to a larger runner (such as `xcode-27-xlarge`): either one makes the minutes billable.

## Architecture

### Three-Layer Engine (SwiftUMLBridge)

```
Parsing Layer  →  Model Layer  →  Emitter Layer
SourceKitten      Language-       PlantUML /
SwiftSyntax       agnostic AST    Mermaid.js /
                  + graphs        Nomnoml
```

1. **Parsing Layer** (`SwiftUMLBridge/Sources/SwiftUMLBridgeFramework/Parsing/`) — wraps SourceKitten and SwiftSyntax to extract Swift declarations, call graphs, control flow, and import edges. Must track each Swift toolchain release.
2. **Model Layer** (`Model/`) — language-agnostic representation of types, relationships, call graphs, control-flow graphs, and SwiftData ER models.
3. **Emitter Layer** (`Emitters/`) — format-specific emitters. Adding a new output format requires only a new emitter implementation. The Studio app additionally consumes the model layer through native SwiftUI / Core Graphics renderers, bypassing string emission.

The **CLI** (`swiftumlbridge`) is a thin wrapper over the framework using `AsyncParsableCommand`. The **macOS Studio app** embeds the same framework as a Swift Package dependency.

### CLI Commands

```
swiftumlbridge classdiagram [paths...] [--format plantuml|mermaid|nomnoml|svg] [--output browser|browserImageOnly|consoleOnly] [--package <Package.swift dir>]
swiftumlbridge sequence    --entry <Type.method> [paths...] [--depth n]
swiftumlbridge activity    --entry <Type.method> [paths...]
swiftumlbridge state       [paths...] [--list | --state HostType.EnumType]
swiftumlbridge er          [paths...]                  # SwiftData / Core Data / GRDB / SQLite.swift
swiftumlbridge deps        [paths...] [--modules] [--types] [--public-only] [--exclude <pattern>] [--package <Package.swift dir>]
swiftumlbridge component   --package <Package.swift dir> [--include-test-targets]
```

### Studio App Layout (`SwiftUMLStudio/`)

- **Modes** (`AppMode.swift`): `explorer`, `developer` — toggled via the toolbar's Picker. Explorer is the default for new users; Developer exposes the three-pane workspace, file browser, format picker, and per-mode controls.
- **State**: `@Observable DiagramViewModel` (`DiagramViewModel.swift`, `DiagramViewModel+Generation.swift`)
- **Persistence**: SwiftData via `PersistenceController`, `DiagramEntity`, `ProjectSnapshot`, `SnapshotManager`
- **Rendering**: native `NativeDiagramView` / `NativeSequenceDiagramView` / `NativeActivityDiagramView`; WebView fallback (`DiagramWebView`, `MermaidHTMLBuilder`, `NomnomlHTMLBuilder`)
- **Subscription / paywall**: `SubscriptionManager` (StoreKit 2), `SubscriptionProviding`, `FeatureGate`, `PaywallView`, `Configuration.storekit`
- **Insights**: `ProjectAnalyzer`, `InsightEngine`, `SuggestionEngine`, `SuggestionDispatcher` surfaced through `ProjectDashboardView` and `ArchitectureDiffView`

### Key Dependencies

| Dependency | Role |
|---|---|
| SourceKitten | Swift AST parsing (declarations, types) |
| swift-syntax / SwiftParser | Call graph + control flow extraction (M5 primary parser) |
| swift-argument-parser | CLI |
| Yams (6.0+) | YAML config parsing |
| SwiftData | Studio persistence |
| StoreKit 2 | Studio subscriptions |
| WebKit | Studio diagram fallback |

## Testing

- **Unit tests** use the **Swift Testing** framework (`import Testing`, `@Test`, `#expect`, `#require`). Do not use XCTest for new unit tests.
- **UI tests** use XCTest (`SwiftUMLStudioUITests`).
- The Bridge package has three test targets — `SwiftUMLBridgeFrameworkTests` (the framework), `SwiftUMLBridgeCLITests` (the `swiftumlbridge` executable's argument surface) and `SwiftUMLBridgeSpecs` (Gherkin scenarios in `SwiftUMLBridge/Specs`; see its README and STEPS). All run via `swift test --package-path SwiftUMLBridge`.
- Coverage targets: ≥ 80% for the Bridge package, ≥ 70% for the Studio app (including UI tests). Bridge currently sits ~89%.

## Conventions

- Follow `.swiftlint.yml` — fix violations rather than disabling rules. It lists only this project's paths and takes every rule from the shared `../SwiftLintConfig/.swiftlint.yml`, so clone SwiftLintConfig beside this repo and change rules there, never here. Identifier names should be 3+ chars (`database` not `db`). Run `swiftlint lint` from the repo root. The shared config's analyzer rules run only under `swiftlint analyze --compiler-log-path <log of a clean build> --only-rule <rule>`, one rule at a time.
- Compiler warnings are build errors, set in both `Package.swift` (`.treatAllWarnings(as: .error)`) and the Xcode project (`SWIFT_TREAT_WARNINGS_AS_ERRORS`). Fix the warning; don't turn the setting off or silence the warning to get a build through.
- Make small, focused commits — one logical change per commit. Each commit should build cleanly and pass tests before the next.
- Use the task list (`TaskCreate` / `TaskUpdate`) for multi-step work.
