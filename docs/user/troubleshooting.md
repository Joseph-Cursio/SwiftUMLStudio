# SwiftUMLBridge Troubleshooting

Common errors and remediation steps for the `swiftumlbridge` CLI, the `swiftumlbridge-action` GitHub Action, and the SwiftUML Studio macOS app. For the full feature reference, see the [User Guide](user-guide.md) and [Reference](reference.md). For things SwiftUMLBridge intentionally does not do, see [Known Limitations in the User Guide](user-guide.md#known-limitations).

---

## Table of Contents

1. [Installation](#installation)
2. [CLI Errors](#cli-errors)
3. [Diagram Quality](#diagram-quality)
4. [GitHub Actions](#github-actions)
5. [Configuration File](#configuration-file)
6. [SwiftUML Studio App](#swiftuml-studio-app)

---

## Installation

### `brew install swiftumlbridge` says "Refusing to load formula … from untrusted tap"

Homebrew 7 refuses a formula from a third-party tap until you trust it. Install by its full name, which adds the tap and trusts the formula:

```bash
brew install Joseph-Cursio/tap/swiftumlbridge
```

### `brew install` fails to compile

The Homebrew formula builds from source. Two requirements must be met on your machine:

- **macOS Sequoia (15) or newer** — the formula gates with `depends_on macos: :sequoia`.
- **Xcode 26+ with the Swift 6.2 toolchain or newer** — required by `SwiftUMLBridge/Package.swift` (`swift-tools-version: 6.2`). The formula gates with `depends_on xcode: ["26.0", :build]`.

Verify with:

```bash
sw_vers -productVersion         # 15.x or 26.x
xcrun swift --version           # Apple Swift 6.2 or later
```

If `swift --version` reports an older toolchain, set `DEVELOPER_DIR` to a newer Xcode and retry:

```bash
sudo xcode-select -s /Applications/Xcode.app
brew reinstall --build-from-source swiftumlbridge
```

### `swiftumlbridge: command not found` after install

Homebrew installs the binary at `$(brew --prefix)/bin/swiftumlbridge`. Confirm that directory is on `$PATH`:

```bash
echo "$PATH" | tr ':' '\n' | grep -F "$(brew --prefix)/bin"
```

If empty, add Homebrew's bin to your shell profile (`~/.zshrc` for zsh):

```bash
eval "$(/opt/homebrew/bin/brew shellenv)"
```

### Build-from-source: `error: package manifest cannot be loaded`

Means the toolchain doesn't understand `swift-tools-version: 6.2`. Same fix as above — install Xcode 26+ and re-run `xcode-select -s`.

---

## CLI Errors

### Sequence/Activity diagram is empty

`--entry Type.method` matches your sources exactly and case-sensitively. If the diagram comes out blank, the entry point string did not resolve. Check:

```bash
# Confirm the type and method names exist verbatim
grep -n "func myMethod" Sources/
```

A method named with a keyword is declared with backticks, as ``func `default`()``. Type it with or without them: `--entry Keyed.default`, or ``--entry 'Keyed.`default`'`` with the backticks quoted for the shell. In 1.1.0 and earlier, only the escaped spelling is found. Either spelling does not work for `self`, `Self`, `init`, `Type` and `Protocol`, which are found only as they are declared: ``func `self`()`` is ``'Keyed.`self`'``, and `Keyed.self` draws an empty diagram, with a warning on stderr that the entry came to no method with a body. `func Type()`, declared without backticks, is `Keyed.Type`.

Pass `--depth 1` first to confirm the entry method itself is being found. If depth-1 returns a single participant, the resolver found the entry — increase depth to expand.

### Sequence diagram is full of `Unresolved: foo()` notes

The static call-graph resolver only resolves these patterns:

- `self.method()` or `Self.method()` — bound to the caller's type
- `TypeName.method()` (uppercase first letter) or `TypeName().method()` — bound to that type
- `TypeName()` — bound to that type, as `init()`
- `TypeName.shared.method()` — bound to the type of `shared`, if its declaration says it. If the source tells nothing of a `shared`, `default`, `standard`, `main` or `current`, that is `TypeName`
- `.make()` — bound to the type expected there, if it is written near the call
- `bareMethod()` (no receiver) — bound to the caller's type

A bare name is a note if it is a closure's, or that of a function outside any type, such as `print()`.

`localVariable.method()`, `parameterName.method()` or `TypeName.make().method()` cannot be resolved without type inference. These calls appear as notes and are not expanded. There is no flag to "fix" this — refactor the call site to one of the resolvable forms, or accept the notes as documentation of indirection.

### A member named with a keyword is not matched with its declaration

A keyword can name a member if it is escaped where it is declared: ``func `default`()``, ``case `default` ``, ``var `default` ``. After a `.`, Swift reads a keyword as a plain name, so `self.default()`, `state = .default`, `case .default:` and `\Book.default` name those members without the backticks. In 1.1.0 and earlier, the parsers read the reference after the dot as `default` and the declaration as `` `default` ``, so:

- a sequence diagram draws `self.default()` but does not follow it into the method's body;
- a state diagram names the case `` `default` `` in its initial edge and `default` in its transitions, and a state property declared ``var `default` `` and assigned through `self.default` is not found;
- an ER relationship whose inverse is written `\Book.default` is drawn twice.

Each reference is now matched with its declaration, so each diagram has what the escaped spelling gives. A sequence diagram still labels the call as written, `default()`, and a state is named as its case is declared, `` `default` ``. In 1.1.0 and earlier, write the reference with the declaration's backticks: ``self.`default`()``, ``.`default` `` and ``\Book.`default` ``.

### `warning: …: a `[` nested more than 10 deep in other `[`` on stderr

The file at that line has a chain of `[`, each inside the one before, more than 10 deep. SwiftParser (since swift-syntax 602) and SourceKit take time that doubles with each `[` in such a chain, so every `[` nested more than 10 deep, and the `]` that closes it, was read as a space. The diagram is still drawn, and everything else in the file is read. Only a type written that deep looks different, with spaces where those brackets were. Brackets in comments and string literals are not counted.

To keep a type's full text, write it with fewer levels, for example through a `typealias` for an inner level.

### `warning: …: code nested more than 256 levels deep` on stderr

The file has code inside more than 256 levels of `(`, `[`, `{`, generic `<` and `#if` at that line and column. SwiftParser stops following nesting there and reads nothing more of the file, so every type, call and import after that point is missing from the diagram. What came before it is drawn. A file nested this deep is usually generated.

To have the rest read, move the deeply nested code to the end of the file or into a file of its own, or split the expression up. In 1.2.0, the rest of the file is left out without a warning. In 1.1.0 and earlier, the command can crash on such a file.

### A diagram never appears for a file with deeply nested arrays

In 1.1.0, a file with a chain of `[`, each inside the one before, such as `[[[…[1]…]]]`, takes time that doubles with each `[` in `classdiagram`, `deps --types`, `sequence` and `component`, where SourceKit reads the file: about 2 s at 24 levels, and minutes past 30. Nothing is printed while it runs. Leave that file out of the paths you pass, or upgrade.

### State diagram says "no candidates found"

The state-machine detector looks for three signals in your source. It needs the first two and code of the type that assigns the property a case; without the third, the candidate has low confidence.

1. An `enum` with **no associated values** (cases are pure states).
2. A property somewhere else typed as that enum.
3. A `switch` against the property that **assigns the property** in one of its arms (`self.state = .next`), or gives its new value (`self.state = switch self.state { case .idle: .next … }`). A switch over a parameter with the property's name doesn't count, unless the parameter is `inout`.

Run with `--list` to see what was found at each confidence level:

```bash
swiftumlbridge state Sources/ --list
```

If nothing is found, check that the property is assigned a written case, as in `state = .next` or `state = isReady ? .next : .failed`, and not only directly in an initializer, which sets the first state; that the property's type is the enum's plain name, not an optional; and that the paths you pass include the files with the enum and the property, if they aren't in the file that assigns it. [detection.feature](../../SwiftUMLBridge/Specs/Features/state/detection.feature) lists what is found and what isn't.

If a candidate is reported at medium confidence, its property has no written type: write `var state: Light = .red` rather than `var state = Light.red`. If it is reported at low confidence, the heuristic found signals 1 and 2 but no assignment it can tell the starting state of: none is under a `case` of a `switch` over the property, or each comes after the property was given a value that isn't a written case, such as `state = next()`. Either write one that is, or render the partial machine with `--state HostType.EnumType` anyway.

### `swift package describe failed` from `classdiagram --package` or `component`

The CLI shells out to `swift package describe --type json`. The directory you passed to `--package` must:

- Contain a top-level `Package.swift`.
- Build successfully in isolation — try `swift build --package-path <dir>` first to surface the real error.

### `The file “MyPackage” doesn’t exist.` from `--package ../MyPackage`

Fixed in 1.2.0. On 1.1.0 and earlier, `classdiagram`, `deps` and `component` fail on a relative `--package` path that climbs above the current directory, even though the directory and its `Package.swift` exist. `--package ..` does not fail, but it reads the package around the current directory, which inside a nested package is the nested one. Pass an absolute path instead:

```bash
swiftumlbridge component --package "$PWD/../MyPackage"
```

A directory that really is missing now fails with `--package ../MyPackage: no such directory`, naming the path as you typed it.

### `component --package` hangs with no output and no error

Fixed in the release after 1.0.0. On 1.0.0 and earlier there are two distinct hangs, both of which look identical from the outside — the command sits there indefinitely and never prints anything.

**Waiting on SwiftPM's build lock.** SwiftPM locks its scratch directory for the length of a command, and the CLI used to run `swift package describe` against the target package's own `.build`. Pointing it at a package another SwiftPM process is already using — most commonly *the package you are currently building or testing from* — meant queueing behind that lock forever.

- **On a current version**: nothing to do. The CLI now runs with `--scratch-path` set to a private temporary directory, so there is no shared lock to contend for. Dependency resolution still reads the shared package cache, so this costs no re-cloning.
- **On 1.0.0**: stop the other `swift build` / `swift test` first, or copy the package elsewhere and point `--package` at the copy.

**Filling the output pipe.** The CLI waited for the subprocess to exit before reading its output. Once `swift package describe` writes more than the pipe buffer holds (~64KB on macOS), the child blocks writing into a pipe nobody is draining while the parent blocks waiting for a child that cannot proceed. This scales with source-file count — a package with a few thousand sources triggers it; most packages never produce enough output to notice.

- **On a current version**: fixed — both pipes are drained concurrently before the wait.
- **On 1.0.0**: there is no workaround short of upgrading.

### `component --package` exits with "timed out"

A watchdog kills `swift package describe` after 300 seconds and throws `ReadError.timedOut`, so an unrecoverable hang surfaces as an error rather than a stall. The limit is set far above any honest run, so hitting it means something is genuinely stuck rather than slow. Check, in order:

- Another SwiftPM process holding a lock on the package (see above) — on a current version this should no longer be possible, so it suggests a different lock.
- A first-time dependency resolve cloning over a slow or unreachable network. Run `swift package resolve --package-path <dir>` once by hand to warm the cache, then retry.
- A wedged toolchain — `swift package describe --type json --package-path <dir>` run directly will hang the same way if so.

### `er` exits with "no entities discovered"

The ER extractor recognizes four stacks (see [User Guide → Generating ER Diagrams](user-guide.md#generating-er-diagrams)). If you run `swiftumlbridge er Sources/` and get an empty result, none of the inputs matched a signal:

- SwiftData expects `@Model` class declarations.
- Core Data expects a `.xcdatamodeld` bundle, not a `.xcdatamodel` file.
- GRDB expects `FetchableRecord` / `PersistableRecord` (or related) conformance.
- SQLite.swift expects `Table("name")` values with `Expression<T>("col")` columns.

Each of these may be written with its framework's module, as `@SwiftData.Model` or `GRDB.FetchableRecord`. With any other module, as `@MyKit.Model`, it is not that framework's, and is not read.

If you have a mixed project, point `er` at every relevant root in one invocation — the entities and relationships are merged into a single diagram.

### `classdiagram` exits with "No Swift files were found"

The paths or the package you passed, filtered by the config's `files.include` / `files.exclude` and any `--exclude` flags, left nothing to parse. Check, in order:

- **`files.include` matches nothing.** The patterns are globs relative to the **current working directory**, not the config file's directory or a positional path, and once any are set the positional paths are ignored (see [Positional paths are ignored](#positional-paths-are-ignored)). Run from the directory the patterns were written for.
- **An exclusion covers everything.** `--exclude` replaces the config's `files.exclude` rather than adding to it, and either one removes a file even when `files.include` selects it.
- **The path is wrong.** A warning above the error, such as `warning: Sorces: no such file or directory`, names each path to nothing.
- **With `--package`, the patterns are for another directory.** They start at the current working directory there too, not at the package. The package's test targets are never read.
- **The path holds no Swift files.** Only `.swift` sources are collected; hidden directories and package bundles are skipped.

Before this was an error, the same run printed a diagram of every Swift file under the working directory — the files the filters had just ruled out.

### `The diagram is too big for planttext.com`

A PlantUML diagram goes to planttext.com inside the web address, and one longer than 8,000 characters isn't opened. Nothing was sent. Any of these gets you the diagram:

- `--format svg` draws it on your Mac, at any size. `state` and `er` have no SVG; use `--format mermaid` there, which opens at mermaid.live.
- `--output consoleOnly > diagram.puml` saves the PlantUML, for a local PlantUML install.
- Fewer files, or the settings under [Diagram is too busy](#diagram-is-too-busy), make the diagram smaller.

Up to v1.2.0 the browser opened an address of any length.

---

## Diagram Quality

### `async` and `throws` are missing from member labels in class diagrams

Up to v1.2.0, only PlantUML shows them. Later versions show them in every format, after the method's name. A method marked `rethrows` or `throws(Failure)` is labelled `throws`.

### Diagram is too busy

In order of impact:

1. `--public-only` (deps, classdiagram via config) — drop internal/private types.
2. `--hide-extensions` or `--merge-extensions` (classdiagram) — strip or fold extensions.
3. `.swiftumlbridge.yml` filters — `elements.exclude` for type patterns, `files.exclude` for paths.
4. `--exclude` flags — same as #3 but ad-hoc.
5. Configure `relationships.inheritance.exclude` or `relationships.realize.exclude` (the two are pooled) to drop noisy protocols like `Codable` / `Hashable`.

### Mermaid component diagram looks like a flowchart, not UML components

Expected. Mermaid has no dedicated component-diagram dialect, so `swiftumlbridge component --format mermaid` emits a `flowchart TD` with one subgraph per component. Use PlantUML output if you need the canonical UML component syntax.

### Deps graph shows a cycle I can't find

The cycle annotation lists every participating node. In PlantUML output, look for the trailing `note as CyclicDependencies` block; in Mermaid, look for `style <Node> fill:#ffcccc` directives; in Nomnoml, look for the `[<warning> <Node>]` lines above the edges. The cycle exists in the directed graph — trace forward from any annotated node and you'll close it within the listed set.

---

## GitHub Actions

### `swiftumlbridge-action` exits 1 with "requires a macOS runner"

The action only runs on macOS — the Bridge depends on SourceKit, which doesn't ship on Linux. Change your job to `runs-on: macos-latest` (or `macos-26` for matching the Studio app's target).

### Smoke test fails: `error: package manifest cannot be loaded` on `macos-latest`

The `macos-latest` runner still ships Xcode pinned to the runner's image, and Swift 6.2 may not be the default toolchain. Add `maxim-lobanov/setup-xcode@v1` to ensure the latest stable Xcode:

```yaml
- uses: maxim-lobanov/setup-xcode@v1
  with:
    xcode-version: latest-stable
- uses: Joseph-Cursio/swiftumlbridge-action@v0.1.0
  with:
    command: classdiagram
    args: Sources --output consoleOnly
```

### First run takes 5-10 minutes; subsequent runs are still slow

The action shallow-clones the SwiftUMLBridge repo at the requested tag and runs `swift build -c release` on a cold cache. Cache hits restore the compiled binary near-instantly. If subsequent runs are also slow, the cache isn't restoring — check the action's logs for the "Restore swiftumlbridge cache" step. The cache key is `swiftumlbridge-v1-<version>-<os>-<arch>`; bumping the `version` input invalidates it.

---

## Configuration File

### `.swiftumlbridge.yml` is not picked up

The CLI looks for the config file in this order:

1. The path passed via `--config <path>`.
2. `.swiftumlbridge.yml` in the **current working directory** (not the `--package` directory, not the directory of the first positional path).
3. Built-in defaults.

If you run `swiftumlbridge` from a parent directory and the config lives elsewhere, pass `--config` explicitly.

### Positional paths are ignored

When `files.include` patterns are defined in the config, they take precedence over positional `<paths>...` arguments. Either remove `files.include`, pass `--config /dev/null` to bypass the config, or update the include patterns.

### `Error: --config …: invalid value at …` or `warning: ignoring .swiftumlbridge.yml: …`

A value in the file cannot be read, and the message names its key. Common causes:

- A value in the wrong case outside the colours: `format: Mermaid`, `lineStyle: Dashed` and `havingAccessLevel: [Public]` must be lower case (`mermaid`, `dashed`, `public`). Colour names are read in any case.
- A hex colour, such as `lineColor: "#FF0000"`. Use a colour name.
- A relationship `style` without all of `lineStyle`, `lineColor` and `textColor` (`missing key 'lineColor' in relationships.inheritance.style`), or a stereotype `spot` without both `character` and `color`.
- A key written twice (`duplicated key(s): 'theme'`).

A file named with `--config` stops the run with exit code 1. A `.swiftumlbridge.yml` found in the current directory is ignored with the warning, and the diagram uses the defaults. On 1.1.0 and earlier, both were dropped without a message and the run exited 0; `log show --predicate 'subsystem == "name.JosephCursio.SwiftUMLBridge"'` shows the reason there.

### A setting in the config file has no effect

A key the schema does not have is ignored, with no message. Check the spelling against [Reference → Configuration File Schema](reference.md#configuration-file-schema). Common typos:

- `format` (top level) — not `outputFormat`.
- `elements.showExtensions: merged` — not `mergeExtensions: true`.
- `relationships.inheritance.exclude` — not `excludeInheritance`.

---

## SwiftUML Studio App

### Component Diagram row is grayed out

Component diagrams require a Swift Package context. Use **File → Open Package…** to point Studio at a `Package.swift` directory; the Component row activates once a package is loaded.

If you are running the **App Store build**, the row cannot be activated at all — see the next entry.

### The "Open Package…" button is missing (App Store build)

Loading a Swift Package shells out to `swift package describe`, and the App Sandbox forbids subprocesses, so the App Store build hides the button rather than offering an action that would always fail. Everything downstream of a loaded package is unavailable there too: Component diagrams, the Modules dashboard section, and module-grouped class-diagram layout.

Use the direct download build, or generate package-scoped diagrams with the CLI's `--package` flag. See [Studio User Guide → App Store and Direct Download Builds](studio-user-guide.md#app-store-and-direct-download-builds).

### Properties show without a type

In a class diagram, a stored property with no written type, such as `let items = [Item]()`, shows with no type unless its type is inferred, which takes typechecking the file against the macOS SDK. Only the CLI's `classdiagram --sdk "$(xcrun --show-sdk-path -sdk macosx)"` does that (see [User Guide → Using an SDK Path](user-guide.md#using-an-sdk-path)). Studio does not, in either build. Explicit type annotations are unaffected, so annotating the declaration is the in-app fix.

With `--sdk`, a property whose type is declared in another file still shows with no type, as each file is typechecked alone.

### Studio asks for permission before rendering PlantUML

Expected on first use, and again after a decline or after turning the Settings toggle off, in both builds. PlantUML has no local renderer: previewing one uploads the generated markup to planttext.com, a third-party service. Until you agree, the preview shows a card instead of the diagram, and Studio remembers your answer — **Preview with planttext.com** sends it, **Use Mermaid Instead** switches to Mermaid, which renders locally. Only a PlantUML preview asks — including one Studio falls back to when the selected format can't draw the diagram; Mermaid, Nomnoml, and SVG previews render locally. To change your answer later, use **Render PlantUML previews with planttext.com** in **Settings…** (⌘,). See [Studio User Guide → PlantUML Sends Your Diagram Source to a Third Party](studio-user-guide.md#plantuml-sends-your-diagram-source-to-a-third-party).

### Diagram preview is blank but the source pane shows markup

The preview pipeline differs by format:

- **PlantUML** — rendered by planttext.com via WebView. This is the only format that needs the network: with no connection the preview stays blank while the Markup tab still shows the source. (Before you allow the upload, the preview shows the consent card rather than a blank pane. A diagram too big for a web address shows **Too Big for planttext.com**, and nothing is sent: use **Use SVG Instead**, or choose fewer files.)
- **Mermaid, Nomnoml** — rendered via WebView from JavaScript bundled into the app. These work offline; there is no CDN fallback, so a blank preview here means a WebKit asset failure (rare) rather than a network problem. Check the in-app log for a missing `mermaid.min.js`, `nomnoml.js`, or `graphre.js`.
- **Native SVG / Canvas** (class / sequence / activity / dependency / state / component) — rendered locally. A blank preview here means the layout pass found no nodes, which usually indicates an upstream extraction failure rather than a render bug.

### "Restore Purchases" doesn't reactivate my Pro subscription

Studio reads StoreKit 2 transactions directly. Confirm you're signed into the same Apple ID that purchased the subscription (System Settings → Apple ID → Media & Purchases). If you're using a sandbox/test account, switch to your production Apple ID before invoking Restore.

### Architecture Change Tracking shows no snapshots

Change Tracking compares the current parse against earlier saved snapshots. On a brand-new project there is no baseline, so the tab shows an empty state until you save your first snapshot via **File → Save Snapshot**.

---

## Still stuck?

- Run `classdiagram` with `--verbose` to see the log on stderr, including which config file is read.
- File an issue with the failing command, full output, and the smallest source file that reproduces the problem.
