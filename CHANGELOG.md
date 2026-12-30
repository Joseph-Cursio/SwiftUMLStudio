# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). This file covers both the **SwiftUMLBridge** package (CLI + framework) and the **SwiftUMLStudio** macOS app.

---

## [Unreleased]

### Added — Bridge (API)

- **`SourceReadNotices.collector`, a task-local `SourceReadNoticeCollector`,
  gives one run the notices its own parses find.** Bound around a run, it gets
  that run's notices, and the process-wide list that `drain()` reads gets
  none. A parse on a `ParsingStack` thread records into it too. A detached
  task takes no task-locals, so a run that starts one binds the collector
  inside. Without a collector, notices go to the process-wide list as before,
  which the CLI still drains.
- **`SourceReadNotices.Kind` says what a notice is about** (#307):
  `.restOfFileUnread` or `.bracketsReadAsSpaces`. `Kind(notice:)` reads it
  from a notice's text, which is still a `String`.

### Changed — Bridge and Studio (build)

- **Compiler warnings are errors.** `Package.swift` gives every Bridge
  target `.treatAllWarnings(as: .error)`, and the Studio project sets
  `SWIFT_TREAT_WARNINGS_AS_ERRORS` and `GCC_TREAT_WARNINGS_AS_ERRORS` in
  all three configurations, so a warning now fails the local build and
  CI. A clean build of each had no warnings. SwiftPM ignores warning
  settings for a package built as a dependency, so a project that depends
  on SwiftUMLBridge still builds when a newer compiler adds a warning.
  Notes from Xcode's App Intents metadata tool are not compiler warnings
  and do not count.
- **SwiftLint runs 88 more opt-in rules: 92 in all, plus two analyzer
  rules.** 61 already passed, such as `first_where`, `toggle_bool` and
  `unhandled_throwing_task`. The other 27 each needed up to ten fixes in
  the code, one commit per rule; none is disabled inline. Notable fixes:
  `ExtensionVisualization.none` is now `.hidden` (see the breaking-API
  entry), `LayoutGraphBuilder` is a caseless enum, two long SwiftUI bodies
  are split into named parts, and the UI tests launch the app per test
  instead of holding an implicitly unwrapped `app`. `capture_variable` and
  `typesafe_array_init` run under `swiftlint analyze`. Three rules stay off,
  each with a written reason: `async_without_await` (its remaining hits are
  fixtures that are async on purpose), `prefixed_toplevel_constant`, and
  `private_subject` (ViewInspector's `InspectionEmissary` needs a visible
  subject).
- **SwiftLint takes its rules from the shared SwiftLintConfig.**
  `.swiftlint.yml` now lists only this project's paths and inherits every
  rule from `../SwiftLintConfig/.swiftlint.yml`, so linting needs that
  repository cloned beside this one; the rule list above and
  `SwiftUMLBridge/.swiftlint.yml` are gone. The code is changed to meet
  the shared rules (trailing commas, sorted imports, one type per file,
  wrapped arguments and the like) without changing what it does.

### Changed — Bridge (API, breaking)

Four public names are renamed, and one initializer's parameters reordered, to
satisfy SwiftLint rules. Three names passed only because the Bridge's own
config loosened `identifier_name`, and the Bridge now lints with that rule as
SwiftLint ships it; one broke the opt-in `discouraged_none_name`, and the
initializer `function_default_parameter_at_end`. Swift code that uses the old
names or order must change; config files, the CLI, and the diagrams it writes
do not.

- **`DependencyEdge.to` is `toNode`, and `ComponentDependency.to` is
  `toComponent`**, initializer labels included. Each keeps `from`, and names
  its far end as `StateTransition.toState` and `ERRelationship.toEntity`
  already do. `DependencyEdge.fromModule` and `toModule` are unchanged.
- **`Theme.__directive__(String)` is `Theme.directive(String)`.** A config
  file's `theme:` string is still read as text and wrapped in this case. The
  reference had documented a `theme: "__directive__(\"…\")"` config form,
  which wrote `!theme __directive__(…)`, naming no theme. It now says
  the value goes after `!theme` as written, so a hosted theme is
  `theme: "hacker from https://example.com/themes"`.
- **`ExtensionVisualization.none` is `ExtensionVisualization.hidden`.** Beside
  an `ExtensionVisualization?`, such as `ElementOptions.showExtensions`, `.none`
  reads as nil, the default, which draws every extension rather than hiding
  them; a test had already had to write `.some(.none)`. The raw value stays
  `"none"`, so `showExtensions: none` in a config file is unchanged.
- **`NodeCompartment.init(title:items:)` is `init(items:title:)`** (#285), so
  the defaulted `title` comes last. A call that passes only `items` is
  unchanged; one that passes a title writes it after the items.

### Changed — Bridge (test infrastructure)

- **State-machine detection is specified by scenarios that run as tests**
  (#301). `SwiftUMLBridge/Specs/Features/state/detection.feature` says in
  Gherkin which enum-and-property pairs are candidates, at what confidence,
  and with which states, transitions, triggers and guards. The new
  `SwiftUMLBridgeSpecs` target runs each scenario against
  `StateMachineGenerator`, so `swift test` fails when one stops being true.
  `@undecided` marks behaviour that may not be what should happen, and
  `@wip` a known bug, each with its issue. The target uses
  [SwiftGherkin](https://github.com/Joseph-Cursio/SwiftGherkin); the
  framework and the CLI don't. The user guide now says what medium and low
  confidence mean, and the troubleshooting page no longer says medium means
  there is no `switch`.
- **Class diagram relationships are specified the same way** (#321).
  `SwiftUMLBridge/Specs/Features/class/relationships.feature` says which
  inheritance, conformance, extension and nesting arrows a class diagram
  draws, as PlantUML and Mermaid text, and what the extension settings,
  excludes, labels and styles change.
- **So are sequence calls, SwiftData entities and the choice of files**
  (#321). In `SwiftUMLBridge/Specs/Features`, `sequence/calls.feature` says
  which calls a sequence diagram has and which type each goes to,
  `er/entities.feature` which attributes and relationships an ER diagram
  has, and `files/exclude_paths.feature` which files the paths and
  `files.include` / `files.exclude` leave in. Writing them turned up bugs,
  which are `@wip` scenarios, and open questions, which are `@undecided`
  (#336–#343).
- **A page says what the project is for, and what is missing** (#366).
  `SwiftUMLBridge/Specs/OUTCOMES.md` lists ten things someone should be able
  to do, the features that serve each, what falls short, and what to work on
  next. Eight new features cover activity, dependency and component diagrams,
  what is in a class diagram's boxes, and ER diagrams of Core Data, GRDB and
  SQLite.swift. Writing them turned up more bugs and questions (#367–#397).
- **Wall-clock time limits are checked only off CI** (#237). Eight limits
  in `SupertypeEdgeKindCertaintyTests`, `AliasSpelledExtensionScopeTests`
  and `NestedSquareBracketTests` read the wall clock, which counts time
  spent waiting for a core, so a busy shared runner failed them with the
  code unchanged, as PR #259's first run did. They now go through
  `WallClockLimit.expect`, which skips the limit when `CI` is set, as
  GitHub Actions sets it. The rest of each test still runs there. Locally
  the limits still apply, so a cost that explodes is still caught before a
  push, though a busy machine can still fail them. The three limits that
  read the thread's CPU clock count no waiting and stay on CI.
- **Those limits now read a thread's CPU clock, and run on CI again**
  (#237). The five in `SupertypeEdgeKindCertaintyTests` and
  `AliasSpelledExtensionScopeTests` read the test thread's CPU clock, and
  the three class-diagram limits in `NestedSquareBracketTests` read the
  parsing thread's, timed inside `ParsingStack.run`, since the parse runs
  on a thread of its own. Both go through the new `ThreadCPUClock`. They
  passed under 64 busy loops at a load average of 64, and with the `[` cut
  turned off seven of the eight 20-deep shapes still failed, at 5.7 to
  64 s of CPU. SourceKit works on threads of its own, which no thread clock
  sees, so a new `sourceKitTime` case keeps a wall-clock bound, 10 s, on
  the shape that doubles in SourceKit alone, 26 deep: 27 s uncut, under
  0.1 s cut. It is the only limit left on `WallClockLimit`, so off CI only.
- **A test now shows that writers with a module read the shared memo**
  (#238). The memo is the `SharedLookup` that `TypeLookup.typeWithSureKind`
  keeps for the text formats. Only `memoShapeWithModule` covered these
  writers, and it checks the memo's shape, which is the same whether
  anything reads it or not. So turning off any of the three reads for them
  (finding the memo, its kept answer, or whether every candidate comes to
  a protocol) passed the whole suite. These reads change no diagram, only
  the time spent.
  `answerIsReadWithModule` and `everyIsReadWithModule` in
  `NearestDirectoryMemoTests` plant a wrong value and see it come back, as
  the tests for writers without a module already did. Each of the three
  changes now fails at least one of them. Two older gaps, which applied to
  every writer, are closed as well. The new `notEveryIsRead` reads back a
  planted `.notEvery`, where only `.every` had been planted. The answer
  tests now plant an unsure answer, so returning a kept answer as sure
  fails them.

### Fixed — Bridge

- **An ER diagram draws SwiftData relationships as SwiftData has them**
  (#341). A model in another file wasn't recognised, nor was `[Book]?`,
  `Library.Author`, a typealias or `Author!`, and with `@Relationship` some
  gave a line to an entity such as `[Book]`, which Mermaid can't read. Two
  properties that are inverses are now one line, also if both have
  `@Relationship`, or if neither names the other and SwiftData finds the
  inverse by itself. Its ends say how many each side holds, so the `books` of
  an `Author?` is `Author |o--o{ Book`. Relationships that share a name are no
  longer taken for one. In Mermaid, a relationship called `to`, `one`, `many`,
  `style` or `class` is now in quotes, without which Mermaid rejects the
  whole diagram.
- **An ER diagram has the SwiftData properties whose type isn't written**
  (#340). `var pages = 0`, `var tags = [String]()` and
  `var code = Catalog.Code()` were left out without a word, and with
  `@Relationship` so was the relationship. The initial value now tells the
  type: a literal, a call to a type's name, `as`, simple arithmetic, a case of
  an enum, or a constant such as `Date.now`. If it doesn't, as with
  `makeCode()`, the property is drawn as `Any`. A model inside a class or
  another model is drawn too. `URL(string:)` and a few more initializers now
  give an optional, and `Set([1])` a `Set<Int>`, not a `Set`. In Mermaid, a
  name in backticks, such as `` `default` ``, is written without them, as
  Mermaid rejects them.
- **Without `--package`, a class diagram finds the type of a name written
  through its module.** `class Sub: ModA.Foo` drew an edge to a new, empty
  `ModA.Foo` in the text formats and none in SVG, and `extension ModA.Foo` was
  drawn as an extension of a type outside the diagram, since no file had a
  module. Where such a name means nothing else, the folder right after
  `Sources` in a package now stands in for the module: `ModA.Foo` is the `Foo`
  in `Sources/ModA`, when the file imports ModA or is in it and can see that
  `Foo`. The edge ends on `Foo`, and so does that of a typealias the file's own
  target declares for it. OpenAPIKit gains 54 edges this way, such as those of
  its `OpenAPIKit30.OpenAPI` extensions. Only a folder with a `Package.swift`
  beside its `Sources` counts, so an Xcode project's groups are not taken for
  modules. It is read only where no type was found, so no other edge moves. A
  target whose folder has another name still needs `--package`, and so does
  merging `extension ModA.Foo` into `Foo` with `--merge-extensions`.
- **Without `--package`, a class diagram no longer joins source code to a
  test's type** (#302). A type from a package that wasn't read ended its edges
  on a test's type of the same name: `extension ASN1ObjectIdentifier` in
  swift-certificates's `Sources` is of swift-asn1's type, but read together
  with swift-crypto it was drawn as one of the `ASN1ObjectIdentifier` in
  swift-crypto's `Tests`. A name written in a `Sources` folder no longer means a
  type in a package's `Tests` folder, unless its file imports `XCTest`,
  `Testing`, or a module of the package's own named for a folder the type is
  in. So `--merge-extensions` no longer adds such an extension's members to the
  test's box. Nor is a test's typealias followed from there, in sequence and
  activity diagrams and `deps --types` too. Only SwiftPM's layout is read this way, a
  `Tests` with a `Sources` beside it that a file was read from.
- **A PlantUML diagram too big for a web address no longer opens
  planttext.com.** The address holds the whole diagram, and the CLI opened
  one of any length: a class diagram of Vapor makes 31,000 characters. Past
  8,000, the length that RFC 9110 recommends everything support, the command
  now opens nothing, sends nothing, says what to use instead and exits with
  status 1. `BrowserPresenter` logs an error and returns.
  `PlantTextURL.url(for:as:)` is new: it makes the address, or throws
  `TooLong`. A class diagram of a whole library is usually over the limit,
  so a script that runs `classdiagram` with the default output may now fail;
  `--format svg` draws it locally.
- **State diagrams read `self?.phase = .running` and cases that a condition
  chooses** (#309). A type that assigned its property only through a weak
  `self`, or as `phase = isReady ? .running : .idle`, was no candidate, and
  others lost those transitions without a note. Each case that a conditional,
  `if` or `switch` expression can give is now a transition. In
  `phase = switch phase { … }` it starts from the case that it is given in, so
  such a function gives high confidence. A `switch` over a parameter with the
  property's name no longer counts as one over the property, unless the
  parameter is `inout`.
- **State diagrams read assignments outside a `func`** (#308), such as in the
  closure of a button in a SwiftUI `body`, in a `didSet` or in a setter. A view
  that set its `@State` property only there was no candidate, and one that also
  set it in a function lost those transitions without a note. Their trigger is
  the name of the property that has the code, as `body`, or `init`, `deinit` or
  `subscript`. An assignment directly in an initializer still makes none, as it
  sets the first state. Outside a function, a local variable with the
  property's name counts only if it is handed on, as in `self.phase = phase`.
  More enums are candidates now, mostly with low confidence, such as the
  selected tab of a view. A machine can also get a note that it didn't have,
  and a state that `body` may leave is no longer final. Its confidence can drop
  to low, if the new assignments are to the property that stores a computed one
  or in another file that declares the same type.
  `StateTransition.isTriggerCalled` is new, and says whether the trigger is
  shown with `()` after it. A local variable of a function inside an
  initializer or accessor no longer makes a candidate for a type that has no
  such property.
- **State machines are found across files** (#320). The enum, the property and
  the functions that assign it had to be in one file, so an enum in
  `Phase.swift` or an extension in `Job+Start.swift` gave no candidate, or one
  without some of its transitions. Where a name can mean several types, the
  file's own is meant, and otherwise one nested in the property's type, or the
  nearest by folder that the file can see. An enum of an unrelated type in the
  file no longer stands in for one in another file. A type and its extensions
  now count together: an assignment with no known starting state no longer
  makes the confidence low because it is in another file than the `switch`, and
  is in the note on what the diagram leaves out.
- **Mermaid, Nomnoml and SVG class diagrams show a method's `async` and
  `throws`** (#305), and so does Studio's canvas. Only PlantUML did. They
  follow the parentheses, as in `load() async throws`, and in Mermaid the `$`
  of a static method, `make()$ async throws`. Mermaid shows what follows the
  parentheses after a colon, as it does a return type: `load() : async
  throws`. As in PlantUML, `rethrows` and `throws(Failure)` read `throws`.
  The diagram text of any source with such methods changes, and its SVG boxes
  can be wider. PlantUML output is as before.
- **A file nested more than 256 levels deep has a warning** (#307). The parser
  reads nothing past that point, so whatever followed was missing from every
  diagram, and nothing said so. Each command now prints one line a file on
  stderr, naming the line and column where reading stopped, and library
  callers get it through `SourceReadNotices`. The limit is unchanged. A
  generic `<` counts towards it too, which the user guides left out.
- **`classdiagram` reads each file once, says when a path is wrong, and filters
  packages** (#343). A type in a file that two paths reach, as in
  `classdiagram Sources Sources/App`, was drawn twice; the other commands read
  such a file once now too. A path to nothing gets a warning on stderr, and the
  error that there are no Swift files if no other path has any: it gave an empty
  diagram. With `--package`, `--exclude`, `files.include` and `files.exclude` did
  nothing. They choose among the files of the package's targets now, so a config
  file in the current directory can change the diagram of a package, or leave it
  no Swift files, which is an error. What a left-out file imports still counts.
- **Sequence diagrams draw more asynchronous calls as asynchronous** (#338).
  Only a call directly after `await` was. Now one in an `async let` is too, and
  one that `await` is applied to through parentheses, a tuple, `!`, `?`, a
  subscript or a property, as in `await items().count`. In
  `await Task { … }.value` the property is what is waited for, so `Task` stays
  synchronous. Any other call that the `await` covers, such as `total()` in
  `await save(total())`, is asynchronous if its method has a body in the source
  and is declared `async`.
- **Sequence diagrams leave out calls and types that aren't in the code**
  (#336). `Self.log()` now goes to the type around it, not to one called
  `Self`. A call on what a call or a subscript gives, as in
  `Store.make().save()`, `Store.all[0].save()` or
  `Text("Hello").font(.title).padding()`, is unresolved: that text was drawn
  as a type. `Store.init().save()` goes to `Store`, as `Store().save()` does.
  An enum case in a pattern, such as `case .failed(let code)`, and the
  condition of an `#if`, such as `os(macOS)`, are no longer calls. In a
  pattern, a static method written like a case, as in `case State.limit():`,
  is taken for one and isn't drawn.
- **Sequence diagrams send calls to the type that has the method** (#336).
  Three kinds went to the calling type or to a type that doesn't exist:
  - A bare name was always a method of the caller. `Mailer()` now goes to
    `Mailer` as `init()`. A closure, as in `completion()` or `self.onSave()`,
    and a function outside any type, as `print()`, are unresolved. A nested
    type's call to a static method of the type around it goes there.
  - `.failed(1)` in `state = .failed(1)` goes to the type of `state`. If the
    type isn't written near the call, as in `show(.failed(1))`, it is
    unresolved.
  - `Store.shared.save()` goes to the type of `shared` and is followed, where
    it went to a type called `Store.shared`. `FileManager.default` and the like
    are a `FileManager`. A path whose type isn't told, as in
    `Logger.network.info()`, is unresolved.

  Diagrams have more participants for it, as each type that is made is one.
- **Sequence diagrams follow calls between a nested type and its extensions**
  (#337). A method in `Order`'s body inside `Shop` and one in
  `extension Shop.Order` didn't find each other, and a call written
  `Shop.Order.log()` found only the extension's. Now each is followed, also in
  an extension written through a typealias of `Shop`. A bare call or one to
  `self` no longer reaches the methods of other types called `Order` as well,
  if its own type has the method.
- **Sequence diagrams follow a call with a trailing closure only into the
  overloads it can call** (#304). `load { }` reached every `load` of the type,
  also `load(_ count: Int)`, and now only those with a parameter that can take
  the closure. A type declared in the sources, or a common one such as `Int`,
  can't. One that isn't known, such as a framework's, may be a function's, so
  that overload is followed as well. A call that no overload fits, as when the
  method is a superclass's, was followed into every overload too, and now into
  none. An argument label is the same with and without backticks.
- **Sequence diagrams draw calls in the order they run** (#339). If `place()`
  calls `validate()` and then `charge()`, the calls that `validate()` makes come
  between the two, where they came below both. `items().sorted().first()` is
  drawn from `items()` on, where it was from its end, and the calls in a call's
  arguments come before it. Those in a closure still come after the call that it
  is passed to, and those in a `defer` now come at the end of the code around
  it. Which calls are drawn hasn't changed. `CallGraph.traverse` gives its edges
  in the new order too.
- **A state diagram starts at the case its property is declared with**
  (#319). With `var phase: Phase = .running` the start marker still pointed
  at the enum's first case. It does so now only if no case can be read
  there, as when an `init` sets the value. A computed property starts as the
  one that stores its value. A property with different values in different
  `#if` clauses or files has a start arrow for each.
- **`deps --types` draws the edges of nested types, and a generic supertype
  as its type** (#303). `class Child: Base` inside `enum Outer` had no edge,
  and now has `Outer.Child --> Outer.Base`. `class IntBox: Box<Int>` ended on
  a `Box<Int>` of its own, apart from `Box` and with no module label, and now
  ends on `Box`. Mermaid couldn't read a graph with a supertype such as
  `Box<[String: Int]>` at all. Graphs get bigger, and Studio's dashboard
  counts the new relationships. `--exclude` matches a nested type by its own
  name as well as its full one, so `--exclude CodingKeys` hides every
  `CodingKeys`. As in class diagrams, `--public-only` goes by a nested type's
  own access level, and a type is named as it is declared: one in
  `extension Crate`, after `typealias Crate = Outer`, is `Crate.Deep`, and
  a supertype written `Outer.Deep` stays a box of its own. One in
  `extension ModA.Outer` is `ModA.Outer.Added`, also for `--exclude`, but
  with `--package` every spelling ends on that one box.
- **A supertype that is a member of a generic type keeps its whole name**
  (#303). Class diagrams ended `class K: Outer<Int>.Inner<String>` on `Outer`,
  not on `Outer.Inner`.
- **Class diagrams follow a typealias of a composition to each part** (#327).
  After `typealias Person = Named & Aged`, `struct User: Person` had one
  `inherits` arrow to a `Person` that is no type, and none in SVG. It now has
  one to `Named` and one to `Aged`, in every format and in `deps --types`.
  Excluding `Person` hides both. `deps --types` no longer repeats an edge for
  a type that a clause names twice. A member named through such a typealias,
  as `Person.Inner`, still isn't followed.
- **A state machine has a note that names the transitions its diagram leaves
  out** (#315). Once one assignment to a property has a known starting state,
  those without one, in a `default:` or outside the `switch`, aren't drawn,
  and a high-confidence diagram looked complete without them. `--list` now
  names them. A state such as `done` is no longer drawn as final if one of
  them may leave it.
- **A state machine has a note that names the cases its diagram leaves out**
  (#314). A case that no transition uses isn't drawn, unless the start marker's
  arrow goes to it, and nothing said so. `--list` now prints
  the note, and the Studio's banner has it. The confidence is unchanged; the
  docs no longer say that such a case lowers it, or that every case is drawn.
- **Each state machine has a diagram of its own** (#313). Two properties of
  one enum, or two types with one name in different types, were drawn as one
  machine, with the states of whichever came first. They are now listed
  apart, with as much of their name as it takes: `Job.Phase.upload`,
  `LoginView.Model.State`. Other names stay as they were. `--state` with a
  name that means several machines lists them, and a diagram saved in the
  Studio under such a name reopens on the first. A type written in several
  files is still one machine, now with the enum cases of all of them, and so
  are a computed property and the ones that can store its value. Where
  a function may give the value, as in `get { load() }`, it stays with all of
  the same enum.
- **State diagrams use the enum that a property's type means** (#312). Enums
  were matched by their own name, and the last in a file won, so with an
  `enum State` in both `Upload` and `Player`, `Upload.State` was drawn with
  `Player`'s states. A name is now looked up as in Swift: in the types around
  it, their superclasses and typealiases. `var phase: Flow.Phase` and
  `extension Flow.Job` are read too, and an enum with associated values no
  longer comes back as another with its name. Where the file doesn't say for
  certain what the name means, as for a generic parameter or a type in a
  single clause of an `#if`, the enum is still matched by its own name. An
  enum declared once in each clause of an `#if` has the cases of all, and an
  associated value in any of them rules it out.
- **State diagrams leave out a local variable that only has the property's
  name** (#311). `var phase = Phase.idle; phase = .running; print(phase)`
  was drawn as a transition of the property `phase`, and could make a type
  that never changes it a candidate. It is left out when its value is only
  printed or put in a text. With any other use it still counts, as a state is
  often worked out in a local variable and handed on.
- **State diagrams no longer take the start of a longer value for the state
  assigned.** `phase = .done == last ? .idle : .running` was drawn as a
  transition to `done`.
- **State diagrams read a case written with its enum's name** (#318).
  `phase = Phase.running` was no transition, and `case Phase.idle:` lost
  the state it starts from. `Job.Phase.running` is read too.
- **A second assignment in a switch case is drawn from the state just
  assigned** (#323). `case .idle: phase = .loading`, then `phase = .done`
  once the work is over, drew both arrows from `idle`. The state is now
  followed through `if`, `guard`, `switch`, `do`/`catch`, loops and
  `fallthrough`, so existing diagrams can lose a wrong arrow and gain the
  right one.
- **A state diagram's end state can have a transition to itself.** A `done`
  or `error` state that a function also assigned while already in it, as
  `case .running, .done: phase = .done` does, lost its end marker.
- **State diagrams draw a transition from every case a switch case lists**
  (#317). `case .idle, .paused: phase = .running` was drawn from `idle`
  only, with high confidence and nothing said. It is now a transition from
  each, with the `where` clause on the one case it belongs to. A case that
  ends in `fallthrough` is also a source of the next case's transitions,
  unless that is `default:`.
- **State diagrams keep the source of a transition in a nested switch**
  (#316). An assignment under `case .start:` of a `switch event`, itself
  inside `case .idle:` of a `switch phase`, lost its source. A machine
  written only that way had low confidence, its arrows drawn from `[*]`,
  and a note that there was no switch over `phase`. In one written partly
  that way those transitions were left out. The source is now the case of
  the innermost switch over the property being assigned.
- **`--package` names a directory with no `Package.swift` in words (#282).**
  `classdiagram`, `deps` and `component` printed
  `Error: swiftToolFailed(exitStatus: 1, stderr: "error: Could not find
  Package.swift …")`. They now print `Error: --package <path>: no
  Package.swift found in that directory`, by the path as typed, and still
  exit non-zero. This also covers a subdirectory of a package, such as
  `--package Pkg/Sources`. SwiftPM's upward search used to describe `Pkg`
  from there and exit 0, but the diagrams read its target paths against
  `Pkg/Sources`. `classdiagram` and `deps` drew no files and `component`
  drew the parent's targets. Any other failure of `swift package` gives its
  exit status and what SwiftPM said. Unreadable output and a timeout also
  say what happened. `SPMPackageReader.ReadError` is now a
  `LocalizedError`, so these messages reach `localizedDescription` for any
  caller, including the warning logged when `swift package dump-package`
  fails.

- **A config file's camelCase theme is written in PlantUML's kebab-case.**
  The reference said `theme: carbonGray` writes `!theme carbon-gray`, but
  every config value was written as typed, so `!theme carbonGray` named no
  PlantUML theme. A value that is a built-in theme's case name, exactly as
  written, now gives that theme's kebab-case name. Any other value is
  still written as typed, so a hosted theme
  (`hacker from https://example.com/themes`) and an already-kebab
  `reddress-darkblue` are unchanged. The reference's theme table listed
  the reddress themes as `reddress-darkBlue` and the like, written as typed
  with the capital letter; it now lists their case names, such as
  `reddressDarkblue`.
- **With `--package`, a bare name seen in two targets follows Swift's shadowing by
  re-export and by availability, not read order** (#200). A target's own type
  shadows a same-named one of a target it re-exports: in a file that imports
  ModX, which has `@_exported import ModA` and its own `Base`, `class C: Base`
  now ends on ModX's `Base`, through a chain of re-exports too, and for a
  typealias or the first component of `Foo.V`. A re-exporter's type marked
  `@_spi` shadows only for a file that imports something with `@_spi`, and is
  not seen at all by one that does not. An available type shadows another
  target's marked unavailable, as a stub
  `@available(*, unavailable, renamed: "NewBase")` is: in a file that imports
  that target and another with its own `Base`, `Base` is the other's. A mark
  for one platform alone, `obsoleted:`, `@available(swift, introduced:)` and a
  mark under an `#if` count too, after one for every platform: a type obsoleted
  in a later version shadows a stub. As in Swift, the writer's own target, a
  scoped import and a re-exporter shadow first. A re-export does not shadow a
  target the file also imports directly, and a re-exporter's type marked
  `@available(*, unavailable)` shadows nothing: Swift then means the type the
  file reaches another way. A member such as `Foo.X` is never shadowed by
  availability. Still read by read order, as before: a re-exporter's type under
  an `#if`, which shadows nothing; two types each marked unavailable in some
  builds, as for different platforms or one platform two ways, or one type
  declared twice under `#if`; an `@_spi` re-exporter's type in a file that
  imports any module with `@_spi`, whichever module or group it opens. Still
  wrong: a re-exporter's type unavailable on one platform where the file also
  reaches the re-exported target through a second re-exporter or its own
  target's re-export; a re-exporter's
  `@available(*, unavailable)` type used from unavailable code; the short form
  `@available(swift 99)`, which is not read; a scoped re-export,
  `@_exported import class ModA.Base`, beside the re-exporter's own `Base`,
  which still ends on ModA's; and an internal type seen through
  `@testable import`. Without `--package` no file has a target, so none of this
  applies.
- **With `--package`, a target that enables `MemberImportVisibility` reads
  a dotted name through each file's own imports** (#201). Under SE-0444, a
  file sees a member another module's extension adds only when it imports
  that module itself. The lookup counted every module any file of the
  target loads, so when ModB and ModD each add a `V` to ModA's `Foo`, and
  one file of ModC imports ModB, ModC's `final class C: Foo.V` ended on
  ModB's `V` though its own file imports only ModD, in every format and
  however the extensions spell `Foo`. Such a file now goes by its own
  imports: a whole module, a declaration of one
  (`import class ModD.Other`), or one an `@_exported import` brings in. That
  holds for the members of `Foo`'s own module too, those of its body
  included: a file that reaches `Foo` through a subclass or typealias, and
  does not import ModA, no longer ends `Sub.V` or `F.V` on ModA's `V`. The
  setting is read from `swift package dump-package`, since `describe`
  leaves settings out, so reading a package now runs SwiftPM twice. It
  counts through `enableUpcomingFeature`, `enableExperimentalFeature` or
  `unsafeFlags`, with or without `-Xfrontend`, read in order so that a later
  `-disable-upcoming-feature` turns it off. A condition counts when it
  holds for `swift build` here: a debug build on macOS with the package's
  default traits, including the traits those enable. If `dump-package`
  fails, a warning says so and every target reads as before. A target
  without the setting is read as before, and so is every target without
  `--package`, where none is known. A name written bare inside an extension
  of the type is read the same way; see the next entry.
  `SPMTargetDescription` gains `enablesMemberImportVisibility`, and
  `SPMPackageReader` gains `memberImportVisibilityTargets(inManifest:)` and
  a `manifest:` argument to `parse`.
- **With `--package`, a name written bare inside an extension of a type is
  read as the dotted name spelling it out**. Swift reads the `V` in
  `extension Foo { final class C: V {} }` as `Foo.V`: a member of ModA's
  `Foo` that the writer sees. The lookup took any module's `Foo.V`,
  whichever modules the writer loads, so when ModB and ModD each add a `V`
  and only ModD is loaded, `C` could end on ModB's. And when ModB and ModD
  wrote `extension ModA.Foo` while the writer wrote `extension Foo`, it
  dangled on a bare `V`. It now goes by the modules the writer's target
  loads, or with `MemberImportVisibility` by its file's own imports (#201),
  however each extension spells `Foo`. With no such member the writer sees,
  the name is read further out, as Swift does, for instance as the target's
  own top-level `V`; a member of another type named `Foo`, such as ModA's
  where a re-exporter's own `Foo` shadows it, no longer stops it. A writer
  in a type's body likewise finds a member that an extension in its own
  module spells with the module (`extension ModC.Bar`). Without `--package`
  nothing changes.
- **`deps --types --package` tags a supertype with the module the writer's
  file means** (#202). Each end of an edge was tagged with the first target,
  in path order, that declares a type of its name, whatever the writer
  imports. So where ModA and ModB each declare `open class Base` and ModC's
  file imports only ModB, `final class C: Base {}` drew `Base <<ModA>>`,
  while `classdiagram` ended the edge on ModB's `Base`, as Swift does. Each
  end is now tagged with the module of the declaration `classdiagram` ends
  it on: through the file's imports and re-exports, a module qualifier
  (`ModB.Base`), and typealiases. A declaration's own end is its own
  module, so ModB's `struct Thing: Q` beside ModA's `Thing` is ModB's, and
  an extension's that of the type it extends. A name for which the file
  sees no project type is a type outside the package: Swift's
  `Identifiable` beside ModA's own, in a file that does not import ModA, is
  no longer tagged ModA. Such a type takes the first target that extends
  it, as an extension of Swift's `String` does, or no tag. Where two
  targets' types of one name are both edge ends, or one target's and a
  type outside the package, they are now separate nodes: the targets'
  spelled with their modules as Swift does, `ModA.Base <<ModA>>` and
  `ModB.Base <<ModB>>`, each with its own edges, in every format and in
  the SVG's module boxes, and the outside type with its plain name. They
  shared one `Base` node, which carried one target's tag on the other's
  edges. The prefix is the module, not an enclosing type. An extension
  of a target's own type no longer tags the outside type of its name, so
  ModA's `extension Identifiable` of its own protocol leaves Swift's
  untagged. An end written with its module, `ModB.Base`, now meets ModB's
  `Base` node, and an extension's end is the type it extends, as
  `classdiagram` finds it, so `extension Alias`, for an alias of a
  package type, ends on that type. A type nested in an `enum ModA`,
  written `ModA.Base`, stays apart from ModA's `Base`, as
  `ModA.ModA.Base`. `--exclude` also matches a type spelled with its
  module, so `--exclude ModA.Base` hides ModA's `Base` and keeps ModB's.
  The PlantUML output sets `namespaceSeparator none`, as `classdiagram`
  does, so a dotted name is one class rather than a member of a package.
  8 of 15 packages measured give the same output apart from that line.
  FHIRModels, whose model targets each declare the same types, goes from
  2,043 tagged nodes to 5,906.
- **An edge through a typealias of a type outside the diagram ends on an
  extension of that type, not on the first of that spelling** (#231). Each
  target can have its own `typealias Base`, and each target's
  `extension Base` gets its own box. With `typealias Base = NSException` in
  ModA and `typealias Base = NSObject` in ModB, ModB's `class U: Base` ended
  on the first box drawn, ModA's, so the diagram showed `U` as an
  `NSException` and the box depended on read order. It now ends on ModB's
  box, in every format, with or without `--package` and
  `--merge-extensions`. With no such extension drawn, the edge is written to
  `NSObject`, as a node of its own. The same goes for a dotted name through
  an alias of a project type, as `Foo.V` with nested types hidden. With
  `--package`, an alias whose target is spelled like another target's alias
  no longer ends on that alias's extension, nor does a name in an extension
  of an outside type, as `Sendable` in `extension Date`, on another target's
  `extension Sendable` of something else. Both of those edges are now left
  out, as a drawn box has the name they would be written to. A dotted name
  through an alias of a type outside the diagram is followed too, with
  `--package` since #247's fix below and now without it: with
  `typealias Base = First` and `extension Base.Inner` in ModA, and
  `typealias Base = Second` and `extension Base.Inner` in ModB, ModB's
  `struct U: Base.Inner` ends on ModB's box, and `--merge-extensions` keeps
  the two boxes apart, where without `--package` it merged them. With no
  `Base.Inner` extension in ModB, the edge is written to `Second.Inner`, as a
  node of its own. `extension Day.FormatStyle` after `typealias Day = Date`
  merges with `extension Date.FormatStyle` without `--package` too, and the
  call graphs file a method of `extension Base.Inner` under `Second.Inner`, as
  they file a whole alias's. Without `--package`, the name is still read as
  written when it comes to a member the project itself declares, as
  `extension Second { protocol Inner {} }` does. With or without it, the name
  is read as written inside an extension of a type outside the diagram, as
  `extension Host`, whose own member `Base` may be, as the SVG already read
  it; with `--package` the text formats had written it to `First.Inner`, or,
  with an `extension First.Inner` drawn, left the edge out. An alias's dotted
  target written there, as `typealias Base = Second.Inner` in
  `extension Host`, is now read the same way, in the SVG too. A `Base` the
  project itself declares there, as a `typealias Base = First` in its own
  `extension Host`, is still followed, as Swift rejects the name as ambiguous
  were Host to have one too. Read as written, the edge is left out when a
  drawn box has that name, as `Array.V` does beside
  `extension [Int] { class V {} }` after `typealias Array = First`, where the
  text formats with `--package` had written `First.V`. The call graphs,
  which see no enclosing type, follow it there anyway, as they do a whole
  alias. Without `--package`, nothing says which directories a file sees, so
  another directory's alias of the same name as the target, as a
  `typealias Second = First` beside ModA's extension, may be followed instead,
  and the edge can end on that directory's `extension First.Inner`, as it does
  for a whole alias.
- **A dotted name whose first component is a typealias declared inside a type
  ends on the extension of the member it comes to.** With
  `extension First.Inner` drawn,
  `struct Mine { typealias Base = First; class X: Base.Inner {} }` lost
  `X`'s edge in every format, with or without `--package`: the SVG's end for
  a type outside the diagram followed only an alias recorded under its own
  name, where `Mine`'s is recorded as `Mine.Base`, and the text formats left
  the edge out as the graph's. With an `extension Base.Inner` of another
  type drawn, the edge ended on that box instead. It now ends on
  `First.Inner`'s box everywhere, as it does for a `typealias Base = First`
  at file scope, and so does one through an alias in the project's own
  extension of a type outside the diagram, in a type around the writer, or
  in a project superclass, as `P.Inner` in a subclass of
  `class Parent { typealias P = First }`. A name that spells out the alias's
  type, as `Mine.Base.Inner`, still ends on no box.
- **Without `--package`, a tie by directory goes to the target the file
  imports, not the first read** (#233). Of same-named types equally near a
  writer, the first read won, so with `Sources/ModA/Base.swift` and
  `Sources/ModB/Base.swift`, `import ModB` and `final class C: Base {}` in
  `Sources/ModC` ended on ModA's `Base` whenever ModA was read first. Both
  orders now end on ModB's: of those equally near, a `public`, `open` or
  `package` type of a target the file imports whole, or an `internal` one
  through `@testable import`. The target is read from
  SwiftPM's layout, the directory right after the last `Sources`, `Source`,
  `src`, `srcs`, `Tests` or `Plugins`, and the rule applies only when each
  tied candidate has one past what it shares with the writer, all right
  after the shared `Sources` or all deeper. Folders of one target, such as
  `Sources/ModZ/Foundation` beside the writer's `Sources/ModZ/Views`, and
  folders outside that layout, such as an Xcode project's `Shared/`, still
  go by read order, as a name there may be the writer's own target's.
  Imports of Apple's SDKs and the toolchain, such as `Foundation` and
  `UIKit`, never count, so a folder `Source/UIKit` of another module is not
  taken for that import. A nearer directory still wins. Sequence and
  activity diagrams now pass each file's imports to the typealias lookup,
  so a call through a typealias declared in two targets ends where the
  class diagram's edge does: with `typealias Svc` in ModA and ModB,
  `Svc.make()` in a file that imports ModB calls ModB's type. Scanned
  without `--package`, 6 edges of OpenAPIKit and swift-syntax and 14 more
  across 15 packages read together now end where Swift means, such as
  SwiftLint's `extension Trivia` on SwiftSyntax's `Trivia`, not a code
  generator's; no other edge changes. Still the first read: when both
  targets are imported, when a scoped import such as `import class
  ModB.Base` names one of them, when the imported target's type is
  internal and not imported with `@testable`, and for a target whose directory is not named for it, such as
  `Net` in `Sources/Networking`. Still wrong: an Xcode project that keeps
  one target's folders right under `Sources/`, as `Sources/Models` beside
  the writer's `Sources/Views`, has them read as targets, so a type of a
  module the file imports can win over the writer's own.
- **With nested types hidden, an extension of a nested type is judged by the
  nearest one, not the first read** (#232). With `showNestedTypes: false`,
  whether `extension Box.Inner.Stamp` extends a project type took the first
  hidden `Box.Inner.Stamp` in read order, while every other lookup takes the
  nearest. With a `typealias Stamp = Date` in `Far/` and a `struct Stamp` in
  `Near/`, `classdiagram Far Near` judged Near's extension to be of `Date`, so
  a name written in it, such as `Style`, might have been a member of `Date`,
  and `struct T: Box.Inner.Stamp.Style` lost its edge in every format; `Near
  Far` drew it. Both orders now draw it, and so does `--package` with `Far`
  read first. Still wrong: written in `Far/`, beside the alias, the edge is
  now left out in both orders, where `Near Far` used to draw it, since a name
  in an extension of an outside type may be one of its members.
- **An entry splits at its last dot, and the entry list offers only what
  draws** (#234). A method in `extension NS.Real` is listed as `NS.Real.run`,
  but `--entry` took exactly two parts, so it was refused, and `Real.run`
  drew nothing. The method is now what follows the last dot, read by one
  public `EntryPointName` the CLI and the Studio share, so `NS.Real.run`
  draws in both diagrams, as does `Outer.Inner.run` for a type nested inline.
  The list (`findEntryPoints(for:)`) no longer offers a function local to a
  body, which the activity diagram cannot draw, or a protocol requirement,
  which has no body. A doubled dot, as `Loader..load`, is now refused, where
  it read as `Loader.load`. One cost: `--entry MyModule.Loader.load` reads as
  a type `MyModule.Loader` and draws an empty diagram, where it was an error.
- **A sequence and an activity diagram of one entry draw the same body, and
  only one Swift can reach by that name** (#235). The call graph filed each
  body under its innermost type and function name alone, so overloads,
  same-named nested types, and functions and types local to a body all
  shared one `Type.method`. The sequence diagram drew every body filed under
  it and the activity diagram the first it met: `Over.run` drew both
  overloads in one and the first in the other, and `--entry Real.run` drew a
  `Real` local to an initializer in place of the top-level `Real`. Each body
  is now told apart by where it is declared, and both diagrams start from
  one, chosen in one place: a member of a type that can be named from
  outside a body, preferring a top-level type to a nested one of the same
  name, and of several, the first in read order and source order. So
  `--entry RealB.run`, where `run` is local to a method, draws nothing in
  either, and the entry list no longer offers a type local to a body. Below
  the entry, a bare call reaches a local function before a member of its
  name, as Swift does, so `Both.outer` draws its local `run` and not the
  member's calls; a call to `self` in a local type's member stays among
  that type's members; and nothing else reaches a local function or type.
  A call reaches only the overloads its argument labels fit, with a
  defaulted parameter left out or a variadic one, so `load()` no longer
  draws the calls of `load(_:)`. Still merged below the entry: a call
  that names a type, as `Order.log()`, or a bare one to a method that its own
  type doesn't declare, when same-named nested types share the name, which
  Swift tells apart by where the call is written. The activity diagram now
  reads every file to choose, as the sequence diagram does.
- **`--entry Svc.run` reaches the type's own body through a typealias whose
  dotted target starts with another typealias or the writer's own module**
  (#239). After `typealias O = Real` and `typealias Svc = O.In`, or
  `typealias Svc = Main.Real` in a module Main, the entry came to `O.In.run`
  or `Main.Real.run`, under which nothing is filed, and both diagrams were
  empty. A target's first part is now also read through its typealias, so
  `O.In` comes to `Real.In`, and so is a typed name's, so `--entry O.In.run`
  does too. The sequence and activity commands read no package, so no
  module is known by name; but Swift lets a file write another module's
  name only when it imports it, so a first part the alias's file does not
  import, which names no type or typealias of the project, is read as the
  file's own module and dropped. `Main.Real`, `Main.Real.In` and `O.In`
  after `typealias O = Main.Real` all draw. A typed name with a module
  first, as `--entry MyModule.Loader.load`, has no file and still draws an
  empty diagram, as does a target of `any P` or `P & Q`. For those, and any
  entry that comes to no method with a body, `sequence` and `activity` now
  print `warning: --entry … came to no method with a body` on stderr. The
  diagram and exit status are unchanged; `SequenceScript` and
  `ActivityScript` say which through `foundEntry`.
- **A module-qualified name reads only the members the writer's module
  loads** (#245). With `--package`, when ModB and ModD each add a `V` to
  ModA's `Foo` and ModC loads only ModD, ModC's `struct W: ModA.Foo.V` ended
  on whichever `V` was read first, so the edge could end on ModB's, which
  ModC never sees, and renaming a target flipped it. The bare `Foo.V`
  already checked the writer's loads; the module-qualified spelling now
  does too, whether the extensions are written `extension ModA.Foo` or
  `extension Foo`, in every format.
- **A typealias in an enclosing type keeps a name from being read as a
  module** (#246). Swift looks up a dotted name's first component among the
  enclosing types' members before reading it as a module, so in
  `enum E { typealias ModA = Other; struct W: ModA.Foo {} }`, `ModA.Foo` is
  `Other.Foo`, even in a module named ModA. With `--package`, the diagram
  read `ModA` as the module and ended the edge on its `Foo`, in every
  format. It now follows the enclosing alias, at any depth and from an
  extension of the enclosing type too. Without a known module, it now
  follows the alias as well (#283, below).
- **A typealias of a type outside the diagram starts a dotted name at that
  type** (#247). After `typealias Array = Date`, Swift reads `Array.V` as
  `Date.V`. With `--package`, the diagram searched the name as written, so
  the edge ended on the `V` that `extension [Int]` declares, or with none,
  on an undeclared `Array.V` box, in every format. It now follows the alias,
  whether it is at file scope or in an enclosing type, through a chain of
  aliases, and for an alias of sugar such as `[Int]`. Two enclosing types
  that each give `Array` a different meaning no longer share an answer.
  Inside an extension of a type outside the diagram, where `Array` may be
  that type's member, the name is read as written (#231's follow-up above),
  so with the `V` of `extension [Int]` drawn, the edge is left out.
  Without `--package` it is followed too since #231's follow-up above, except
  to a member the project declares, as an `extension Date { typealias V = P2 }`
  would; such a name is still read as written.
- **A chain of typealiases is followed to its end, however long** (#248).
  Each alias in a chain used up a level of the lookup's depth limit of 8, so
  `struct W: A9 {}` after nine aliases from `A1 = P1` to `A9 = A8` stopped
  partway. The text formats drew an `inherits` edge to an undeclared `A1`,
  SVG drew no edge, and `sequence`/`activity --entry` found nothing past 9 or
  10 links. Steps along a chain no longer count against the limit, and a
  cycle of aliases, which Swift rejects, ends where it comes back to an alias
  it has followed. The chain is walked in a loop rather than one nested call
  per alias, so a chain of thousands of links doesn't overflow the stack.
  What each alias leads to is remembered, so a thousand writers along one
  chain walk it once. When the
  walk checks whether an extension's type is the project's, a name that
  several readings lead to is judged once, so a chain whose links each read
  two ways (as with nested types hidden) no longer takes time that doubles
  with each link. This holds across files and modules, inside enclosing
  types, for module-qualified and sugared links, for dotted names and
  extensions spelled through a chain, and for `--entry` names whose every
  alias reads one more dotted part. A chain whose every link reads a member
  through the alias before it (`typealias A2 = A1.X`) still stops after
  about 8 links, as before.
- **SVG draws both of two edges between the same pair of boxes** (#249).
  `struct Foo: Foo.Base { public protocol Base {} }` has a nesting edge and a
  supertype edge, both from `Foo` to `Foo.Base`. PlantUML and nomnoml draw
  both, but the layout kept one edge per pair of boxes, so the SVG and the
  Studio's canvas drew only the nesting edge. The layout now routes each edge
  of a different style or label on its own path, side by side. Two edges of
  one style and label still share one path, as before. The grid layout used
  when dagre fails still draws parallel edges on one line.
- **A member a class inherits is read through the class** (#250). A subclass
  has its superclass's nested types and typealiases as members, so after
  `class Parent { typealias P = R }` and `class Outer: Parent {}`, `Outer.P`
  means `R`. The class diagram looked only at what `Outer` and its extensions
  declare. With `--package`, `struct W: Outer.P` drew `inherits` to an
  undeclared `Outer.P`, and SVG drew no edge. Without it, the edge ended on
  another directory's `Outer.P`. A name with a class before its last part
  now finds the member that class inherits, through any depth of
  superclasses, when the class declares none of its own. So does a bare name
  written inside a subclass, ahead of any type further out, and a member of
  an inherited nested type (`Outer.Inner.X`). A superclass's `private` member
  stays hidden from its subclasses, as in Swift. A protocol's members are
  still not read through a type that conforms to it.
- **A name written inside a type means that type's member, without
  `--package`** (#252). `class W: X {}` inside `extension Foo` means `Foo.X`,
  a member of the `Foo` that extension extends. 1.2.0 ranks an alias an
  extension adds in the extension's own file, so one that `extension AF`
  adds to another target's `Foo`, through `typealias AF = Foo`, could sit in
  or near `W`'s file and win. That happened whether `W` sat inside `extension
  Foo` or, with extensions merged, inside `struct Foo` itself. Such a name now
  takes a member of the type around the writer before one of another
  same-named type, as a dotted name such as `Foo.X` already did. A `public`
  member of that type's body also comes before an extension's in another
  directory. Still wrong without `--package`: when the writer's own `Foo`
  has no `X` at all, another `Foo`'s `X` still beats a top-level `X`.
- **A name written inside a type that lacks it means the name further out,
  with `--package`** (#252). `class W: X {}` inside `extension Foo`, when
  the writer's own `Foo` has no `X` at all, means the `X` further out, as in
  Swift, not another same-named `Foo`'s. Before, that other `Foo`'s `X` won,
  whether its body or an extension declared it, even an extension in a
  module downstream of the writer's that it cannot see. An `X` the writer's
  `Foo` inherits still counts, even from a superclass named `Foo` too
  (`class Foo: Core.Foo`), or through an inherited nested type. The other
  `Foo`'s `X` gives way only where Swift's rules settle which `Foo` the
  writer's is: its own module's, or one its file imports alone
  (`import struct A.Foo`). Elsewhere, as beside a module's own `Foo` that
  shadows one it re-exports, a member of a `Foo` the file sees is kept.
  Without `--package` the lookup is as before:
  which same-named `Foo` a file means is then a guess by directory, and
  targets sharing a directory, files an Xcode project compiles into several
  targets, and files a package excludes all defeat it.
- **A public member an extension in the type's own file adds comes before a
  sibling directory's, without `--package`** (#253). With Core's `extension
  Foo { public typealias X = RCore }` in `Foo`'s own file, `class W: Foo.X {}`
  in `Features/Profile` took the `X` that `Features/Login`'s extension adds,
  nearest by directory, though `Profile` cannot see it. That file is compiled
  wherever `Foo` is, so every file that sees `Foo` sees the member, and a
  file that saw a second `Foo.X` would not compile. So it now comes first, as
  a `public` member of `Foo`'s body already did. That holds in every format,
  in `deps --types` and the typealiases sequence and activity follow, and for
  a bare `X` written inside `extension Foo`. The member must be `public` once
  capped by the type it extends, not `@_spi`, and not inside an `#if`, and
  no other type may share `Foo`'s name, as then which `Foo` the writer means
  is itself a guess. Still wrong without
  `--package`: #253's own layout, with Core's extension in a file of its own
  beside `Foo`'s. Another file in `Foo`'s directory can belong to another
  target, in an Xcode project or through a package's `sources:` and
  `exclude:`, and reading the directory as `Foo`'s module turned right
  answers wrong there.
- **A body member marked `@_spi` no longer comes first for a file with only
  plain imports, without `--package`.** A `public` member of `Foo`'s body
  came before an extension's `Foo.X` in another directory even when marked
  `@_spi(T)`, which a file that imports `Core` without `@_spi` cannot see, so
  such a file's edge ended on a member it could not name. It now comes first
  only for a file that imports something with `@_spi(...)`. Which module's
  SPI that opens is not known without `--package`, so it still comes first
  there, even when the import opens another module's group. A file inside
  `Foo`'s own module sees the member with no import at all, which a scan
  without `--package` cannot tell either: when another target, nested in
  `Foo`'s module's directory, adds a nearer `Foo.X`, that file's edge now
  ends there instead. Left as they were, since the files cannot say which is
  right: a body member inside an `#if`, which one build has and another
  lacks; a `package` one, which a file of the same package sees and one of
  another package does not; and a member of a `Foo` that shares its name
  with another type.
- **Without `--package`, a typealias of a project type starts a dotted name
  at that type** (#283). After `typealias Q = Other`, Swift reads `Q.Foo`
  as `Other.Foo`. Read without its package, the diagram looked the name up
  as written and ended the edge on an undeclared `Q.Foo` box, in every
  format, whether the alias sat at file scope or in a type around the
  writer. Through an alias of a nested type, `typealias A2 = A1.X`, a member
  an extension adds to `A1.X` wasn't read either. Each now ends where
  `--package` ends it. The edge ends on a member of the very `Other` the
  alias names, even when the writer's own file or a directory that sorts
  first declares another `Other` with a `Foo` of its own, and another
  target's `enum Q` with its own `Foo` isn't mixed in. As for `Other.Foo`
  written out, a `public` member of the type's body comes before another
  directory's extension member (#253), and a type split across `#if`
  clauses counts as one. A dotted name whose first component isn't an alias
  is read as before. On a deliberately alias-dense file, eight levels of
  typealiases each spelled through eight aliased parts, the class diagram
  takes about five times the CPU it did; no real codebase we measured
  changed speed.

### Fixed — Studio

- **The PlantUML preview sends planttext.com no diagram too big for a web
  address.** Past 8,000 characters it says so in place of the preview, without
  asking for consent, and offers **Use SVG Instead**. State and ER diagrams
  have no SVG, so there it offers **Use Mermaid Instead**.
- **A banner names each file nested too deep to read whole** (#307). **Part of
  a file is missing from this diagram** shows above the diagram, with the line
  and column where reading stopped. It shows as well when the state machines or
  entry points to choose from are all in the unread part, so that there is
  nothing to draw. The banner for nested `[` read as spaces (#148) stays
  separate, and now says that a call written that deep can be missing.
- **The banner above a state diagram also shows the notes on a
  high-confidence machine** (#315), such as the transitions and cases that the
  diagram leaves out. It was only there for medium and low confidence. With
  high confidence and nothing to note there is still none.
- **Two windows generating at once each show their own source-read notices.**
  Every generation drained the framework's process-wide list of notices and
  kept those about its own selection, so a window that finished first took
  the other window's notices, and a file both windows read gave its notice
  to one window only. Each generation now collects its own notices
  (`SourceReadNotices.collector`), and `cancellableDetached` carries the
  collector into its detached task. The same race made
  `SourceReadNoticeViewModelTests/generation()` fail now and then when a
  test in another suite generated at the same time. The entry-point and
  state-machine scans keep their notices to themselves too, so a sequence
  or activity generation with no entry point picked, which parses nothing,
  no longer shows notices the scan found.

- **Scanning the selection for entry points and state machines no longer
  freezes the window** (#281). The Sequence and Activity entry list and the
  State Machine list were filled by parsing every selected file on the main
  actor, so a large selection or a slow file froze the UI until the parse
  finished. Both scans now run in a background task and publish on the main
  actor. A newer scan, or a switch to a mode that does not use the list,
  cancels the running one, so the Bridge parses none of its remaining files
  (#236). A result is dropped when it was cancelled or the selection has
  changed since. A state diagram waits for a running scan before it draws,
  so it is drawn once, for the machine the new list holds. It used to draw
  the old identifier first. Reopening a saved sequence, activity or state
  diagram now scans the files it was saved with, not the selection it
  replaced. Until a scan finishes, the picker still shows the previous
  list.

- **Picking a nested type's method from the entry list draws it** (#234).
  Picking `NS.Real.run` generated nothing and set no error: the previous
  entry's diagram stayed up under its own title, or with none, the pane asked
  for files that were already selected. It now draws, and a name that is no
  `Type.method`, as `Foo` or `Foo.`, clears the old diagram and says so in
  the pane, not in an alert, since generating follows each pause in typing.
  The dashboard's suggestion cards, fed by the same list, no longer offer a
  local function.
- **A generation that a newer one replaces stops, rather than running to its
  end** (#236). `generate()` cancelled the run before it, but the work ran in
  a detached task, which takes on no cancellation, and nothing in the Bridge
  checked for one. So each quick change of files, format or entry cost a full
  generation, and on a very large project the newest run could wait for a
  thread. The cancel now reaches the work, every diagram's and the project
  analysis's: a cancelled caller's parses read nothing and its class diagram
  stops between drawing steps, so a replaced run ends soon after the cancel,
  and its result is dropped as before. Twelve class-diagram runs 350 ms
  apart on 240,000 lines took 7.9 s of CPU in place of 43.0 s, and four
  500 ms apart on 120,000 lines 2.7 s in place of 4.8 s, in a release build
  of the shape of Studio's code. Still run to their end once started: the
  parse of a single file; the drawing of a sequence, activity, state, ER,
  dependency or component diagram, which take a fraction of a class
  diagram's time; and an SVG class diagram's layout and rendering.

### Fixed — Studio (test infrastructure)

- **The end-to-end generation tests run again** (#306). Four tests that take
  a Swift file to a script had been disabled since March 2026, marked as
  hanging in `sourcekitd` in the Xcode test host. Only the class diagram test
  uses `sourcekitd`, and it no longer hangs there. The history test still
  expected generating to save, which has been the Save button's job since
  the same month. The tests now all go through the view model, check what is
  drawn rather than only that something is, and wait for the generation
  itself rather than a timer. A fifth covers type dependencies.

### Documentation

- **The docs name the keyword methods `--entry` finds only as declared**
  (#240). The reference and Troubleshooting said a method named with a
  keyword is typed with or without its backticks. That holds for `default`,
  `import` and the rest, but not for `self`, `Self` and `init`, nor for
  `Type` and `Protocol`: ``func `self`()`` is ``'Keyed.`self`'``, and
  `Keyed.self` draws an empty diagram, as for a method that does not exist. The three places now
  name the exceptions, and `MemberReferenceNameTests` gains rows for `Self`,
  `Protocol` and the escaped `self` and `init`, which no row pinned.
- **The docs no longer say actors are drawn as classes** (#305). An `actor`
  has its own `<<actor>>` stereotype in every format. The docs also said class
  diagrams never show `async` and `throws`. PlantUML did, and now every format
  does (see Fixed — Bridge). The second #252 entry above loses a "still wrong"
  note that no longer holds.

## [1.2.0] — 2026-11-06

The first release since v1.1.0 (2026-08-16), covering about 350 commits, not
counting merges, most of them correctness work.

Two themes dominate. **Name resolution**: a class-diagram edge now ends on the
type Swift means in far more cases, through typealiases, enclosing types,
module-qualified extensions and, under `--package`, each file's imports. Without
`--package` that is still a guess from directories, and issues remain open,
#232, #233, #252 and #253 among them. **Output that holds up**: Nomnoml class
diagrams parse again, Mermaid no longer rejects a diagram over `@unchecked
Sendable`, SVG class diagrams draw only the types the text formats draw, and
deep nesting and long chains that crashed a run now draw, though past 256 levels
of nesting the rest of a file is still dropped.

Alongside those: filters and config files do what they say, and Studio sends no
PlantUML anywhere until you agree. Upgraders should read Changed — Bridge first:
a bad `--config` and an empty `classdiagram` selection now exit 1, diagram text
changes, two public protocols gain requirements, and swift-syntax is 602.x only.

### Added — Studio

- **A banner names each file whose nested `[` were read as spaces**
  (#148). A diagram of a file with `[` nested more than 10 deep is drawn
  as usual, with only those brackets read as spaces, so nothing in
  Studio said the file was not read as written. **Deeply nested brackets
  read as spaces** now shows above the diagram, beside the layout
  fallback banner, listing each such file with the line and column of
  its first cut bracket (the full path on hover). It is cleared when a
  generation starts, and lists only files in the current selection, so
  a replaced generation that is still running cannot add to it.

- **A Settings window, with a toggle to withdraw PlantUML consent.**
  **Settings…** in the app menu (⌘,) offers **Render PlantUML previews
  with planttext.com**. Until now a grant could only be withdrawn with
  `defaults delete` (a decline could already be changed, since the card
  comes back on the next PlantUML preview). Turning the toggle on grants
  consent; turning it off returns it to undecided — not to declined,
  which would also switch a direct build's launch format to Mermaid.
  Either way the next PlantUML preview asks again. It takes effect at once: the consent store
  is observable, so a PlantUML preview already on screen goes back to
  the card. The card now says the choice can be changed in Settings.

### Fixed — Studio (test infrastructure)

- **The UI test suite runs again — all 30 tests, which had been failing.**
  The symptom pointed away from the cause: the app launched, took the
  menu bar, and exposed no window, so every "assert exists" failed while
  the one "assert absent" and both launch tests passed. That reads like a
  permissions problem, and it was not one. The accessibility hierarchy was
  fully populated — 210 menu items, no window — and the app process has
  neither `XCTestConfigurationFilePath` nor `XCTest` loaded, so the app's
  own test gates were not firing either.

  Sampling the process mid-test found the main thread busy rather than
  blocked, 348 of 742 samples deep in `showInitialWindows()` →
  `makeMainWindow` → `updateToolbarBridge` → `ToolbarBridge.makeStorage` →
  `ViewGraph.updateOutputs`. The window was still being built when the 2-
  and 3-second waits expired. `xcodebuild test` runs the app under
  code-coverage instrumentation — `LLVM_PROFILE_FILE` and the `PERFC_*`
  variables appear only in that launch — and the instrumented first render
  is far slower; the same tests pass with `-enableCodeCoverage NO`.
  Coverage is wanted (the Studio target has a ≥ 70% bar that counts UI
  tests), so the 48 waits move to a shared `UITestTimeout.element` of 30s
  with the diagnosis recorded beside the constant. The old values were
  marginal regardless: uninstrumented, the slowest came in at 3.4s against
  a 3s limit.

- **Five UI tests that passed without asserting anything now assert.**
  Raising the timeouts turned the suite green but left those five
  spending a full 30s in a wait that never resolved, then passing via an
  `||` fallback, a `guard … else { return }`, or an `if` that skipped the
  work. Each query was stale: `detailTabs` is a `TabGroup` rather than a
  `Group` and its children are `Tab` rather than `Button`; the format
  picker is a `PopUpButton` identified `formatPicker`, not a `RadioGroup`
  labelled "Format"; and the Explorer mode option is a `RadioButton` in
  the `appModePicker` group, not a `StaticText`. Two assertions changed
  with them — the default-format check matches on prefix because M14
  relabelled the option `PlantUML (planttext.com)`, and the mode check
  reads `AXValue` because SwiftUI does not set `AXSelected` on radio
  buttons. Soft skips are now hard assertions. Runtime fell from 320s to
  182s, and no test sits near the timeout, which is the evidence that
  every wait resolves.

- `*.profraw` / `*.profdata` are gitignored — an instrumented test run
  drops one in the repository root.

- **Running the Studio unit tests no longer clears your PlantUML
  consent, and the UI tests no longer upload to planttext.com.** The unit
  tests run inside the app, so `PlantUMLConsentTests`' `revoke()` on
  `UserDefaults.standard` reset the developer's own decision every run;
  the consent store now takes a `UserDefaults`, and the tests use
  throwaway suites. The UI tests launched the direct build on its
  PlantUML default with the SampleProject fixture, sending its diagram to
  planttext.com on each run; they now pin consent to undecided through
  launch arguments, which are never written back, and assert the consent
  card in place of a planttext.com web view.

- **The Studio unit tests no longer leave empty plists in
  `~/Library/Preferences`.** The consent tests and
  `ReviewReminderManagerTests` gave each test its own
  `UserDefaults(suiteName:)` suite (`test-plantuml-consent-<UUID>`,
  `test-<UUID>`) and removed the domain afterwards. cfprefsd still keeps
  an empty `<suite>.plist` for every suite written to, so each run added
  a few dozen files; 320+ consent and 153 reminder files had piled up.
  Deleting them from the tests would race cfprefsd. Instead,
  `PlantUMLConsent` and `ReviewReminderManager` now read and write
  through a `KeyValueStore` protocol — the five `UserDefaults` methods
  they use, with `UserDefaults` conforming as is. The app still passes
  `.standard` under the same keys, so existing consent and reminder
  settings carry over. The tests use an in-memory store.
  `KeyValueStoreTests` runs the same checks against that store and
  against `UserDefaults`, through one fixed suite,
  `name.JosephCursio.SwiftUMLStudio.UnitTests`, which every run reuses.
  The leftover files can be removed once each is checked to hold `{}`.

### Fixed — Bridge

- **`classdiagram --package` no longer overflows the stack on a name that
  means both a module and a type around the writer** (#244). In module `M`,
  `enum M { enum M { class W: M.V {} } }` built with `swift build`, but
  `--package` exited with 132 and no output, in every format, so the whole
  diagram was lost. Whether the enclosing `M` is read as a module takes what
  `M.V`'s first component means, and that takes the enclosing `M` again.
  `readsModule` restarted its depth at 0 each time, so no guard ended the
  loop. It now takes the lookup's depth and stops past 8, and such a name
  draws the edge Swift means, here to the inner `M.V`. Depth 8 itself still
  reads, so the last link of an eight-link alias chain is still found through
  its module.

- **`brew install` works on Homebrew 7, and a Homebrew install draws SVG.**
  Homebrew 7 refused to load the formula, because it had `depends_on :macos`
  beside `depends_on macos:`. It also refuses a bare
  `brew install swiftumlbridge` from a tap it does not trust yet, so the
  documented command is now `brew install Joseph-Cursio/tap/swiftumlbridge`.
  The formula installed only the executable, so `--format svg` crashed for
  want of its resource bundle. The bundle is now installed, and the formula's
  test covers SVG. The tap, which still served v1.0.0, is updated to v1.1.0
  with these fixes.

- **Without `--package`, a name several types share means the one nearest
  by directory, not the first read** (#78). A run without `--package`, or
  a folder opened in Studio, gives files no module, so among same-named
  types in other files an edge ended on the first in the diagram's order,
  protocols and then other types as the file system lists them, often in
  another package: with Yams read first, `Parser.StatementLabel`, nested
  in swift-syntax's `extension Parser`, hung off Yams' `class Parser`. The
  name now means the type whose file shares the most leading directories
  with the writer's, compared whole, so `Sources/Foo` shares only `Sources`
  with `Sources/FooBar`. Types equally near still fall to that first, so a
  directory every path is under, such as the scan's root, changes
  nothing. This is how supertype and extension edges in every format, a
  nesting edge that ends on a type rather than on an extension's own box
  (Mermaid draws none), `--merge-extensions`, a hidden type's stand-in, and
  the typealiases that sequence, activity and `deps --types` follow all find
  a name, apart from the cases below and #232. A nearer typealias now
  comes before a farther type.

  With `--package` nothing changes: a directory never decides among
  modules. Without it, a directory is only a guess at the module. A test
  in `Tests/FooTests` that imports `Foo` takes a `Base` in
  `Tests/BarTests` before one in `Sources/Foo`. An edge found this way,
  among types of different kinds, is still labelled as inheritance unless
  it ends on the protocol's own box. Paths are compared as the scan
  reports them: a directory argument's files come back under its real
  path, while a file argument keeps the spelling typed, so a file typed
  through a symlink, such as `/tmp` for `/private/tmp`, or with `./`,
  shares only what the two spellings have in common.

  A typealias an extension adds to a type ranks where the extension is, not
  where the type is, whether the extension spells the type directly or
  through a typealias and whether or not it is merged, and so does a nested
  type merged in with nested types hidden (#230). So `class W: Foo.X {}`
  beside `extension Foo { typealias X = R }` means that `X`, not the first
  read in another target. When an extension's member is among a dotted
  name's candidates, the name means a member of the type its first component
  means to the writer, so a nearer `Foo.X` of another `Foo` does not win. A
  `public` or `package` member of `Foo`'s body then comes before an
  extension's in another directory, since a file that sees both does not
  compile.

  That leaves these wrong, without `--package`. A writer that imports only
  `Core` takes an extension's `Foo.X` in a sibling directory before one in
  `Core`, when `Foo`'s body declares no such member for it to see (#253). A
  name built on the type around the writer, in `extension Foo` or, merged,
  in `struct Foo`, can take the `X` near it that an extension adds to another
  target's `Foo` through a typealias of it (#252). An extension equally near two
  `Foo`s extends the first read, so a directory's name can decide whose
  member it adds. And extensions equally near fall to the first read, which
  merging and edges can take differently, so with one written `extension
  Crate` and another `extension Outer`, an `extension Outer.X`'s members can
  merge into a different box than an edge of that name ends on.

  `--entry` has no file to rank from, so `--entry Alias.method` means the
  first declaration of `Alias` with a body for the method, a top-level type
  of that name before a typealias, and a typealias before a nested type of
  that name or a type the files only extend. Sequence and activity diagrams
  find a method in an `extension Alias` whichever directory claims it. In
  choosing among several declarations, a protocol requirement has no body, a
  function local to any body is no member, and a type local to one cannot be
  named from outside it, so none of them counts; macros are not expanded, so
  a function in a macro's closure reads as local to it. The activity diagram
  also passes over a function local to an initializer, accessor or closure
  for the member of that name, and draws nothing when there is no member, as
  it already did for a function local to a method.

  When several have a body, the first is meant, with no warning; name the
  aliased type to choose, as in `--entry Real.method`. That works only for a
  type with a name of its own: `--entry` takes exactly `Type.method`, so
  same-named aliased types cannot be told apart, and a nested type or
  extension that loses to a typealias with the method cannot be typed. A
  method in a nested type's own body is typed by its innermost name. An
  extension is filed under what its written name comes to, so one in
  `extension Outer.Inner`, `extension App.Real` or `extension O.Inner` is
  reached only through a typealias that comes to that same spelling, and
  counts for no other. A dotted target with a module or a typealias before
  its last part, as in `typealias Svc = App.Real`, or `typealias Svc = O.Inner`
  after `typealias O = Outer`, reaches only those extensions, not the type's
  own body, and a target of `any P` or `P & Q` is not followed. Those draw an
  empty diagram, so name the type where one can be typed. Once a type is
  chosen, the activity diagram takes the first body filed under its name, so
  a same-named type local to an initializer, accessor or closure, read first,
  can draw in its place, and the sequence diagram merges every body filed
  under the name.

- **An SVG class diagram links an extension's box to the type it
  extends** (#75). PlantUML, Mermaid and Nomnoml draw this `ext` edge,
  `Foo <.. Foo0 : ext`, and SVG drew none, so in SVG and on Studio's
  canvas an extension's box stood beside its type with nothing joining
  them. SVG now draws a dashed edge with an open arrowhead from each
  drawn extension to the type it extends. It finds the type as the text
  formats do: the type the extension's name means where it is written,
  through a typealias or a module too. It also draws no edge where they
  draw none: for an extension of a type the diagram hides or does not
  declare, under `--merge-extensions` or with extensions hidden, and
  when `relationships.dependency.exclude` matches. Like SVG's other
  edges, it has no label. The layout ranks an edge's start above its
  end, so each extension now sits above its type, and a diagram with
  many extended types is taller.

- **The CLI's help matches what the commands do** (#165). The
  `classdiagram` abstract said "PlantUML or Mermaid", though it writes
  Nomnoml and SVG too; it now names no format, since the `(values: …)`
  list ArgumentParser adds cannot go stale. The `er` abstract named only
  SwiftData and Core Data and now names GRDB and SQLite.swift as well.
  `sequence`, `activity` and `component` now say that `--format nomnoml`
  prints Mermaid text, and `state` and `er` that `--format nomnoml` and
  `--format svg` do, which no help said, though a script asking `state`
  for SVG got Mermaid with exit status 0 and nothing on stderr. Every
  `--output` help now reads `Output destination.` with its values listed
  once, not "Output format." with them listed twice, and `classdiagram`'s
  usage writes `--output <output>` rather than `--output <format>`, the
  `--format` option's placeholder. Output is unchanged.

- **A generic type keeps its kind in a Mermaid class diagram** (#164).
  The Mermaid emitter wrote a type's generic clause on its last `<<…>>`
  line, as `<<struct>> <Element>`. Mermaid reads a body line as an
  annotation only when the whole line is `<<…>>`, so `struct Stack<Element>`
  lost «struct» and gained a stray member `<<struct>> <Element>`. With
  an attribute or a `--package` module the last annotation became the
  member instead, and a clause ending in `>`, as in
  `struct Lines<T: Collection<String>>`, garbled the kind into
  `struct>> <T: Collection<String`. The clause now goes into the label
  as entities, `class Stack["Stack&lt;Element&gt;"]`, as a bound
  extension's arguments already did (#66), with several parameters
  joined by `, `. Every annotation is a line of its own. PlantUML,
  Nomnoml, SVG and Mermaid with `showGenerics: false` are unchanged.

- **`deps` filters keep the config file's other `elements` keys, and
  reach modules mode** (#161). `--public-only` and `--exclude` each
  rebuilt `elements` from scratch, so `--public-only` dropped the config
  file's `elements.exclude` and an excluded type or supertype came back.
  Each flag now sets only its own key. `--exclude` still replaces the
  file's `elements.exclude` rather than adding to it, which the reference
  and user guide now say. And `--modules` read no exclude at all, so
  `deps --modules --exclude Foundation` still drew `App --> Foundation`.
  Now an import edge is dropped when either module matches, and with
  `--package` an excluded target is left out with its edges. A pattern
  in `elements.exclude` that also matches a module or target name now
  hides it from `deps --modules` too. Output without an exclude is
  unchanged.

- **`classdiagram --sdk` resolves inferred property types again** (#147).
  `struct S { var count = 0 }` was drawn `~count` with or without
  `--sdk`, from 0.3.0 (M5) on. The typename supplement handed SourceKit
  a file with no path and `""` as the compiler's input file, so it sent
  only the syntactic `editor.open`, which knows the types written in the
  source and none inferred, and the SDK reached SourceKit nowhere. Now,
  with an SDK, each stored property that `editor.open` leaves untyped
  gets one cursor-info request against the file on disk, so it is drawn
  `~count : Int`. Each request asks SourceKit not to cancel it when the
  next arrives, which lost the types of files parsed at once. A file is
  typechecked alone, so a type declared in another file stays unwritten
  rather than drawn `_`. A file that starts with a byte-order mark gets
  its offsets moved past it, as reading it into a `String` drops it, and
  a file whose deep `[` chains were read as spaces (#148) is not
  typechecked. Without `--sdk` nothing changes: the output of the
  Bridge's and Studio's sources is byte-identical. With it, 37 members
  of the Bridge's sources and 60 of Studio's gain a type, and a run
  takes about 3 s and 5 s instead of 0.2 s. `sequence --sdk`'s help now
  says it is ignored, and the user guide, reference, troubleshooting
  guide and Studio guide say what `--sdk` does and that Studio, which
  passes no SDK, shows declared types only in both builds.
- **The activity diagram draws code inside `#if`** (#206). An `#if`
  among statements made no node, so `load()` / `#if DEBUG log() #elseif
  os(iOS) trace() #endif` / `render()` drew only `load()` and `render()`,
  and a switch case inside `#if` lost its branch. An `#if` is now a
  decision labelled `#if`, with a branch per clause labelled as written
  (`#if DEBUG`, `#elseif os(iOS)`, `#else`) and an empty `#else` branch
  when there is none. A switch case inside `#if` is a branch of its
  switch. Conditions are not evaluated, as in the other readers (#135).
- **Mermaid activity diagrams with `(`, `[` or `|` in a branch label
  render** (#206). Mermaid 11 rejects a bare edge label holding `(` or
  `[`, and with it the whole diagram, so a branch such as
  `.failure(let error)` broke it. Edge labels are now quoted. `|` was
  written `&#124;`, which Mermaid draws `&|` (`a || b` came out
  `a &|&| b`); it is now `#124;`, drawn `|`.
- **The ER and state-machine readers read declarations inside `#if`**
  (#135). They looped over a type's members, or a declaration's
  attributes, and an `#if` block is one member (or one attribute-list
  element) of neither kind, so everything in it was skipped. The class
  diagram and the call graph already read every clause.
  - ER: a SwiftData property, GRDB column, or SQLite.swift table or
    column inside `#if` was lost, and an `@Model`, `@Attribute(.unique)`,
    `@Relationship(inverse:)` or `@Transient` written inside `#if` was
    ignored. Every clause is now read. A name declared in more than one
    clause is one property, column or table, taken from the first
    clause. As `@Model` reads only a property's first `@Attribute` and
    `@Relationship` (#140), the first one of each clause is read.
  - State machines: an enum case inside `#if` was not a state, and an
    associated-value case there did not rule the enum out. Both now
    count.
  - State machines: the same assignment in each clause of an `#if`, or
    in both branches of a plain `if`, drew the same transition twice
    (and `--list` counted it twice) unless the machine was also found in
    another file. Repeats are now removed in the extractor.
  - Reaches `swiftumlbridge er` and `state`, and Studio's ER and
    state-machine diagrams, picker and dashboard suggestions. The
    activity diagram's `#if` is drawn by its own change (#206), above.

- **The ER diagram draws only the `@Model` properties SwiftData stores**
  (#140). Every annotated `var` or `let` in a model class was read as
  stored, and `@Transient` was only a label.
  - A computed property (`var display: String { … }`, or one with
    `get` / `set`) was a column, or a relationship when its type was a
    model: `var favorite: Pet? { pets.first }` drew an edge. A `static`
    or `class` property was a column. Both are now skipped. A property
    with only `willSet` / `didSet` is stored and is still drawn.
  - A `@Transient` property of a model type was drawn as a relationship,
    and `@Transient` with `@Attribute(.unique)` — or a `@Transient var
    id` — as a primary key. A `@Transient` property is now always a
    column marked transient, never an edge, a key or unique.
  - Reaches `swiftumlbridge er` in every format and Studio's ER diagram.
    Only the first `@Attribute` and `@Relationship` on a property are
    still read, as `@Model` reads them; new tests pin that.

- **A module-qualified extension reaches the type it extends** (#124).
  In package mode (`--package`, or Open Package… in Studio),
  `extension ModA.Foo` written in ModB extends ModA's `Foo`, and
  `extension ModA.Foo.Inner` its nested `Foo.Inner`. The lookup that
  finds an extension's type keyed types by their unqualified names, so
  it found no `ModA.Foo`: no format drew an `ext` edge to the type,
  `--merge-extensions` left the members in a box of their own, and a
  type nested in the extension hung off that box. A name whose first
  component is a target of the package now means the rest of the name
  in that target, for the edges of every format and for
  `--merge-extensions`.
  - The name is read as Swift reads it. The file must import the target
    or be in it. The full name is tried first, so `Networking.Request`
    is still a `Request` nested in `enum Networking`, and a type named
    like the target keeps the name a type when the file can see it: one
    in the file's own module, or in a module the file imports. Each
    file's imports are read for this, `#if` branches included, so a
    namespace `enum Analytics` in a module the file does not import
    leaves `Analytics.Event` to the target Analytics, even when the
    namespace declares an `Event` of its own, and a name inside
    `extension Analytics.Event` there is one of the target's `Event`'s
    members, not the namespace's. A module re-exported with
    `@_exported import` counts as imported by every file of the module
    that re-exports it and by every file that imports that module, down
    a chain of re-exports, so a namespace that Analytics re-exports from
    Core keeps the name a type, as in Swift. A scoped import,
    `import struct Core.Thing`, shows only the declaration it names,
    in the module or in one it re-exports.
  - A target is matched by the name Swift code writes for it, as
    SwiftPM derives it: `my_lib.Foo` reaches the target `my-lib`, and
    `_D.Foo` the target `2D`. Beyond ASCII the derivation keeps Unicode
    letters and digits where SwiftPM keeps C99's identifier ranges.
  - `ModA.Foo.Nested` also reaches a `Nested` another module adds to
    ModA's `Foo` in an extension. A typealias, or a nested type hidden
    by `showNestedTypes: false`, that another module adds to ModA's
    `Foo`, in `extension ModA.Foo` or through a typealias of `Foo`,
    ranks in that module, merged or drawn apart, so in ModA,
    `Foo.X` still means ModA's own `X`, even in the file that declares
    `Foo`. In ModB, the `Foo.X` of ModB's own `Foo`, a nested type or a
    typealias, comes first whichever file is read first; a nested type
    still does with nested types hidden, though it is not drawn: the
    edge then finds no end, rather than one on ModA's `Foo` alias. A
    module's `internal` types are still not reached from another module,
    a qualified typealias means the type it aliases, and a module may
    qualify its own types. In `extension ModA.Foo`, a supertype is
    looked for among `Foo`'s members, as Swift does; in an extension of
    a type that merely shares a target's name, it is not looked for in
    that target.
  - Of same-named types of different targets, a name means the one the
    file's imports show, with nested types drawn or hidden. A bare name
    is a type of the file's own target or of one it imports, all of it
    or that declaration, directly or through a re-export, a scoped
    import such as `import class ModB.Base` shadowing a whole one; with
    none, it is a type outside the diagram, so `class C: NSObject` in a
    file that imports only Foundation is not a target's own `NSObject`.
    A dotted name is looked up from its first component, by that rule
    and through typealiases, so after `typealias Foo = ModA.Bar`,
    `Foo.V` is `Bar.V`, and after `typealias API = Networking.API`,
    `API.Request` is `Networking.API.Request`. It means a member of the
    type it names: one declared in its body, or one an extension adds.
    Swift shows such a member in every file of a target once any file
    of it, even one that declares nothing, imports the extension's
    target, or a target that loads it in turn. After
    `extension [Int] { class Box {} }`, `Array<Int>.Box` is that `Box`
    in a file that does not import a target's own `Array`. When the
    type has no member the name could mean, as when a typealias on the
    way, an extension the diagram cannot follow or a superclass hides
    it, the name is read as it was before, but only among the types
    recorded under it as written, of the file's own target or one it
    imports, and an extension's only if the target loads it, so it may
    end on no box. With nested types hidden, such a name is written as
    the type it comes to, `Bar.V`, as for a typealias of the whole
    name, unless a type the diagram reads has that name.
    - Still unread: of the types a file sees, a target's own does not
      shadow one it re-exports, nor an available one an
      `@available(*, unavailable)` one, so a bare name takes the first
      target read (#200). A name looked up among the members of the types
      around it, or read through a module, as `ModA.Foo.V`, is ranked
      without the imports, so it may take another target's same-named
      member. `internal import` and `@_implementationOnly import` load a
      target as a plain import does, every `#if` branch's imports count,
      and a target that enables `MemberImportVisibility` is read as one
      that does not, each of its files seeing a member any of them
      loads (#201). `deps --types` still tags a supertype with the first
      target that declares its name (#202). A first component that is
      a typealias of a type outside the diagram, as
      `typealias Foo = [Int]`, is not followed, so `Foo.Box` misses the
      `Box` of `extension [Int]`; with nested types hidden, neither is
      one of a nested type.
  - A macro's conformance, such as `@Observable`'s, is the protocol of
    the framework the macro expands to, `Observation.Observable`, never
    a target's own `Observable`, in a file that imports that target or
    in the target itself. An explicit `: Observable` is read through
    the file's imports.
  - A qualifier that names no target, such as `Swift` in
    `extension Swift.String`, and every qualifier without `--package`,
    is kept as part of the name.
  - An extension that `elements.exclude` hides by its spelling through a
    module, such as `ModA.Foo`, is not merged into the type either, so
    its members stay hidden, as they did when the spelling found no
    type.
  - In every format, a name written inside `extension ModA.Foo` is looked
    for among `Foo`'s members first, as Swift does: `class Child: Base`
    there means ModA's `Foo.Base`, even beside ModB's own `Base`.
  - PlantUML, Mermaid and Nomnoml end a supertype edge written through a
    module where SVG ends it (see "PlantUML, Mermaid and Nomnoml end a
    supertype edge where SVG does" below). Such a name used to give the
    edge an undeclared node of its own. Now `struct S: ModA.Q` ends on
    ModA's `Q`, and `struct S: Lib.StoreType` on Lib's `Store`.
    `class Sub: ModA.Base` ends on `Base`, not on the box of
    `extension ModA.Base`, which is not the class. The edge is drawn
    once when the same conformance is also written without the module.
  - Still unread: a type outside the diagram, such as
    Foundation's `Calendar`, does not keep a target named `Calendar`
    from being read as a module, in a file of that target or one that
    imports it. `deps --types` draws
    `extension ModA.Foo: P` apart from ModA's `Foo`.
  - Reading names through modules costs lookups where they resolve: a
    package of deep types nested in module-qualified extensions across
    many targets draws about a third slower, and gets the edges it was
    missing. Each lookup also copies less than before, which makes
    lookup-heavy diagrams faster: one of deep types nested in plain
    extensions across many targets drew in 49 s and now takes 32 s.

- **An edge to a hidden type ends on the extension that stands in for
  it, however the edge spells the type** (#124, #153). When the diagram
  hides a type and draws its extensions, an edge to the type ends on
  one of them. Under `--merge-extensions` that is now always the box
  the extensions merged into, which is the first that names the type
  without a module qualifier, so `struct S: ModA.P` and `struct T: P`
  both reach it, and so does a type nested in the hidden type. Drawn
  apart, an edge looks first among extensions spelled the way it is,
  as before, then among those spelled with the type's own name, then
  through its module, then through a typealias. So `struct S: Alias`,
  after `typealias Alias = Real` with only `extension Real` drawn, now
  ends on that box in SVG, as it already did in PlantUML, Mermaid and
  Nomnoml, and `struct A: Real` with only `extension Alias` drawn ends
  on that one in every format, where it had no edge in SVG and an
  undeclared node in the others. Diagrams without module qualifiers
  gain such edges.

- **`relationships.dependency.exclude` matches the type an extension
  extends as that type is declared, and supertype excludes match a
  name written through its module** (#124). `Foo.Inner` hides the
  `ext` edge of `extension ModA.Foo.Inner`, and `Real` that of
  `extension Alias` after `typealias Alias = Real`, in any mode.
  `inheritance.exclude` and `realize.exclude` match a supertype written
  through its module by the type or typealias it names, so `Q` hides
  the edges of `extension ModA.Foo: ModA.Q` and `struct S: ModA.Q` in
  every format.

- **`--merge-extensions` looks each extension up once.** Finding a
  hidden type's first extension used to look every extension up again
  for each one: 300 files that each extend their own `fileprivate` type
  of one shared name took 42 s, and now take 2 s.

- **A member named with a keyword is the one a reference after a `.`
  names** (#130). A keyword must be escaped where a member is declared,
  as ``func `default`()`` or ``case `default` ``, but after a `.` Swift
  reads it as a plain name, so `self.default()`, `.default` and
  `\Book.default` name those members. The parsers read the reference as
  `default` and the declaration as `` `default` ``, so the two never
  matched.
  - Sequence diagrams drew `self.default()` and `Keyed.import()` but did
    not follow them into the methods' bodies, and marked nothing
    unresolved.
  - `--entry Keyed.default` found nothing, in `sequence` and `activity`.
    It now names ``func `default`()``, as ``'Keyed.`default`'`` does.
  - A state machine whose case is ``case `default` `` and is assigned
    or matched as `.default` drew one state with two ids, `` `default` ``
    in the initial edge and `default` in the transitions. A state
    property declared ``var `default` `` and assigned through
    `self.default` was not found, so `state --list` showed no candidate.
  - An ER relationship whose inverse was written `\Book.default` was
    drawn twice, once from each end.

  A reference after a `.` is now matched with its declaration as if it
  were written with the backticks, so nothing written with them changes.
  - A sequence diagram still labels a call as the source writes it,
    `default()`, and follows it into ``func `default`()``.
  - A state is named as its case is declared, `` `default` ``, however a
    transition writes it.
  - Entry points are still listed as declared, as ``Keyed.`default` ``.
  - After a `.`, `self`, `Self` and `init` are not member names, so
    `Maker.init()` is not ``func `init`()``.

- **A sugared extension extends Swift's type, not a project's own of
  that name** (#126). `[Int]`, `[String: Int]`, `[3 of Int]` and `Int?`
  always mean Swift's `Array`, `Dictionary`, `InlineArray` and
  `Optional`, even where the project declares a type of that name. The
  parser named `extension [Int]` `Array` and kept nothing else, so the
  type lookup took it for an extension of the project's `Array`:
  - `--merge-extensions` merged its members into that type's box, in
    every format.
  - PlantUML, Mermaid and Nomnoml drew its `ext` edge to that type.
  - SVG and Studio's canvas hung a type nested in it off that type, as
    PlantUML and Nomnoml did under `--merge-extensions` or
    `--hide-extensions`.
  - When the access levels hid the project's type, a `fileprivate
    struct Array` say, the sugared extension stood in for it, so the
    hidden type's nested types hung off the sugared extension's box.

  The parser now records the sugar. Asked which type a sugared extension
  extends, the type lookup now answers a type outside the diagram, as it
  does for an extension of `String`. The extension keeps its own box,
  gets no `ext` edge, and its nested types hang off it. A `typealias` of
  a sugared type, such as `typealias JSON = [String: Int]`, is read the
  same way.
  - Past a member path, only the base is Swift's type.
    `extension [Int].Index` extends Swift's `Index`, not one nested in a
    project `struct Array`. `extension [Int].Stats` still extends a
    `Stats` the project declares in `extension [Int]`, or in
    `extension Array` when the project has no `Array`.
  - A bare `extension Array` still extends the project's `Array`, as in
    Swift.
  - Sugared extensions of one type still share a box with each other,
    and with a bare `extension Array` when the project has no `Array`
    (#66).
  - An extension's id and label are unchanged.

- **A supertype named in a sugared extension is looked up in Swift's
  type** (follows #126). Inside `extension [Int]`, Swift looks a name up
  among the members of Swift's `Array`, then at the top level. The type
  lookup also tried a type nested in a project `struct Array`, since
  both are recorded as `Array.Base`. So
  `extension [Int] { class Sub: Base {} }` drew `Sub` inheriting the
  project's `Array.Base` rather than a top-level `Base`, in every
  format, and so did a type a level deeper and a typealias declared in
  the extension. The mirror went wrong too: inside a project
  `struct Array`, `Base` could reach the one `extension [Int]` declares,
  and a written `Array.Base` reached whichever was declared first.
  - A name built on the types around a declaration now takes only a
    member of the type they start at: Swift's `Array` for
    `extension [Int]`, the project's for a `struct Array`, or for a bare
    `extension Array` beside one.
  - A dotted name as written means the type its first component means
    there, so `Array.Base` is the project's unless a nearer `Array`,
    such as an enclosing type's `typealias Array = [Int]`, shadows it.
    Only a name two such types share is told apart.
  - `relationships.inheritance.exclude` matches the supertype the name
    now means.
  - When both `Array.Base` boxes are drawn, every format ends the edge
    on the right one (see the next entry).

- **PlantUML, Mermaid and Nomnoml end a supertype edge where SVG does**.
  They wrote the end as the supertype's name, so when two boxes shared
  it, the edge reached the first, while SVG ends it on the type the
  name means where it is written. Now they end it on that same box:
  - a supertype in the file's own `fileprivate class Base`, not
    another file's;
  - a hidden type's stand-in (#153), not another hidden type's of its
    name, nor `extension Int?` beside a hidden `protocol Optional`;
  - the type a typealias comes to, even where another box has its name:
    after Lib's `typealias StoreType = Store`, `Cache: StoreType` ends on
    Lib's `Store`, not on App's own `Store` drawn first;
  - the `Array.Base` the name means when a project `struct Array` and
    `extension [Int]` both declare one.

  Where SVG finds no box to end the edge on, the text formats wrote the
  name, and so ended it on whatever drawn box had that name. Now they
  leave the edge out, as SVG does. This covers a hidden type with no
  stand-in beside another type's box of its name, and Swift's
  `Identifiable` beside another file's `fileprivate protocol
  Identifiable`. With no box of that name, the edge is still written to
  a node of its own, as for `Codable`.

  Under `--merge-extensions`, a conformance a merged extension carries
  is now left out only when it ends on the same box as one drawn
  before it, as SVG does (#76). The name no longer decides it. So each
  file's extension of one type still conforms to its own
  `fileprivate protocol P`, and a conformance written once directly and
  once through a typealias is drawn once.

  An edge that ends on a protocol is now labelled and styled
  `conforms to`, with the realization arrow, and one that ends on a
  class `inherits`, with the arrow of the type it starts at. Both used
  to follow the first box of the name drawn so far:
  - an edge to a class took the realization arrow and the `conforms to`
    label when a protocol of the class's name was drawn first;
  - an edge from a protocol to a parent protocol drawn after it was
    labelled `inherits`.

  An edge to a hidden type follows that type too (see the next entry).

- **A conformance to a hidden protocol is drawn as a conformance**. In
  PlantUML, Mermaid and Nomnoml, an edge to a type the diagram hides,
  ending on its stand-in (#153) or written to its name, was labelled,
  styled and given its arrow from the first box of that name drawn so
  far. That box was often another file's type, or there was none, which
  gave `inherits`. So `struct U: P` with B.swift's
  `fileprivate protocol P` drew `P0 <|-- U : inherits`. With another
  file's `private protocol P` drawn first it was right by accident, and
  with a `private class P` there it was wrong again. The edge is now
  named after the type the name means, drawn or hidden: `conforms to`,
  with the realization arrow, for a protocol, and `inherits` for
  anything else. Two other cases took their name from the first box
  the same way and now inherit too:
  - an enum's raw type beside a protocol of its name drawn first, as
    in `Code0 <|.. Kind : conforms to`;
  - a type outside the diagram, whose kind the diagram does not know.
    `extension Foo: Encodable` beside `extension Encodable {}` was
    labelled `ext`, and a subclass of Foundation's `NSObject` beside
    another file's `private protocol NSObject` was a conformance.

  When a file sees a bare name in more than one target, as when one
  re-exports the other, or the sources are read without their package,
  the lookup cannot tell which one the writer means.
  If the edge then ends on no protocol's own box, it is named
  `inherits`, not after whichever module came first. This holds through
  a typealias, the writer's own included, and when the other module's
  type is a typealias of a type outside the diagram. An edge that ends
  on a drawn protocol's box stays a conformance, as the box's shape
  says. With `showNestedTypes: false`, nested types are not looked up,
  so a conformance to a nested protocol is still named `inherits`. The
  reference, the user guide and the Studio guide now say a
  protocol the sources declare, drawn or hidden, takes realization.

- **An edge to a type outside the diagram ends on an extension of it,
  however each spells the type**. After
  `typealias Describable = CustomStringConvertible`,
  `extension Describable` extends `CustomStringConvertible`, and
  `--merge-extensions` already gave both spellings one box (#125). A
  hidden type's edge already reached its stand-in through any spelling
  (see "An edge to a hidden type ends on the extension that stands in
  for it" above), but the edge to a type outside the diagram was looked
  up only among the extensions written with the edge's own spelling, in
  every format:
  - `struct T: CustomStringConvertible` reached no box, while
    `struct S: Describable` reached `extension Describable`.
  - Under `--merge-extensions`, with both spellings extended, an edge
    written with the merged-away spelling was dropped.

  Such an edge now ends on an extension of its own spelling when there
  is one, as before. Otherwise it ends on an extension spelled with the
  name the type comes to, and failing that on the first drawn extension
  written through a typealias that comes to it, its module first or
  not: under `--package`, `extension MyModule.Describable` or, in
  another target, `extension Lib.Describable` counts, and so does an
  edge written `Lib.Describable`. A type nested in an extension the
  diagram hides hangs off its type's other extension in the same way.
  - A name written inside an extension of a type outside the diagram
    may be one of that type's members, which the diagram cannot see.
    So `extension Date { typealias Style = FormatStyle }` means
    `Date.FormatStyle`, not Foundation's protocol `FormatStyle`. Such an
    extension is no other spelling's end, and `--merge-extensions` no
    longer folds it into `extension FormatStyle`. The same holds when
    the extension spells the outside type through a typealias, as in
    `extension Day` after `typealias Day = Date`.
  - A name written there that the project declares, such as its own
    `typealias Describable`, is taken as the project's, as everywhere
    else, though the outside type may have a member of that name, which
    the diagram cannot see. A name that no typealias takes is trusted
    as written. So
    `struct Stamp: CustomStringConvertible` inside `extension Date`
    ends on `extension CustomStringConvertible`, or, under
    `--merge-extensions`, on the box that extension merged into.
  - A name written inside an extension of a project type is the
    project's. This holds with nested types hidden, when the extension
    spells the type through a typealias, as in `extension Crate.Inner`
    after `typealias Crate = Outer`, when it writes the type's module
    first, as `extension MyModule.Outer` does under `--package`, and
    for a project type nested in an outside type's extension, as
    `extension Date.Box` after `extension Date { struct Box {} }`.
  - A name written inside an extension whose name is a typealias is
    looked up among its type's members, as Swift does: inside
    `extension Crate`, after `typealias Crate = Outer`, `Inner` is
    `Outer.Inner`, not a top-level `Inner`, and inside `extension Day`,
    after `typealias Day = Date`, `P` is the `Date.P` the project
    declares in `extension Date`. An extension that writes a typealias
    only as the first part of its name, as `extension Crate.Mid` does,
    is not read this way yet.
  - A typealias an extension spelled through a typealias declares is
    also known by its type's own name: after
    `extension Crate { typealias D = Date }`, `Outer.D` is `Date`, so
    `Style` inside `extension Outer.D` may be `Date.FormatStyle`.
  - Under `--merge-extensions`, a typealias an extension declares is
    read where that extension declares it, not in the scope of the type
    it merges into. It is also still known by the extension's own
    spelling, so `extension Crate.Desc` after
    `extension Crate { typealias Desc = CustomStringConvertible }` ends
    edges as it does drawn apart.

- **A chain of nested `[` no longer takes time that doubles with each
  `[`** (#148). Since swift-syntax 602, SwiftParser reads the element
  after each `[` twice, once to look for InlineArray sugar
  (`[3 of Int]`) and once as an array or dictionary type, and each read
  goes into any `[` inside it. SourceKit's parser does the same. So in
  `[[[1]]]`, `[[[Int]]]`, `[(Int, [(Int, …)])]` or `[Array<[…]>]`, each
  `[` doubled the time: a release `classdiagram` took 3.5 s at 24
  levels and 14 s at 26, a debug build 8 to 15 s at 20, and 248 levels
  never finished. Every subcommand that parses paid it, and SourceKit's
  half twice where the typename supplement runs. Nothing was printed
  while it ran, and Studio's generation could not be stopped.
  - Both parsers are now given the file with each `[` nested more than
    10 deep in other `[`, and its `]`, as a space. Every other byte is
    kept, so the rest of the file, what follows the chain included, is
    read as before, at any depth: 248 levels take about 0.2 s in a
    debug build. Brackets in comments, string literals and `#/…/#`
    regex literals do not count; those in an interpolation do.
  - A type written that deep shows spaces where those brackets were.
    No file in this repository, its dependencies or swift-syntax nests
    `[` more than 7 deep, and their diagrams are unchanged.
  - Each command prints, on stderr, one warning a file that was read
    so, naming the file, line and column, even when the command then
    fails. Studio shows them in a banner. Library callers can read the
    same notices through the new `SourceReadNotices.drain()`.

  The cause is in swift-syntax and in the Swift compiler's parser, and
  is not fixed in swift-syntax 604 or on either's `main`.

- **A sequence diagram's `Unresolved:` note sits beside the type that
  made the call** (#132). Mermaid and SVG put it beside the target of
  the last resolved call before it, or beside the entry type when there
  was none. The calls are listed breadth-first, so that target was often
  another type's, or another method's. In `Screen.start`,
  `Store.shared.load()` then `handlers[0]()` wrote
  `Note right of Store.shared`. PlantUML wrote `note right:`, which
  names no participant and hangs on the message before it.
  - Each format now anchors the note on the call's caller, the type
    the arrows already start from. PlantUML writes
    `note right of <Caller>:`, so its note moves from a message to that
    participant's lifeline, even where it was right before.
  - Studio's SVG canvas, and its PNG and PDF export, draw the note
    beside the caller too.
  - Only the note lines change. The order of the messages and notes is
    unchanged.

- **A framework name written with its module is read as that name**
  (#134). `@SwiftData.Model` is SwiftData's `@Model`, written so when
  another imported module also declares a `Model` macro, but the ER
  extractor and the class diagram compared the whole name with `Model`.
  - `er` did not take such a class for an entity, so its relationships
    were lost, an entity's property of its type was listed as an
    attribute, and a project written that way throughout failed with
    "No persisted models". Studio's ER diagram lost them too.
  - Class diagrams dropped the `Observable` and `PersistentModel` edges
    the macro adds, in PlantUML, Mermaid and Nomnoml. So did
    `@Observation.Observable`. The stereotype still shows the name as
    written, `<<SwiftData.Model>>`.
  - `GRDB.FetchableRecord` and the other record protocols did not mark
    a GRDB record, and `SQLite.Expression<Int64>("id")` was not read as
    a column.

  Only the framework's own module is accepted, so `@MyKit.Model` is
  still not SwiftData's. A member's `@SwiftData.Attribute`,
  `@SwiftData.Relationship` or `@SwiftData.Transient` is still not read,
  as SwiftData's own macro does not read it.

- **A Nomnoml dependency graph colours the nodes on a cycle** (#142).
  `deps --format nomnoml` wrote each cycle node's `[<warning> Name]`
  line after every edge, under the bare name. nomnoml keeps the first
  node of a given text, so in path mode the edge's plain box won and no
  node was red. With `--package`, whose edges write `[Name «Module»]`,
  the line named a different node, which was drawn as a loose red box
  with no edges beside a cycle that was not coloured. This happened in
  `--types` and `--modules` mode, in the CLI and in Studio's Nomnoml
  preview. The warning boxes now come before the edges, spelled as the
  edges spell them, and the `#.warning` style is written once.
  - The edges' text is unchanged. A graph with a cycle lists its cycle
    nodes first, so nomnoml may place its boxes differently.

- **A colour written as the reference writes it no longer drops the
  config file** (#138). `Color` decoded only its exact case name, so
  `lineColor: DarkGray` or `color: AliceBlue`, as the reference, its
  full schema and SwiftPlantUML write them, failed to decode. The CLI
  then dropped every setting in that file, not just the colour, with
  nothing on stderr and exit code 0: no label, filter, format, theme or
  page text from it applied. A colour name is now read in any case, and
  a diagram writes it by the tool's own name (`darkGray`) however the
  file spells it. A file that decodes today gives the same output.
  - With such a file, the diagram now follows every setting in it, so
    its format, the files and types drawn, the labels, the theme and
    the page texts can all change.
  - A hex value such as `"#FF0000"`, and a name outside the HTML colour
    list, are still not accepted. They are now reported (see *Changed*).
  - The migration guide's example used keys neither tool has and a
    stereotype with no `spot`, and failed to decode. It now decodes.

- **A relative `--package` path that climbs above the current directory
  reads the package it names** (#141). From a sibling directory,
  `classdiagram`, `deps` and `component` failed on `--package ../Pkg`
  with `The file “Pkg” doesn’t exist.`, although the directory and its
  manifest were there. `--package ..` did not fail, but ran
  `swift package describe` in the current directory, so from inside a
  nested package it read the nested package, and the diagram came out
  empty with exit 0. Foundation's `Process` drops each `..` of a
  relative working directory that climbs above its base.
  - `SPMPackageReader.describe(at:)` now gives `Process` the URL's
    absolute form, so library callers that pass a relative URL get the
    package it names too. Studio's Open Package… passes an absolute
    URL, and is unchanged.
  - The CLI reads `--package` once, against the current directory with
    each `..` removed by text, as `cd` does, and hands the same URL to
    the manifest read and to the source-file reads. An absolute path
    whose `..` climbs out of a symlink, such as `/work/lnk/../Pkg`,
    read the manifest of `/work/Pkg` and looked for its source files
    through the symlink, and drew no types; both now read `/work/Pkg`.
  - A missing directory fails with `--package <path>: no such
    directory`, naming the path as typed. It printed the same message
    as this bug, which named only the last component.

- **A suppressed conformance is no longer drawn as a supertype** (#159).
  `struct Token: ~Copyable` says `Token` does *not* conform to
  `Copyable`, but every diagram read `~Copyable` as a supertype of that
  name. PlantUML wrote `~Copyable <|-- Token : inherits`, Nomnoml drew a
  `~Copyable` box, and Mermaid rejected the whole class diagram or
  `deps` graph at the `~`, so one noncopyable type lost every box.
  `deps --types` drew the same edge in all four formats, and
  `TypeInfo.inheritedTypeNames` listed it, so Studio's dashboard counted
  it as a relationship. A suppressed entry (`~Copyable`, `~Escapable`,
  `~BitwiseCopyable`, `~Sendable`) now names no supertype, wherever it
  is written: alone, in a composition such as `P & ~Copyable`, after an
  attribute or in parentheses. The rest of the clause is drawn as
  before, and so is a generic constraint such as `<Value: ~Copyable>` in
  the type's header.
  - The diagram no longer says the type is noncopyable. A merged type
    with `extension Box: Copyable where Value: Copyable` draws only the
    `Copyable` edge, as a merged type draws every conditional
    conformance.
  - In `deps`, a type whose only entries are suppressed has no edges,
    and leaves the graph as `struct Plain {}` does.
  - An exclude written for the suppressed spelling, such as `~*`, has
    nothing left to match.
  - A Studio snapshot taken before this counted those edges, so the
    architecture diff shows the relationship count fall once.

- **A supertype named inside its enclosing type ends on the nested
  type** (#157). In `enum Outer { class Base {}; class Near: Base {} }`
  Swift reads `Base` as `Outer.Base`. PlantUML, Mermaid and Nomnoml
  ended the edge on an undeclared `Base`, which Mermaid and nomnoml
  drew as a second, empty class, and SVG drew no edge; beside a
  top-level `class Base`, all four ended it on that one. A name in a
  type's inheritance clause is now looked up as Swift does: a member
  of each type around the declaration, innermost first, then the file
  and module. A type in `extension Outer.Box` sees `Box`'s members, an
  extension's own clause is still read at file scope, and a typealias
  declared in a type reads its target the same way. An
  `inheritance.exclude` or `realize.exclude` pattern that matches the
  nested type also hides the edge, as one matching a typealias's type
  does.
- **A package dependency graph in SVG shows each node's target**
  (#144). `deps --package` labels each type with the target that
  declares it (`--types`) and each target with its kind (`--modules`),
  and PlantUML, Mermaid and Nomnoml drew those labels. The SVG built
  each node from its name alone, so every node not on a cycle read
  «class», with no target, and so did Studio's SVG canvas after
  **Open Package…**. A `--types` SVG now draws each target's types in a
  labelled grouping box, as a package class diagram does, and a
  `--modules` SVG labels each target «library» or «executable». A node
  on a cycle keeps «warning».
- **The SVG layout holds a long inheritance chain** (#150).
  `DagreLayoutEngine` ran graphre.js on the caller's thread, and
  JavaScriptCore gives a script no more stack than its thread has. The
  CLI, Studio's diagram tasks and Swift Testing call it on 512 KB
  cooperative threads, and graphre.js recurses once per rank. So a chain
  of 660 classes, or a zigzag of 893 structs
  (`struct S<i>: P<i>, P<i+1>`), made the script throw, and
  `--format svg` and Studio's SVG
  canvas drew the grid fallback, with exit 0 and nothing on stderr. The
  layout now runs on the parse's 64 MB thread, so JavaScriptCore's own
  cap of about 5 MB is the limit, a chain of about 8,400 classes. What
  the script throws is now logged at error level, where it was a
  debug-level "layout script returned undefined".
- **A layout that falls back to the grid says so** (#150). The grid
  keeps every box and edge, so nothing told the user that the boxes
  were not laid out. `LayoutGraph.fallbackReason` now holds why, such
  as the exception the script threw. `classdiagram` and `deps` print a
  warning to stderr after the diagram, with the exit status unchanged:
  `warning: the SVG layout failed (<reason>), so the boxes are on a grid`.
  Studio shows a **Boxes placed on a grid** banner above the SVG canvas.
- **Every name that shares a type annotation gets its own type**
  (#146). In `var dx, dy: Double` only `dy` has an annotation in the
  syntax, and `dx` took `Double` from the SourceKit typename supplement,
  under a key built from the names of the types around it. The
  supplement left extensions out of that key and the builder did not,
  so in `extension Point { struct Delta { var dx, dy: Double } }`, and
  for a static optional declared in an extension, `dx` was drawn with
  no type. So was the first name of
  `` var `default`, fallback: String ``, because one side kept the
  backticks. And two variables could get
  one key, so the type stored last won: a type nested in an extension
  gave its types to a top-level type of the same name (`var name = 0`
  drawn `name : String`), and so did a type nested in a function, or
  the other clause of an `#if`. The builder now reads the shared
  annotation from the syntax, so `dx` gets `Double` in the App Store
  build too, where the supplement is off. The supplement keys each type
  by the UTF-8 offset of the name, so no name takes part in the match.
- **A protocol nested in a type is drawn** (#162). Swift 5.10
  (SE-0404) allows `enum Outer { protocol Shape {} }`, but class
  diagrams walked into nested classes, structs, enums, extensions and
  actors only, so the protocol had no box in any format. Its
  requirements and supertypes were lost, `struct Square: Outer.Shape`
  ended on an undeclared `Outer.Shape` drawn as inheritance (SVG drew no
  edge), and an `extension Outer.Shape` found no type to link to or
  merge into. It is now drawn as a protocol box `Outer.Shape`, hung off
  `Outer` like any nested type, with `Square`'s conformance arrow. The
  kinds walked into now come from the same list as the kinds drawn, so
  they cannot drift apart again. A conformance written with the short
  name inside `Outer`, `Circle: Shape`, ends on `Outer.Shape` too (#157).
- **`elements.exclude` hides a nested type and its extensions
  together** (#154). `struct Inner` inside `enum Outer` was matched only
  as `Inner`, and `extension Outer.Inner` only as `Outer.Inner`, so no
  plain name hid both. `exclude: [Outer.Inner]` kept the struct, and
  with `--merge-extensions` changed nothing at all, since the excluded
  extension's members and conformance were merged into the drawn struct;
  `exclude: [Inner]` kept the extension's box. Each type is now matched
  by its own name and by its name with the types around it, and each
  extension by the name it is written with and by its last component,
  in every format and extension mode, and for `dependency.exclude` too.
  Top-level names match as before. Three things a pattern can now reach:
  - a prefix glob reaches nested types, as it already reached
    extensions of them: `Diagram*` hides `DiagramView.Tab`;
  - an extension of a type outside the diagram is matched by its last
    component: `Name` hides `extension Notification.Name`;
  - `Outer.Inner` no longer hides only the extension.

  `inheritance.exclude` and `realize.exclude` still match a supertype as
  written, and `deps --types` keeps its own match.
- **An extension written through a typealias extends the aliased type**
  (#125). The parser dropped every `typealias`, so after
  `typealias Alias = Real`, `extension Alias` was taken for an extension
  of a type outside the diagram: `--merge-extensions` kept it in a box of
  its own, it got no `ext` edge, and SVG and Studio's canvas hung a type
  nested in it off the extension box rather than `Real`. Two extensions
  through one alias got no edges. Worse, a module's own
  `typealias Inner = Outer.Inner` sent its extensions' members and edges
  to an imported `Inner`. Typealiases are now parsed, top level and
  nested, and the type lookup behind the merge, the `ext` edge and SVG's
  edge ends ranks each alias with the types of its name by Swift's
  access and file-then-module rules, then follows it, through chains and
  nested aliases. An alias of a bound generic (`Box<Int>`) resolves to
  `Box`. `extension JSON` and `extension [String: Int]` share one merged
  box. SVG's supertype edge reaches the protocol behind a
  `typealias Q = Proto`. Extension ids and labels are unchanged.
- **Sequence and activity diagrams follow typealiases too** (#125). A
  method declared in `extension Alias` was filed under `Alias`, so
  `sequence --entry Real.start` stopped at the call into it, and
  `--entry Real.helper` found no method in either diagram. The call
  graph and the activity entry finder now resolve an extension's name,
  and a call's receiver such as `Alias.make()`, through the project's
  typealiases before walking each file, by the same lookup class
  diagrams use, so a `fileprivate` alias reaches only its own file.
  The entry-point lists show the aliased type, and an entry written
  with the alias means it too. A sequence diagram now reads each file
  once with SwiftSyntax alone for participant locations, without the
  SourceKit pass it never needed.
- **A supertype written through a typealias is drawn to the aliased
  type** (#125). After `typealias Q = Proto`, `struct S: Q {}` gave
  `Q <|-- S : inherits` in PlantUML and Mermaid, and
  `[S] -:> inherits [Q]` in Nomnoml: an edge to an undeclared `Q`,
  styled as inheritance. `deps --types` drew `S --> Q`. Each now draws
  exactly what `struct S: Proto {}` gives, `Proto <|.. S : conforms to`
  and `S --> Proto`, following chains, nested and bound-generic
  aliases, a supertype a merged extension carries, and Swift's access
  rules, so a `fileprivate` alias and an internal one in another target
  are not followed. `inheritance.exclude`, `realize.exclude` and
  `elements.exclude` still match the name as written, and now match
  the aliased type's name too, in every format, SVG included: excluding
  `Proto` also hides `struct S: Q`.
- **A type written across lines is read as it is on one line** (#155).
  `struct Circle: Swift` with `.Equatable` on the next line named its
  supertype `"Swift\n    .Equatable"`, line break and indent included.
  PlantUML and Mermaid class diagrams wrote that edge over two lines,
  and Studio's bundled Mermaid rejected the whole class diagram;
  `deps --types` in Mermaid and Nomnoml sent the edge to a bare `Swift`
  node, shared by every such supertype; an edge to a declared type
  (`Outer` / `.Base`) was lost in SVG; and `--exclude` and the
  relationship excludes no longer matched. Supertypes, compositions
  (`Equatable` / `& Sendable`), generic constraints, attribute names,
  `extension Foo<…>` arguments and property types — including those
  from the SourceKit typename supplement, as in `var low, high:` — are
  now read on one line: a line break is dropped beside `.`, `(`, `[`,
  `<` and before `)`, `]`, `>`, `,`, and is one space elsewhere. Text
  written on one line reads as before.
- **A parenthesized supertype is drawn to the type inside the
  parentheses** (#160). Swift reads `struct Foo: (P)` as `struct Foo: P`,
  and `(P & Q)` and `(P) & Q` as `P & Q`, but the supertype was named by
  its text: `(P)`, or `(P` and `Q)` for `(P & Q)`. So the edge ended on
  a box of that name, not on the declared `P`, and was drawn as
  inheritance; SVG drew none; Studio's bundled Mermaid rejected the
  whole class diagram or `deps` graph; excludes written for `P` missed
  it; and `er` did not take `(FetchableRecord)` as a GRDB record. Each
  inherited type is now read without its parentheses, alternating with
  #152's attributes (`(@MainActor P)`, `@unchecked (Sendable)`,
  `@MainActor ((P))`), and a composition is split into its parts on the
  syntax tree rather than at each `&` in its text.
- **An `&` inside one supertype's name no longer splits it.**
  `final class Sub: Base<any P & Q>` drew edges to `Base<any P` and
  `Q>` in PlantUML, Mermaid and Nomnoml class diagrams and in `deps`,
  and `` struct File: `Read & Write` `` drew them to `` `Read `` and
  `` Write` ``. Since #160 the parser splits a composition into its
  parts itself, so the class-diagram linking and `deps` no longer split
  a name at `&` again: `Sub` draws one edge to `Base`, and `File` one to
  `` `Read & Write` ``. SVG already drew them so.
- **A call receiver written across lines is the receiver written on
  one line** (#133). `Store` / `.shared` / `.load()` on three lines named
  its participant by its text, line breaks and indent included, so it
  was a participant apart from `Store.shared`, and each Mermaid and
  PlantUML line naming it was split. A comment line inside the receiver
  became part of its name. The `Unresolved:` notes of sequence diagrams
  (`{` / `1 + 2` / `}()`) and state-machine `where` guards did the same.
  All three now read as #155's types do. A name in them is also read
  without needless backticks, as receivers already were:
  `` `handlers`[0]() `` is noted as `handlers[0]()`.

- **A long chain or cycle no longer crashes `deps` or the component
  layout** (#149). `DependencyGraphModel.detectCycles` recursed once per
  node on its search path, on the caller's thread — a cooperative thread
  in the CLI and in Studio's detached tasks. A cycle of 379 types (an
  inheritance chain, a protocol refinement chain, or folders that import
  each other) overflowed that stack in a debug build, and about 3,000 in
  a release one; a chain that long crashed on some runs, depending on
  where the search started. The process died with SIGILL or SIGBUS and
  wrote nothing. Studio runs the same search whenever the selection
  changes, so opening such a folder would quit the app.
  `component --format svg` (and Studio's native component canvas) did
  the same on a line of about 350 targets, in `ComponentSVGRenderer`'s
  layering. Both walks now keep their own path instead of recursing; a
  cycle of 10,000 types and a line of 10,000 targets hold. The component
  rows are unchanged.
- **`deps` marks every type on a cycle, on every run** (#143).
  `detectCycles` marked only the search path at each back edge, so a
  node reached through an already-finished part of a cycle was left out,
  and which nodes were left out followed a `Set`'s per-process order. It
  now uses Tarjan's strongly connected components: a node is on a cycle
  when its component has more than one node or it has an edge to itself.
  Nodes are visited in the order the edges name them, so the cycle note,
  Mermaid styles, SVG `warning` headers and Studio's cycle insight no
  longer change between runs.

- **A merged extension of a hidden type keeps its box** (#153). With
  `showExtensions: merged` (`--merge-extensions`), an extension of a type
  the diagram hides — a `fileprivate` type under the default levels, an
  internal one in a public-only diagram, a nested type `elements.exclude`
  names — was merged into that type, and went with it: its members, the
  conformances it declares and the box its nested types hang off. So
  `extension Foo: P { func f() {} }` on a `fileprivate struct Foo` drew
  only `P`, where `--show-extensions` draws the extension, `f` and the
  edge. In the text formats an edge to the hidden type could also end on
  an empty box of its name.
  - The hidden type's first drawn extension now stands in for it, as it
    does when extensions are drawn apart, and its other extensions merge
    into that box. With one such extension, `.merged` draws exactly what
    `.all` draws, in every format.
  - A type the diagram draws merges as before, and an extension excluded
    with its type stays out.
  - Studio always draws extensions apart, so it is unchanged.
- **An attributed conformance is drawn to the type it names** (#152).
  `final class Box: @unchecked Sendable` named its supertype
  `@unchecked Sendable`, and `@MainActor P` was `@MainActor P`. So:
  - the edge ended on a box of that name, not on `Sendable` or on the
    protocol `P` the sources declare. To a declared `P` it was drawn as
    inheritance, `<|--` labelled `inherits`, and SVG drew no edge to `P`
    at all;
  - Mermaid rejected a whole class diagram or `deps` graph over one
    such name, and `@unchecked Sendable` is common in Swift 6 code;
  - `relationships` excludes written for `Sendable` or `P` missed it,
    and so did `deps --exclude` and `elements.exclude` in `deps`;
  - `er` did not take `nonisolated FetchableRecord` as a GRDB record.

  Each inherited type is now read without the attributes and specifiers
  that say how it conforms (`@MainActor` and other global actors,
  `@preconcurrency`, `@retroactive`, `@unchecked`, `@unsafe`,
  `nonisolated`), in every diagram, in `deps` and in
  `TypeInfo.inheritedTypeNames`. Studio draws its class and dependency
  diagrams with the same code, so its previews and canvas change too.
  - The attribute is not drawn. An exclude written for the attributed
    name, such as `@unchecked*`, no longer matches it; write the plain
    name.
  - A conformance written with `@retroactive` in one `#if` clause and
    without it in the other is one conformance, so a merged type draws
    it once.
  - In Swift 6, `@MainActor (P)` applies the attribute to `(P)`, and is
    drawn as `P` is (#160). Its box was named with the attribute.
  - `~Copyable` is not an attribute, and was drawn as before; since
    #159 it is not drawn at all.
- **Merged extensions keep the conformances they declare** (#76). With
  `showExtensions: merged` (`--merge-extensions`), an extension's
  members were folded into its type and its inheritance clause was
  dropped, so `extension Foo: P {}` drew no edge from `Foo` to `P` in
  any format. Every extension of a type the sources declare lost its
  conformances, with members or without, the common empty
  `extension Foo: Codable {}` included. A type the sources only extend,
  such as `String`, kept its first extension's conformances and lost
  the rest.
  - The type now draws each conformance its merged extensions declare,
    after its own supertypes, with the arrow, label and SVG style its
    own clause would give it: `extension Plain: Codable {}` merged draws
    what `class Plain: Codable {}` draws.
  - SVG looks each one up where its extension is written, as it does
    for the extension's own box, so a `fileprivate protocol P` in the
    extension's file is the `P` it ends on, even when the type's own
    file declares another.
  - A conformance written the same way twice, as in both clauses of an
    `#if`, is drawn once. SVG tells repeats by the protocol they end
    on, so it still draws one edge to each of two same-named protocols.
    Ids a carried conformance's edge uses are reserved, as for a type's
    own (#54).
  - `--show-extensions` and `--hide-extensions` draw what they drew.
- **A deeply nested expression no longer crashes the CLI** (#71). Every
  parse recursed once per level of nesting in the source, on whatever
  thread called it. Swift concurrency runs the CLI's commands and Swift
  Testing's tests on cooperative threads with 512 KB stacks, so 18
  nested calls (`f(f(…f(0)…))`) killed a debug build. A release build,
  which the Homebrew formula builds, died at 55 where the SourceKit
  typename supplement runs (`classdiagram` without `--sdk`, `deps
  --types`, `sequence`, `component`) and at about 80 elsewhere. The
  process died with SIGBUS or SIGILL, with no error and no diagram, in
  every subcommand that parses. Studio generates on the same kind of
  thread.
  - Each parse now runs on a thread with a 64 MB stack, at the
    caller's quality of service, so the CLI, Studio and the framework's
    own callers are all covered.
  - The SourceKit typename supplement no longer writes SourceKit's
    response as JSON and parses it back. In a release build that was the
    recursion that overflowed first, and it cost an encode and a decode
    for every file: `classdiagram` and `deps --types` now take about a
    third less time on this repository's sources, and half on
    swift-syntax's. The types it reads are unchanged.
  - A debug build (`swift run`, `swift test`, Studio's Debug
    configuration) now parses as deep as a release build, 256 levels.
    It used to stop at 20 and silently drop the rest of the file. Past
    256 levels every build still drops the rest of the file, counting
    each `(`, `[`, `{` and `#if`, which both user guides now list as a
    known limitation.
- **A comment beside a name is not part of it** (#128). The ER,
  state-machine and call-graph readers read a name with the comment
  after it on its line and the comment lines above it. So:
  - `@Model // persisted` was not an entity, `@Transient // cached` not
    transient, and `var owner: Owner? // may be nil` not a relationship.
  - `var state: Light // current` was not a state machine.
  - A comment line above `Store.shared.load()`, or a comment after
    `Store.shared`, left the call unresolved or named its participant
    `Store.shared // the singleton`.
  - Activity labels, state guards and the `Unresolved:` notes of
    sequence diagrams held the comment: `// load first` above `load()`
    labelled the action `// load first load()`.

  A comment between a name's tokens on one line is unchanged, and stays
  in labels; one beside a line break inside a type is dropped (#155).
  `@Attribute`'s options and `@Relationship`'s `inverse:` are now read
  from the syntax rather than searched for in the arguments' text:
  - `@Attribute(.externalStorage, /* not .unique */ originalName: "c")`
    and `@Attribute(originalName: "legacy.unique")` are no longer
    unique. Nor is a `.unique` given to another argument, as in
    `originalName: Legacy.unique` or `.transformable(by: Legacy.unique)`.
  - A comment holding `inverse:` no longer gives a relationship an
    inverse, or hides the one it has.
  - An inverse key path names its last property, so
    `\SchemaV1.Book.writer`, for a model nested in a `VersionedSchema`,
    and `` \`v1.2 Book`.author `` name `writer` and `author`, not `Book`
    and `2`.
- **A name written with backticks it doesn't need is the name without
  them** (#123). In Swift, `` `Plain` `` and `Plain` are one identifier,
  but every parser read a name exactly as it was written. So:
  - `` extension `Plain` `` was never merged into `struct Plain` or linked
    to it.
  - `` class Sub: `Base` `` drew its edge to an undeclared `` `Base` ``, and
    `` struct Conformer: `Proto` `` drew a conformance as inheritance. SVG
    dropped both edges.
  - In sequence and activity diagrams, a call written `` `Plain`.make() ``
    was unresolved, and calls made from a method of `` extension `Plain` ``
    were lost.
  - An ER `` @Model final class `Pet` `` was not the end of a `[Pet]`
    relationship.

  Every name the parsers read is now read as Swift reads it: types,
  extensions, supertypes, generic parameters, attributes, members, enum
  cases, call receivers, ER entities and properties, state machines,
  GRDB and SQLite.swift tables, and imports. In an expression,
  `` `self` `` and `` `Self` `` are `self` and `Self`.
  - A name that needs its backticks where it is declared keeps them,
    so its ids are unchanged: a raw identifier (`` `Foo Bar` ``), a
    keyword (`` `default` ``), and `Type` or `Protocol`, which a type
    member must escape. After a `.` a keyword needs no backticks, and
    such a reference is read with them, as its declaration is (#130).
  - `--entry`, `--state` and exclude patterns (`elements.exclude`, the
    relationship excludes and `deps --exclude`) take either spelling.
  - A label changes only where the source wrote needless backticks:
    `` case `package` `` now lists as `package`.
  - In Studio, a state diagram saved with such a name, as in
    `` `Lamp`.Light ``, reopens on the same state machine.
  - A call on `self` written after a comment line is followed in
    sequence diagrams. The comment was read as part of the receiver, so
    the call was left unresolved.
- **A repeat declaration's supertype edges start at its own box, with its
  own arrow** (#68). PlantUML, Mermaid and Nomnoml class diagrams drew
  every supertype edge from the first box with the declaration's name.
  So:
  - `extension Foo: P` drew `P <|.. Foo` from the struct's box, though
    in PlantUML and Nomnoml its nested types already hung off the
    extension's box `Foo0`.
  - Of two `#if` branches that each declare `class PlatformView`, the
    first box got both superclasses, which Swift does not allow, and the
    second got none.
  - Of two extensions of an undeclared `String`, the first drew both
    conformances, and `String0` had no edge at all.

  A repeat also took the first declaration's arrow, so
  `extension Foo: Codable` was drawn `Codable <|-- Foo` after a struct,
  `Codable -- Foo` after an enum or actor and `Codable <|.. Foo` after a
  protocol, but `Codable <.. String` for an undeclared type. Each
  declaration now draws its supertype edges from its own box, as SVG and
  the Studio canvas already did, and with its own kind's arrow. An
  extension's are drawn with `<..`, so `extension Foo: Codable` gives
  `Codable <.. Foo0 : inherits`. A supertype the diagram declares as a
  protocol still takes `<|..` from any declaration. Studio's PlantUML,
  Mermaid and Nomnoml previews and text exports change with the CLI.

  A first declaration's edges are unchanged, except where another type's
  name garbled them. Each arrow was stored beside each name's
  relationship, under the type's name with `LinkType` appended:
  - With `protocol P {}` and `struct PLinkType {}`, `struct S: P` was
    drawn `P inherits S` (`[S] inherits conforms to [P]` in Nomnoml),
    which no format parses. It is now `P <|.. S : conforms to`.
  - With `class Foo {}`, `class Child: FooLinkType {}` drew its edge with
    no label or style, because `Foo`'s arrow was read as the relationship
    of `FooLinkType`. It is now `FooLinkType <|-- Child : inherits`.
- **`--package` gives the same diagram on every run, and labels a type
  with the module that declares it** (#70). `classdiagram --package`,
  `deps --package --types` and Studio's Open Package… read the package's
  files in hash order, which Swift seeds anew in every process and for
  every dictionary. So the same package's diagram changed from run to
  run, and in Studio from one regeneration to the next:
  - Declarations and edges came in a different order in every format,
    and the SVG layout moved.
  - Extension aliases were renumbered, and which of several same-named
    declarations kept the plain name, and with it its module stereotype,
    changed.
  - `--merge-extensions` merged members in a different order, and a type
    no target declares took its module from whichever extension came
    first.

  The files are now read in path order, sorted by byte, so
  `Sources/Zed` comes before `Sources/app`. `deps --types` also labelled
  each type with the module of the last edge that named it, so a type
  another target extended could be labelled with that target. In
  SwiftUMLBridge itself, `DiagramFormat` and `ClassDiagramOutput` came
  out `<<swiftumlbridge>>`, the CLI target that extends them, on some
  runs. A type now takes the module of the target that declares it,
  nested types included. A type no target declares takes the first
  target, in path order, that extends it. `deps --modules --package` and
  `component` were not affected.
  - `deps`' cycle highlighting could still change between runs, for a
    graph with a cycle, in path mode too: `detectCycles` found a
    different set of cyclic nodes depending on where its search started
    (#70). #143's fix, above, settles that.
- **An extension's `ext` edge ends on the type it extends** (#72).
  PlantUML, Mermaid and Nomnoml class diagrams drew the edge only when a
  drawn type's short name equalled the extension's full name. So
  `extension Outer.Inner` was never linked to the nested `Outer.Inner`,
  and no qualified extension of a nested type got its edge. With a nested
  `Bar.Foo` drawn, a second top-level `extension Foo` was linked to the
  first, as if one extension extended the other. The edge now ends on the
  type the extension's name means where it is written, found by the
  lookup that SVG's edges and `--merge-extensions` use (#107). With two
  types of a name, that is the one in the extension's file or module. An
  extension of a type the diagram hides gets no edge, rather than one to
  a drawn type that only shares its name.
- **`--merge-extensions` no longer slows down cubically with same-named
  private types.** Deciding whether a type nested in a `private` or
  `fileprivate` extension is visible from another file looked up the
  type that extension extends before checking the nested type's own
  access, which already hides it. With 300 files that each nest such a
  type and extend it, a merged class diagram took 2.6 s; it takes 0.26 s
  now.
- **Nomnoml class diagrams parse again, and every edge ends on the box it
  names** (#69). Two defects broke Nomnoml class diagrams in the CLI's
  `--format nomnoml`, in Studio's preview and in exported source:
  - Every inheritance, conformance and extension edge ended in
    ` : label`, which is Mermaid and PlantUML syntax. nomnoml reads a
    label only beside the arrow, so it rejected the whole diagram. With
    the default labels, any diagram with one of these edges drew nothing.
    The label now goes by the arrow, as in `[Circle] -:> inherits
    [Base]`. In a configured label, brackets become parentheses, since a
    `[` would end it, and line breaks become spaces, since nomnoml reads
    a line that starts with `//` or `#` as a comment or a directive.
  - nomnoml names a node by its `id=`, or else by its title. The emitter
    wrote no id, but every edge named a node by its alias. So these got
    an empty box of their own on each edge, while their real box got
    none: a nested type, every extension after the first of its name,
    and any type whose header carries generics, attributes or a
    `--package` module. Declarations that share a title (`String` and its
    extensions, `A.Inner` and `B.Inner`) merged into one box, which kept
    only one set of members. Each declaration now carries its alias as
    its id, as in `[<extension id=Foo0> Foo|~bar()]`.
  - In an id, a space becomes a no-break space, so the box nomnoml draws
    for an undeclared supertype such as `` `Foo Bar` `` shows a
    plain space. The other characters nomnoml takes as syntax appear only
    in raw identifiers. They are percent-encoded: `` `a|b` `` becomes
    `` `a%7Cb` ``.
  - Tests now parse the generated text with the bundled `nomnoml.js`,
    through JavaScriptCore.
- **An extension written with generic arguments or sugar is an extension
  of the type it names** (#66). `extension Foo<Int>` (SE-0361),
  `extension [Int]`, `extension [String: Int]` and `extension Int?` were
  named after their whole text, which class diagrams used as the
  element's id. Mermaid then rejected the whole diagram, in the CLI and in
  Studio's preview; PlantUML read `as Foo<Int>` as a second `Foo`; no
  `ext` edge was drawn; `--merge-extensions` left the extension apart; a
  type nested in it kept the brackets even with extensions hidden; and
  `extension Foo<Swift.Int>` was labelled `Int>`. They are now named
  `Foo`, `Array`, `Dictionary` and `Optional` (`Outer.Inner` for
  `Outer<Int>.Inner<String>`, `InlineArray` for `[3 of Int]`), so every
  format draws, aliases (`Foo0`), links, merges and excludes them exactly
  as `extension Foo where T == Int`.
  - While `elements.showGenerics` is on, the arguments they bind stay
    visible: PlantUML `as Foo0<Int>`, Mermaid `Foo&lt;Int&gt;` (rendered
    `Foo<Int>`), Nomnoml `Foo <Int>`, and the SVG and Studio canvas label
    `Foo<Int>`. Sugar reads as the type it stands for (`Array<Int>`). A
    merged box holding differently bound extensions shows none. In
    PlantUML's generic part, which ends at the first `>`, a function
    type's arrow reads `→` (`Array<() → Void>`); a supertype's arguments
    get the same, so `class D: Base<() -> Void>` no longer breaks the
    diagram.
  - Sequence, activity and state diagrams name the type the same way: a
    method of `extension Foo<Int>` is entered as `Foo.run`, not
    `Foo<Int>.run`. A Mermaid sequence diagram with such a participant now
    parses, `Foo<Swift.Int>`'s methods can be entered, and a state machine
    driven from such an extension is found. A call on the type as the
    extension writes it, `Foo<Int>.make()`, `Outer<Int>.Inner.make()`,
    `Int?.make()` or `[Int].make()`, is followed into the extension, and a
    call on an instance of a nested type, `Foo.Bar().run()`, resolves to
    `Foo.Bar` rather than `Foo.Bar()`.
  - `elements.exclude`, `relationships.dependency.exclude` and
    `deps --exclude` match these extensions by the base name: `Foo` now
    also hides `extension Foo<Int>`, and a pattern written `Foo<Int>` no
    longer matches. `deps --types` draws their conformances from `Foo` or
    `Array`, and `TypeInfo.name` reports the base name.
  - Each such extension that is not the first element of its base name
    now takes a numbered alias (`Foo0`), so later numbered aliases in the
    same diagram move up by one per such extension.
  - Nomnoml now gets the `ext` edge, as for every other extension.
  - Studio history entries keep the script and entry point they were saved
    with: regenerate an old Mermaid diagram, and pick an entry point saved
    as `Foo<Int>.run` again.
- **Nomnoml escapes brackets in a node's header.** `class D:
  Base<[Int]>` gave `[<class> D <[Int]>]`, which nomnoml rejects; it is
  now `[<class id=D> D <(Int)>]`, escaped as members already are. An
  attribute's arguments (`@Wrap<[Int]> struct Model {}`) and a raw
  identifier's name are escaped the same way.
- **A type nested in a hidden type no longer hangs off a drawn element of
  the same name in PlantUML and Nomnoml** (#117). When the diagram does
  not draw a nested type's parent, the edge named that parent by its
  qualified name (#67), which for a top-level type is its short name, and
  so can be the id of a drawn, unrelated element. With `fileprivate struct
  Foo { struct Inner {} }` in one file and `extension Foo { func bar() {}
  }`, or a `private struct Foo`, in another, the diagram drew `Foo +--
  Foo.Inner` onto that other element. With extensions hidden, a type
  nested in an extension hung off the first type of the extended name, not
  the one the extension sees. The edge now ends where SVG ends it: on a
  drawn extension that stands in for the hidden type, or on the type a
  hidden extension extends. Otherwise it still names the parent by its
  qualified name, unless a drawn element already has that id; then, as in
  SVG, it is not drawn.
- **SVG class diagrams draw only the types the other formats draw** (#74).
  `LayoutGraphBuilder` kept every declaration of a drawable kind, so
  `showExtensions: none` (`--hide-extensions`), `elements.exclude` and
  `elements.havingAccessLevel` hid nothing in SVG. The default access
  levels leave out `fileprivate`, so even an unconfigured SVG diagram, in
  the CLI or on Studio's native canvas, drew `fileprivate` types that the
  PlantUML and Mermaid ones hide. SVG now keeps what the text formats
  keep, filtered after extensions merge, so a hidden type takes its
  merged extensions with it. A hidden type still decides which type its
  name means where Swift can see it: an edge to it ends on a drawn
  extension of that very type, or is dropped, and never moves to a
  same-named type in another file or module. A `private` or `fileprivate`
  type takes no name written in another file, nor one below `package` a
  name written in another module. A type is as visible as the most
  restrictive of itself, the types and the extension enclosing it, and
  the type that extension extends. (The text formats now end a supertype
  or conformance edge where SVG does, see "PlantUML, Mermaid and
  Nomnoml end a supertype edge where SVG does"; a nested type's edge
  follows SVG too, see above.)
- **`relationships.realize.exclude` and `relationships.dependency.exclude`
  now hide edges** (#113). Both were decoded but never read, so the
  reference's own `realize.exclude: [Codable, Sendable]` hid nothing.
  - `realize.exclude` is pooled with `inheritance.exclude`: a name in
    either list hides every inheritance or conformance edge to that class
    or protocol. A conformance to a protocol the diagram does not declare,
    such as `Codable`, is labelled and styled as inheritance, and
    `inheritance.exclude` has always reached conformances, so a list for
    conformances alone could not have hidden it. A config that uses only
    `inheritance.exclude` draws exactly what it drew before in PlantUML,
    Mermaid and Nomnoml.
  - `dependency.exclude` matches the extended type's name and hides only
    the `<..` edge from an extension's box to that type. The box, its
    alias and its own conformances stay.
  - SVG class diagrams now honour `inheritance.exclude` and
    `realize.exclude`; they read no relationship setting before.

  The reference's arrow table had its arrows reversed, and it, the user
  guide's and the Studio user guide's illustrated conformance with
  `Equatable` or `Codable`, which are labelled as inheritance; all three
  are corrected (#137). The Studio guide now also says which arrow a
  conformance to an undeclared protocol gets, and what the SVG canvas
  draws. The reference now says that a `relationships:` block replaces
  the inheritance and realize labels.
- **A `{…}` group in `files.include` or `files.exclude` now stands for one
  entry per option** (#58). Each group became a regex alternation instead.
  Its options were escaped with an old copy of the escape class, then
  spliced in without the glob translation.
  - A `*` or `?` after a character acted as a regex quantifier, so
    `{Foo*,Bar}.swift` missed `FooKit.swift`.
  - `^` and `$` became anchors, so `{a^b,c}.swift` never selected
    `a^b.swift`.
  - An option that started with `*` or `?`, or held `**` anywhere, made
    the regex invalid. The whole entry then matched nothing, logging only
    to the system log. So `--exclude '**/{Mock*,*Kit}.swift'` and
    `{Sources/**,Tests/**}` excluded no file.
  - A group of plain directory names, such as `Sources/{App,Core}`,
    matched no file inside them.
  - An option naming a symlinked or absolute directory was not resolved.

  A brace entry now means exactly the list of its expansions, each a whole
  glob. Groups can nest, and spaces around an option are dropped. A plain
  option is a plain entry: `Sources/{App,Core}` now works as
  `Sources/App,Sources/Core` does. The glob reference says so, notes that
  braces expand only in `files.include` and `files.exclude`, and corrects
  the description of a plain string, which matches the path it names
  and what lies inside it, not a substring anywhere.
- **A type nested in a hidden type no longer hangs off an unrelated type
  with the hidden type's short name** (#67). In PlantUML and Nomnoml,
  the edge from a drawn nested type to a parent the diagram does not draw
  named that parent by its short name. With `struct Outer { fileprivate
  struct Foo { struct Inner {} } }` and a top-level `struct Foo {}`, the
  diagram drew `Foo +-- Outer.Foo.Inner`, nesting `Inner` in the wrong
  `Foo`. A public-only diagram (`havingAccessLevel: [public]`) did the
  same for every internal container of a drawn public nested type. The
  edge now names a hidden parent by its qualified name (`Outer.Foo +--
  Outer.Foo.Inner`), and alias reservation (#54) reserves that name
  instead of the short one. Edges to a merged-away or hidden extension
  are unchanged, because an extension's name is already the extended
  type's full name. Mermaid draws no nested-type edges and SVG names
  parents by their full name, so neither changes.
- **A merged extension's members go into the same-named type its nested
  types hang off** (#107). With two types of one name, `mergeExtensions` took
  the first, ignoring the extension's file and module. The SVG edge from
  a type nested in that extension already preferred the type in the
  same file, then the same module (#55). So `--merge-extensions --format
  svg` could draw `bar()` on one `Foo` and `Foo.Inner` hanging off the
  other. Under `--package`, file order is hash order (#70), so in every
  format the `Foo` that received the members changed from run to run.
  Merging now picks its type by the lookup edges use: the nearest
  same-named type that Swift's access control lets the extension see
  (#74), so never a `private` or `fileprivate` type in another file or
  an internal one in another module. An extension that can see none
  extends a type outside the diagram and keeps its own box, which later
  such extensions merge into. A type nested in a merged extension now
  hangs off that type in every format, while keeping the extension's
  access. When that type is hidden, the edge ends as for any parent the
  diagram does not draw (see above).
- **SVG class diagrams with merged extensions list each merged member once
  and draw a type nested in an extension once** (#73). For `.svg`,
  `DiagramScript` prepared the parsed items twice: once for text
  definitions it then discarded, and once in `LayoutGraphBuilder`.
  Preparation edited the shared `SyntaxStructure` objects in place. It
  appended each extension's members to its type and set their `<&bolt>`
  suffix. So with `--merge-extensions --format svg`, or a config with
  `showExtensions: merged` and `format: svg`, the second pass listed every
  merged member twice and drew a second box for a type nested in an
  extension. `.svg` now skips the unused text definitions. Preparation
  now runs in one function shared by the text emitters and the SVG
  builder, on a private copy of the items. Repeated or concurrent
  diagrams from one parse now give the same output, and a `.merged` run
  no longer leaves `<&bolt>` on a later `.all` one.
- **A PlantUML diagram reaches planttext.com whole** (#57). `DiagramText`
  deflated the script with `compression_encode_buffer`, passing the
  string's `Character` count as both the number of bytes to read and the
  size of the output buffer. A diagram with more UTF-8 bytes than
  `Character`s — any non-ASCII text, such as a `Café` type, a `naïve`
  property, a CJK name or an emoji, and also a `\r\n` line break, which
  is one `Character` — lost its last `utf8.count − count` bytes, so
  `@enduml` and then the last declarations never reached the renderer. A
  script that did not compress below its own length came out as `""` and
  the URL had no payload: the smallest deps graph, `@startuml\n@enduml`,
  and a one-edge graph both did. Every generated script's PlantUML URL
  went through it — the CLI's `browser` and `browserImageOnly` output and
  Studio's preview of a freshly generated diagram. `DiagramText` now uses
  `NSData.compressed(using: .zlib)`, which reads every byte and sizes its
  own output. It is the same encoder, so a script the old call encoded
  whole — ASCII with no `\r\n`, compressing below its own length — still
  gets the same payload. If compression ever fails, the payload falls
  back to PlantUML's uncompressed `~h` hex form instead of an empty
  string. The `encodeText()` tests only checked for a non-empty result on
  long ASCII input; they now decode the payload and compare it with the
  script.
- **A module or type name with a backslash or line break is laid out by
  dagre again** (#60, #81). `DagreLayoutEngine` pastes node ids, module names
  and cluster ids between `"` in the script it runs on JavaScriptCore,
  and escaped only `"`. A deps `--modules` node is a directory name, and
  macOS allows `\` and newlines in those. `Old\Code` evaluated to
  `OldCode`, so dagre's result no longer matched the node, which stayed
  at (0, 0) with its edges unrouted. `Trail\` escaped the closing quote,
  and a raw LF or CR ended the literal; either way the script failed to
  parse and the whole graph dropped to the grid fallback. This reached
  `swiftumlbridge deps --modules --format svg` and the modules graph on
  Studio's native canvas. Every interpolated string now goes through
  `jsStringLiteral`, which JSON-encodes it and also escapes U+2028 and
  U+2029, so the literal evaluates back to exactly the name.
- **The fallback layout no longer overlaps boxes or drops edges** (#61).
  When dagre gives no result, `DagreLayoutEngine` lays the graph out on a
  grid. Each cell was a fixed 250 × 200 px, whatever the node size, so a
  label or member line of 31 or more characters made neighbours overlap
  and pushed the outer columns off the canvas, and a node with 9 members
  ran off the top or bottom. The fallback also gave no edge any points,
  so both the SVG renderer and Studio's native canvas drew bare boxes
  with no relationships. Each cell is now the largest node plus dagre's
  60 px spacing, inside dagre's 20 px margin. Each edge is drawn as a
  straight line from border to border with its label at the midpoint.
- **A node whose name starts with `cluster:` is laid out as a node.**
  `DagreLayoutEngine` gave each module's cluster the dagre id
  `cluster:<module>` but used every node's own id unchanged, then read
  back anything starting with `cluster:` as a cluster. A deps `--modules`
  directory named `cluster:Core` — or a raw-identifier type — was drawn
  at (0, 0), half off the canvas, with an empty `Core` module box beside
  it. A node whose id was exactly another cluster's, such as
  `cluster:Core` in module `Core`, was the same dagre node as that
  cluster, so the script failed and the graph dropped to the grid with no
  module boxes. Nodes now take the dagre id `node:<id>`, so the two
  namespaces can no longer meet.
- **Two names that sanitize alike are no longer drawn as one node.**
  `DepsScript.mermaidId` and `ComponentScript.safeAlias` rewrite several
  characters to `_`, so `Outer.Inner` and `Outer_Inner` both became the
  identifier `Outer_Inner`. The deps Mermaid emitter then declared both
  under that one id: the renderer drew a single node with the second
  label, the first type vanished, and its edges joined the other's. The
  component PlantUML and Mermaid emitters had the same flaw, and in
  Mermaid a provided interface (`A` + `B` → `A_B`) could also merge with
  a component named `A_B`. Each emitter now hands out identifiers from a
  per-diagram `DiagramIdentifiers` table: the first name keeps its
  sanitized id and a colliding name gets `_2`, `_3`, …. A diagram with no
  collision is unchanged byte for byte. Found by an injectivity property
  prototyped in SwiftInferProperties against SwiftUMLBridge.
- **An if/guard join in an activity diagram now sits below its longer
  branch** (#53). `ActivitySVGRenderer.computeRows` promised longest-path
  layering but kept the first row it gave each node, so when branches of
  different length met, the join took its row from the shorter one. It
  landed level with or above the longer branch's last node, and the edge
  into it was drawn as a dashed loop back-edge — in `.svg` output and on
  Studio's native activity canvas, which shares `ActivityLayout`. Rows now
  come from a DFS from the start node that sets aside back-edges, then
  Kahn's algorithm over the remaining edges, so every predecessor is
  placed before its successor. Nodes start never reaches still go to row 0
  and cannot stall the pass.
- **A class-diagram extension no longer takes another type's id** (#54).
  `DiagramContext.uniqName` gives a repeated name the next value of one
  diagram-wide counter as a suffix, and never checked the result. So
  `struct Foo0 {}`, `struct Foo {}`, `extension Foo {}` declared the
  extension as `Foo0` — Mermaid `class Foo0["Foo"]`, PlantUML
  `class "Foo" as Foo0` — alongside the real `Foo0`, and the `ext` edge
  and any nested-type edge pointed at both. A suffix could likewise take a
  name only an edge uses — `class A: A0 {}` plus `extension A {}` drew A
  inheriting from its own extension — since Mermaid and PlantUML give an
  edge's undeclared end a node of its own. Before the first alias is
  issued, the diagram now reserves every id it will use: the names it
  draws, its edges' supertypes, conformances and raw types, and (where
  nested-type edges are drawn) a hidden parent's name. A suffix skips
  those and every alias already issued. Diagrams with no collision keep
  every alias; in one that collides, each skipped suffix moves the aliases
  issued after it up by one more.
- **An SVG class diagram no longer draws two extensions as one box**
  (#55). `LayoutGraphBuilder.uniqueId` checked candidates against a
  name-to-id map that each new id for a name overwrote, so a name's
  fourth declaration got its second one's id again — `Foo`, `Foo_1`,
  `Foo_2`, `Foo_1`. Dagre keys nodes by id, so both `Foo_1` boxes got one
  position and size and were drawn on top of each other, in `.svg` output
  and on Studio's native class canvas. Ids now come from a set of every
  issued id, with each drawn name reserved up front: a name's first
  declaration keeps it, later ones take the next free `_n`, and ids that
  never collided are spelled as before. The same map decided where edges
  end, and also got that wrong: an edge to a supertype landed on the
  supertype's extension (`Sub → Base_1`), a composition edge to a nested
  type on that type's extension, and an edge to an undeclared `Foo_1` on
  Foo's extension node. Edge ends are now resolved once every node
  exists. A supertype or conformance resolves by name to a type, never an
  extension unless the diagram declares no such type; where several types
  share the name, it picks the one in the referring declaration's file,
  then its module, then the first. A nested type hangs off the
  declaration that contains it, or, inside an extension, off the extended
  type as seen from the extension's file — or off that extension itself
  when the diagram draws no such type. An end the diagram does not
  declare drops the edge. A nested type whose parent sorts after it,
  such as one inside an extension of an undeclared type, now gets the
  composition edge it used to be missing.
- **A `--` in a label no longer makes class-diagram or dependency-graph
  SVG malformed** (#56). `SVGRenderer` wrote each node's label, and each
  module cluster's, into an XML comment ahead of its `<g>`. XML forbids
  `--` inside a comment, and no escape makes it legal there, so a source
  folder named `Old--Code` produced `<!-- Old--Code -->` in
  `deps --modules --format svg` output, and `XMLParser` rejected the
  whole document. Class diagrams broke the same way for a raw-identifier
  type such as `` `Old--Code` ``, and in package mode for a SwiftPM target
  of that name, which labels a module cluster. Exported and CLI-opened
  `.svg` files carried the same text. The two comments are gone: they
  repeated the `<text>` element inside the same `<g>`, and no code read
  them. The output is otherwise unchanged. A diagram saved to Studio's
  history before the fix keeps its old text until it is regenerated. New
  tests parse the output as XML as well as checking substrings.
- **A control character in a label no longer makes an SVG diagram
  malformed** (#80). Every SVG renderer — class, dependency, activity,
  sequence and component — sends its text through `xmlEscaped`, which
  escaped only `&`, `<`, `>` and `"`. XML 1.0 forbids every C0 control
  except tab, line feed and carriage return, and also U+FFFE and U+FFFF,
  and it rejects a character reference to one too. So a single such
  character made `XMLParser` reject the whole document. They got in
  through a source folder whose name holds one (APFS accepts
  U+0001–U+001F), in `deps --modules --format svg`, and through Swift
  source that `swiftc` accepts: a form feed inside a statement, or a
  control character in a comment inside an `if` condition or a type
  annotation, which the activity and class labels keep. `xmlEscaped` now
  replaces a C0 control with its Control Pictures glyph (U+0007 becomes
  `␇`), so the label still shows where it was, and U+FFFE and U+FFFF
  with U+FFFD. It also walks Unicode scalars instead of `Character`s.
  The old replacements matched whole characters, so a `<` or `&`
  followed by a combining mark went out unescaped and broke the document
  as well. Text with none of these characters comes out unchanged.
  Activity labels, in every format, now also collapse a form feed,
  vertical tab or CRLF inside a statement into one space, as they already
  did spaces, tabs and line feeds, so a form-feed line no longer leaves a
  `␌` in its label. Exported and CLI-opened `.svg` files were affected. A diagram saved to
  Studio's history before the fix keeps its old text until it is
  regenerated. New tests parse each renderer's output as XML.
- **`--format nomnoml` on `sequence`, `activity`, `state` and `er` opens
  at mermaid.live instead of nomnoml.com** (#85). These four have no
  Nomnoml emitter and fall back to Mermaid text, but their scripts still
  reported `.nomnoml`. `BrowserPresenter` picks its site from that, so
  browser output handed Mermaid source to nomnoml.com, which drew it as
  literal text or failed to parse it. Studio chose the same way: its
  preview fed the text to `nomnoml.js`, and **Export markup…** saved it
  as `.nomnoml`. The fallbacks now report `.mermaid`, as the
  `--format svg` fallback in `state` and `er` already did, so the CLI
  opens mermaid.live and Studio previews and exports the text as
  Mermaid.
- **`--format` help no longer lists only `plantuml` and `mermaid`**
  (#82). The hand-written "Options: plantuml, mermaid" sat beside
  ArgumentParser's own "(values: plantuml, mermaid, nomnoml, svg)",
  which it derives from `DiagramFormat`. Only the generated list is
  left, so the two cannot disagree again.
- **Include and exclude globs match under a directory reached through a
  symlink.** `FileCollector.getFiles(for:in:honoring:)` anchored each
  glob at `directory` as the caller spelled it, but `FileManager`
  reports enumerated files under the directory's resolved path, so a
  walk of `/tmp/x` yields `/private/tmp/x/…`. Under `/tmp`,
  `/var/folders` (`FileManager.temporaryDirectory`) or any symlinked
  parent, an include glob matched nothing and an exclude glob dropped
  nothing. This is why three FileCollector and Glob tests failed for a
  checkout under `/private/tmp`: `Bundle.module` spells its fixture path
  `/tmp/…`. Globs are now anchored at the real path, as `realpath(3)`
  gives it (`resolvingSymlinksInPath()` strips `/private` again, so it
  cannot be used), and each file is tested with its parent resolved the
  same way. That also lets an exclude glob catch an explicit file
  argument typed through a symlink, which the CLI missed even though its
  own working directory is already resolved.
- **A search directory that is itself a symlink is searched.**
  `FileCollector` asked the search path's resource values whether it was
  a directory. Those describe a symlink rather than what it points to, so
  a symlink to a directory came back as if it were a single Swift source
  file, and parsing it found nothing: `swiftumlbridge classdiagram <link>`
  printed an empty `classDiagram`. Every generator collects files this
  way, so each diagram command was affected, as was Studio when given
  such a path. Starting the enumerator at the link would not have helped,
  because it yields nothing there. The directory is now resolved before
  it is walked, and its files come back under its real path, as they
  already did for a directory with a symlinked parent. Globs anchored at
  such a directory resolve it too, which is why they use `realpath(3)`:
  `canonicalPathKey` leaves a final symlink unresolved.
- **An include or exclude entry whose directories run through a symlink,
  or hold `.` or `..`, matches** (#59). The two fixes above resolve the
  search directory, but an absolute or `~` entry never uses it, so
  `classdiagram --exclude '/tmp/proj/Generated/*.swift'` built a regex
  anchored at `/tmp/…` that no enumerated `/private/tmp/…` file could
  match, and a relative entry could still run through a symlink below the
  search directory. Enumeration never reports a `.` or `..` component
  either, so `./Sources/**/*.swift` and `Other/../Sources` matched
  nothing, wherever the directory was. Each entry's directories, up to
  its first glob syntax, now go through `realpath(3)` as the search
  directory does; from there on the entry is still taken as written. An
  entry with no glob syntax had been rescued by a substring match only
  where the symlink just adds a prefix, as `/tmp` → `/private/tmp` does.
  It now names a directory by its real path and a file by its resolved
  parent and its own name. Entries are matched by where the files are,
  so one naming a symlinked directory acts on the directory it leads to,
  and on a case-insensitive volume those leading directories match in
  any case. `matchGlobs` lists a directory that is itself a symlink
  through the link, rather than finding nothing there.
- **Include and exclude globs match under a directory whose name holds
  `[`, `*` or `?`.** A relative entry was read as a glob together with
  the search directory it was appended to, so a project in a folder
  named `Proj [old]` turned `[old]` into a character class that never
  matched the folder: an include glob selected nothing and an exclude
  glob dropped nothing, with no diagnostic. A `*` or `?` in a directory
  name let a glob match sibling directories as well. Splitting each
  entry at its first glob syntax, as the fix above does, split inside
  such a directory. Only the entry is searched for glob syntax now, so
  the search directory is always part of the resolved anchor, and the
  anchor is matched literally; only the rest is read as a glob.
- **A CRLF line break after an `@Relationship` inverse no longer draws
  the relationship twice.** `ERModelExtractor` read the property name in
  `inverse: \Book.author` up to the first `,`, `)`, space, tab or `"\n"`.
  In Swift `"\r\n"` is one `Character`, and it is not equal to `"\n"`, so
  in a CRLF file a line break straight after the key path did not end the
  name, and the inverse came back as `author` plus the line break. The
  explicit `Author.books` then no longer matched the implicit
  `Book.author` it covers, so both were kept and the diagram drew a second
  `Book` → `Author` edge labelled `author`. A lone `\r` line break did the
  same. This reached `swiftumlbridge er` in every format and Studio's ER
  diagram. The name is now the identifier after the dot — letters,
  digits, `_` and the backticks of an escaped name — so any line break,
  whitespace or comment ends it.
- **A module whose name starts with a combining mark keeps it in its
  cluster id.** `DagreLayoutEngine` names each module's cluster
  `cluster:<module>` and, reading the layout back, dropped the prefix's
  eight `Character`s, though the script had matched it by UTF-16 unit. A
  name that starts with a grapheme extender — a combining mark, VS16, a
  ZWJ or a skin-tone modifier — joins the `:` into one `Character`, so
  its first scalar went with the prefix: `\u{301}Core` came back as
  `Core`, `🏻Tools` as `Tools`. The label was still right, but the SVG
  renderer and Studio's native canvas color a module box from its id,
  so the box took another name's hue. Such a name reaches the layout as
  a SwiftPM target in package mode. The prefix is now dropped by scalar.
- **`camelCaseToKebapCase` searches the whole string.** It gave
  `NSRegularExpression` a range as long as the string's `Character`
  count, where an `NSRange` counts UTF-16 units, so a camel-case
  boundary in the last units went unsplit whenever the string held an
  emoji or other wide character: `"😀😀aB"` came out `"😀😀ab"`. Theme
  names are ASCII, so no theme's `rawValue` changed; the range now
  spans the string's UTF-16 length.

### Changed — Bridge

- **`classdiagram` no longer diagrams the whole current directory when its
  file selection comes out empty.** The command collected and filtered
  its files, then passed the paths to `ClassDiagramGenerator.generate(for:)`,
  which collected them again — and `FileCollector` reads an empty path
  list as "the current directory". So a `files.include` that matched
  nothing, a `files.exclude` or `--exclude` that matched everything, or a
  path holding no Swift files produced a diagram of every Swift file under
  the working directory, with exit status 0: the files the selection had
  just ruled out. It now fails with `No Swift files were found in the
  given paths, or the files.include / files.exclude (--exclude) filters
  left none.` and a non-zero exit, as `er` and `component` already do
  when they find nothing. `deps`, `sequence`, `activity` and `state` still
  exit 0 on an empty directory. Only `classdiagram` applies file
  filters; the other subcommands, Studio and the framework API are
  unchanged.
- **Every `--exclude` and `files.exclude` entry applies, not only the
  last.** `FileCollector.getFiles(for:in:honoring:)` replaced its set of
  excluded files with each exclude glob in turn, so only the last entry
  excluded anything. The documented
  `classdiagram Sources/ --exclude Sources/Generated/ --exclude Sources/Mocks/`
  dropped `Mocks` and kept `Generated`, and a `.swiftumlbridge.yml` with
  several `files.exclude` patterns honoured only the last one. Include
  globs had a related fault: a file matching two of them came back twice,
  as did a file with include globs and two exclude entries, and include
  results followed the order of the globs rather than the order the
  files were found. Files are now filtered in one pass: dropped if any
  exclude glob matches, kept if any include glob does, each at most once
  and in the order found.
- **A plain `files.include` or `files.exclude` entry stops at a path
  component** (#111). It matched every path that merely began with the
  same text: `--exclude Sources/App` also dropped `Sources/AppKit/…` and
  `Sources/AppDelegate.swift`, and `--exclude Generated` dropped
  `GeneratedExtra/`. `Glob.matches` tested `path.contains`, a substring
  match left from before entries and enumerated files were spelled
  alike; it now takes the named path and what lies inside it.
- **Library callers: a few public declarations change.** Conformers of
  `ClassDiagramGenerating` must add `analyzeTypes(for:sdkPath:) -> [TypeInfo]`,
  and conformers of `DependencyGraphGenerating` must add
  `extractEdges(for:mode:with:) -> [DependencyEdge]`; neither has a default.
  Code that only uses the provided generators is unaffected.
  `PersistenceSchemaExtractor.extract(from:)` gained a defaulted `file:`, so a
  reference to it needs a closure, and `ComponentExtractor.extract`'s
  `analyzer` takes `any ClassDiagramGenerating`, so `analyzer: .init()` must
  be written `analyzer: ClassDiagramGenerator()`. Values change too:
  `TypeInfo.inheritedTypeNames` holds `Sendable` for `@unchecked Sendable` and
  no longer holds `~Copyable`, `TypeInfo.name` is `Foo` for `extension
  Foo<Int>`, and `script.format` is `.mermaid` when a `.nomnoml` request falls
  back to Mermaid. The package has no manifest at the repository root, so it
  can only be used by path, and none of this reaches a version requirement.
- **`classdiagram --sdk` now does the work it promises** (#147). It added no
  types from 0.3.0 to 1.1.0, so it now takes longer: on Studio's own sources,
  about 0.15 s became about 6 s. A file that imports a module SourceKit cannot
  find can put `error: no such module` on stderr, with exit 0, which a build
  step that treats `error:` as failure will trip on.
- **Existing excludes can hide more.** A prefix glob such as `Diagram*`
  reaches nested types, `Name` hides `extension Notification.Name`, `Foo` also
  hides `extension Foo<Int>`, a supertype exclude also matches an edge written
  through a typealias, and an `elements.exclude` pattern that matches a module
  or target name hides it from `deps --modules`. Patterns written for spellings
  that are no longer names, such as `Foo<Int>`, `@unchecked*` and `~*`, match
  nothing; use the plain type name.
- **swift-syntax 602.x is required** (`a53bedd`). The pin moved from
  `from: "600.0.0"`, which allowed only 600.x, to `from: "602.0.0"`, which
  allows only 602.x. A package that also needs 602 now resolves, and one
  that needs 600, 601, 603 or 604 does not.
  602 checks each `[` for InlineArray sugar, which made a chain of
  nested `[` slow until #148.

- **A config file that cannot be used is reported** (#138). One value
  the tool cannot read, such as `format: Mermaid`, `lineStyle: Dashed`
  or a `style` without `lineColor`, dropped the whole file without a
  word: the reason went to the macOS unified log only, and the run
  exited 0. Every subcommand that reads a config (`classdiagram`,
  `deps`, `sequence`, `activity`, `state`, `er`) now says why, naming
  the key:
  - A file named with `--config` must load. When it is missing or
    cannot be used, the run stops with exit code 1 and
    `Error: --config <path>: <reason>`, for example
    `invalid value at relationships.inheritance.style.lineColor:
    '#FF0000' is not a colour name this tool knows`. It used to fall
    back to the current directory's `.swiftumlbridge.yml`, and then to
    the defaults; it no longer does. **A CI job that passes a broken or
    missing `--config` file now fails.**
  - A `.swiftumlbridge.yml` found in the current directory that cannot
    be used is ignored, with `warning: ignoring .swiftumlbridge.yml:
    <reason>` on stderr, and the run goes on with the defaults. A
    script that sends stderr into the diagram file (`2>&1`) gets that
    line in it.
  - A file with no settings in it, empty or only comments, is all
    defaults. So `--config /dev/null` runs without any config file, as
    the troubleshooting guide says; it used to read the current
    directory's file.
  - An unknown key is still ignored without a message.
  - Library callers get the same reasons from the new
    `ConfigurationProvider.loadConfiguration(at:)`, which throws a
    `ConfigurationLoadError`. `getConfiguration(for:)` still never
    throws and falls back as before, except that it now takes an empty
    file as all defaults.
- **`classdiagram --verbose` prints the log on stderr** (#138). The
  flag was documented as verbose logging to stderr, but nothing read
  it. It now prints each message as `<level>: <message>`, starting with
  which config file the run reads.

- **`classdiagram`'s extension flags override the config file** (#156).
  `--show-extensions`, `--merge-extensions` and `--hide-extensions`
  applied only when `.swiftumlbridge.yml` left `elements.showExtensions`
  out, so with the tutorial's `showExtensions: merged` they did nothing,
  with no message, though the reference and user guide said they
  override the file. They now do, as `--format` overrides `format`, and
  the last of several wins, as the reference said; two of them used to
  exit 64. With no flag the config file still decides, and without the
  key extensions are drawn as their own boxes, as before.
- **Component diagrams requested in Nomnoml fall back to Mermaid, like
  sequence, activity, state and ER.** Nomnoml has no component dialect,
  and `ComponentScript` was the one emitter that sent that case to
  PlantUML instead. In Studio, a component diagram previewed in Nomnoml
  mode was therefore uploaded to planttext.com — with no consent prompt,
  since Studio asked only when PlantUML itself was picked — while the
  consent text promised that Mermaid and Nomnoml render locally.
  `.nomnoml` now produces the same `flowchart TD` text as `.mermaid` and
  reports `.mermaid`, so Studio previews it with the bundled Mermaid
  renderer and exports it as `.mmd`; no Nomnoml-mode diagram reaches
  planttext.com any more. On the CLI, `component --format nomnoml` now
  prints Mermaid rather than PlantUML, and `--output browser` opens it at
  mermaid.live instead of planttext.com. The format switch names
  `.plantuml` explicitly instead of using `default:`, so a future
  `DiagramFormat` case is a compile error there rather than a silent
  PlantUML fallback.

### Fixed — Studio

- **A folder whose path needs URL encoding opens.** A folder or file
  picked in the open panel, or restored from a saved diagram's bookmark,
  was passed on with its URL's percent-encoded path, so `My Project` was
  looked for as `My%20Project`, which does not exist: the sidebar stayed
  empty and the diagram came out with no types or calls, and no error.
  This hit any path with a space, a non-ASCII letter, `#` or `%`. A saved
  diagram with no usable bookmark still holds the encoded path, so pick
  its folder again.

- **A PlantUML diagram reopened from history renders.** A restored
  history item is a `SimpleDiagramScript`, which still overrode
  `encodeText()` with a placeholder from before the Bridge's encoding was
  public: it percent-encoded the raw text into the planttext.com URL.
  planttext.com could not decode that and drew its "Welcome to PlantUML!"
  placeholder instead of the diagram. The override is gone, so a restored
  item encodes exactly like the script it was saved from (#57).
- **A diagram reopened from history renders in the language its text is
  written in.** History saved only the Format picker's value and rebuilt
  the script with it, but several diagrams fall back to another language:
  state and ER in SVG emit Mermaid, and sequence, activity, state, ER and
  component in Nomnoml emit Mermaid. Reopened,
  such a diagram came back labelled with the picker's format, so the
  preview handed Mermaid to nomnoml.js or wrapped it as raw SVG, and
  Export saved its source with the wrong extension. `DiagramEntity` now
  also stores the script's own format, and reopening restores the picker
  to what the user chose and the script to the format of its text.
  Entries saved before the fix carry no script format and reopen as
  before; regenerating one and saving it again records it.
- **The Nomnoml preview shows non-ASCII names as written.**
  `NomnomlHTMLBuilder` base64-encoded the diagram's UTF-8 bytes and the
  page decoded them with `atob`, which returns one Latin-1 character per
  byte and leaves the UTF-8 undecoded. Every accented letter, CJK name or
  emoji reached nomnoml.js as mojibake: `struct Café { var naïve: Int }`
  drew as `CafÃ©` and `naÃ¯ve`. The page now carries the source as a
  JavaScript string literal, which needs no decoding. It is JSON-encoded
  with `<`, U+2028 and U+2029 escaped, so `</script>` in a diagram cannot
  end the script element. The tests now run the page's own script in
  JavaScriptCore and check what reaches `nomnoml.draw`; the old test
  decoded the base64 in Swift as UTF-8, which the page never did. The
  Mermaid preview was not affected.
- **A PlantUML preview asks before anything reaches planttext.com — on
  every route, in both builds.** M14 asked for consent when the Format
  picker changed to PlantUML, but the preview loaded planttext.com for
  any PlantUML script without checking it, so a script that became
  current another way was uploaded unasked: the direct build's default
  format (Explorer, the default mode, has no picker at all); a reopened
  PlantUML history item, behind the alert, where Cancel could not take
  it back; any regeneration while the alert was open — a restore's path
  or mode change, Open, or a debounced generate already in flight; and
  the component diagram's Nomnoml fallback. Even an empty ER or state
  result contacted planttext.com with Mermaid selected, because the
  Bridge's "nothing found" scripts are typed PlantUML. `PlantTextPreview`
  is now the only code that builds a planttext.com URL, and only with
  consent; until then the preview shows a card that says what would be
  sent, with **Preview with planttext.com** and **Use Mermaid Instead**.
  The modal alert is gone and changing format just regenerates, since
  making PlantUML text is local; the Markup tab and Export work without
  consent. A decline is remembered, so a direct build starts in Mermaid
  next launch instead of asking again. Direct-build users who never
  chose PlantUML in the Format picker never consented — the default
  never raised the old alert — so they now meet the card on their first
  PlantUML preview, until they answer it. In the App Store build, a
  history entry with no readable format no longer switches the picker
  to PlantUML; the picker falls back to the build's default format.

### Documentation

- **The reference states the `elements` defaults the code has** (#156).
  `showMemberAccessLevelAttribute` is on by default, so every member is
  marked `+`, `~` or `-` in all four formats; `false` removes them.
  `mergedExtensionMemberIndicator` defaults to `<&bolt>`, appended after
  a space in PlantUML only; `""` removes it and `null` keeps it. The
  configuration table's `elements` default leaves `fileprivate` out, and
  the README's example used an `accessLevel` key that does not exist:
  it now sets `havingAccessLevel`.
- **The user docs say what `--format svg` and `--format nomnoml` do on
  the CLI** (#82). The reference, user guide and README said the CLI
  emits text only for `plantuml` and `mermaid` and never writes SVG to
  stdout. In fact every subcommand's `--format` accepts all four values.
  `svg` prints a standalone `<svg>` document for `classdiagram`,
  `sequence`, `activity`, `deps` and `component`, and browser output
  writes it to a temporary `diagram.svg` and opens it. `state` and `er`
  print Mermaid instead. Only `classdiagram` and `deps` emit real Nomnoml.
  The reference's new **Formats by Subcommand** table lists every
  combination and where browser output sends it, and the README's
  diagram-types table now credits dependency graphs with Nomnoml output.
- **The migration guide maps SwiftPlantUML's real flags** (#163). It
  mapped `--extensions show|hide|asObjcLikeCategories` to an
  `--extension-visualization` flag, and neither ever existed: both tools
  have `--show-extensions`, `--merge-extensions` and `--hide-extensions`,
  with the same meanings, though a flag now overrides the config file's
  `elements.showExtensions` where SwiftPlantUML let the file win. The
  guide also gave SwiftPlantUML a `--format` it never had, called
  `browserImageOnly` new and `--verbose` ours alone though SwiftPlantUML
  had both, listed only two formats, and left out `--exclude`. Its YAML
  example no longer has a `relationships:` block: setting only the
  inheritance label there removed the `conforms to` label from every
  conformance.
- **The user guide says which subcommands read the config file**
  (#163). It said the `format` key applies to `classdiagram`, `sequence`
  and `deps`. Every subcommand except `component` reads it, as the
  reference says; `activity`, `state` and `er` were left out.

---

## [1.1.0] — 2026-08-16

The first release since v1.0.0 (2026-05-11), covering three months of work
that had accumulated unreleased.

Two themes dominate. **M14** makes Studio distributable through the App
Store: a sandboxed `AppStoreRelease` configuration, security-scoped
bookmarks so saved diagrams survive a relaunch, and a consent gate on the
one feature that sends anything off-device. **M12** finishes multi-module
SPM support, so `--package` now works across `classdiagram`, `deps` and
`component`, and Studio draws module grouping boxes to match.

Alongside those: the CLI gained its first test target, Explorer mode
reached all seven diagram types, two hangs in `component --package` were
fixed, and the framework is now free of `nonisolated(unsafe)`.

### Added — Bridge

- **`SwiftUMLBridgeCLITests` — a test target for the `swiftumlbridge`
  executable.** The CLI previously had no tests and no target, so it sat
  outside every coverage measurement: the Bridge's reported 94.8% was the
  framework alone, and counting the executable the package was nearer 88%.
  The CLI is what the Homebrew formula builds and what users actually run,
  and its argument surface — flag precedence, `--entry` validation, output
  routing — was entirely unverified. Now covered in two layers: parse-only
  tests over the argument surface (including that a three-part
  `MyModule.Loader.load` and a dangling-dot `.load` are both *refused*
  rather than guessed at), then end-to-end `run()` calls per subcommand
  over the fixtures, taking the CLI target from 23.8% to 86.1%. Every case
  passes `--output consoleOnly`, since the default presenter opens a
  browser window. A `LinkageSmokeTests` fails first and unambiguously if
  testing an `@main` executable target from SwiftPM ever regresses into a
  link error.

- **M15: DocC documentation catalog for `SwiftUMLBridgeFramework`.** A
  `SwiftUMLBridgeFramework.docc` catalog gives the framework a curated
  landing page (Overview plus topic groups for the seven generators,
  configuration, emitted scripts, per-diagram model layers, layout, and
  rendering) and a `Generating Diagrams` getting-started article. Hosted
  by Swift Package Index via the existing `.spi.yml`
  `documentation_targets`. Also fills in doc comments on previously
  thin public model types (`Configuration`, `ElementOptions`,
  `RelationshipOptions`, `Stereotype` / `Spot`, `SequenceLayout` and its
  participant / message structs).

- **M12 follow-up: `deps --package <Package.swift>`.** Module-aware
  dependency graphs for SPM packages. In `--modules` mode each edge
  comes from a target's `target_dependencies` (authoritative — no
  source-level import parse, system frameworks excluded), and each
  internal node is stereotyped with its target kind:
  `component "Networking" as Networking <<library>>`. In `--types` mode
  each inheritance / conformance edge is tagged with the owning SPM
  target, rendered as `class "Foo" as Foo <<Module>>` (parallels the
  M12 `classdiagram --package` stereotype). Test targets are excluded.

### Added — Studio

- **M14: App Store distribution build (`AppStoreRelease` + App Sandbox).**
  A third build configuration alongside Debug/Release, defining an
  `APP_STORE_BUILD` compilation condition, so the sandboxed App Store
  build and the unsandboxed direct-distribution build ship from one
  codebase. Under the flag:
  - Every subprocess / `dlopen` path is gated off. A new
    `BridgeConfiguration.skipSourceKitTypenameSupplement` (a *runtime*
    toggle, since the SwiftPM package can't see the host project's
    compilation conditions) short-circuits `buildTypenameMap`, avoiding
    a `dlopen` of `sourcekitdInProc` from the system toolchain —
    SwiftSyntax-only parsing still produces every diagram, only
    inferred-type resolution is lost. `Open Package…` and
    `loadPackage` are likewise disabled rather than shelling out to
    `swift package describe`.
  - Entitlements: `app-sandbox`, `files.user-selected.read-write`
    (NSSavePanel exports write via `data.write(to:)`, which the
    read-only grant would silently fail), and `network.client` for the
    PlantUML WebView fallback. Mermaid/Nomnoml ship their JS bundled and
    need no network.
  - **Security-scoped bookmarks** on `DiagramEntity` and
    `ProjectSnapshot` (additive — SwiftData lightweight migration, no
    schema bump). Raw path strings carry no read access under sandbox,
    so restoring a saved diagram in a later launch previously left the
    view model with unreadable paths and silently produced empty
    diagrams. New `SecurityScopedURL` helpers make, resolve, and
    regenerate-when-stale the bookmarks; unresolvable entries are
    dropped under sandbox with a user-visible notice instead of falling
    back to an unreadable path.
- **Studio surfaces `errorMessage` / `packageLoadError` / `restoreNotice`
  as alerts.** All three view-model fields were set but never displayed,
  so a failed generation, an unopenable Swift Package, and a sandbox
  restore that dropped files each produced no feedback at all.
  `restoreNotice` is a dedicated field rather than a reuse of
  `errorMessage`, because `onChange(of: selectedPaths)` fires a
  `generate()` after restore and `generate()` clears `errorMessage` at
  the start of every run — the warning was being wiped before it could
  display.
- **Explorer mode suggests all seven diagram types.** Explorer navigation
  is entirely suggestion-driven (the mode picker is hidden by design), so
  a diagram type with no card is unreachable there. `SuggestionEngine`
  covered only class, sequence, deps, and state machines, leaving ER,
  Component, and Activity invisible to the mode most users start in. ER
  is gated on the project importing SwiftData / Core Data / GRDB /
  SQLite, detected from the already-computed `moduleImports` rather than
  by running the ER extractor. Component is gated on `moduleBreakdown`
  holding two or more targets — exactly the condition under which the
  diagram is more than a single box. Activity offers one card for the top
  entry point rather than matching sequence's `prefix(3)`, which would
  put six cards on the same handful of methods and crowd out the rest of
  the grid; its copy is deliberately distinct from sequence's ("Step
  through Foo.bar" / the branches and loops inside a method, versus
  "Trace Foo.bar" / which types it calls), pinned by test so the two
  don't drift into reading as duplicates.
- **M12 follow-up: Dependency graph picks up SPM module info when a
  package is loaded.** `DiagramViewModel.generateDependencyGraph()` now
  routes through `DependencyGraphGenerator.generateScript(forPackage:…)`
  whenever `Open Package…` has set `packageDescription` /
  `packageRoot`, mirroring the existing class-diagram branch. The
  result is the same `<<library>>` / `<<Module>>` stereotypes the CLI
  emits, surfaced in Studio's three-pane workspace and Insights without
  any UI changes. Path-based generation remains the fallback when no
  package is loaded.
- **M11 follow-up: Per-module dashboard.** When an SPM package is
  loaded, the Explorer-mode dashboard surfaces a new **Modules**
  section above Insights. One card per non-test SPM target shows the
  module's name (with the same deterministic swatch color the native
  canvas already uses for the per-node stripe), its target kind chip
  (`library` / `executable`), and three counts: source files, types,
  and outgoing `target_dependencies`. Driven by a new
  `ProjectAnalyzer.analyze(package:packageRoot:)` overload that emits a
  `ModuleSummary` per target.
- **M12 follow-up: Module-grouped class-diagram layout.** When an SPM
  package is loaded, the native class-diagram canvas now draws each
  module as a tinted, dashed grouping box behind the types it owns,
  labelled with the module name in its deterministic per-module color.
  Layout is driven by `DagreLayoutEngine` running in compound-graph
  mode — one parent node per module — so the engine itself clusters the
  types and reports a bounding box per module (new `LayoutCluster` on
  `LayoutGraph`). The per-node bottom stripe is now a fallback, drawn
  only when no cluster boxes are present. Closes the last deferred
  M11/M12 Studio bullet.

### Changed — Bridge

- **`DependencyGraphGenerating` protocol gains a `forPackage` entry**
  with a default implementation that falls back to the path-based
  `generateScript(for:mode:with:)` over `sourceFileToModuleMap`. Mirrors
  the existing `ClassDiagramGenerating` shape so Studio's mock-injected
  generators degrade gracefully.
- **M12 follow-up: Mermaid and Nomnoml emit the SPM module stereotype.**
  `classdiagram --package` previously rendered the owning target name
  only in PlantUML output (`<<class>> <<Networking>>`); Mermaid and
  Nomnoml silently dropped the field. Both emitters now append the
  module as an additional `<<Module>>` annotation on each class node,
  matching PlantUML. The same parity applies to `deps --package`:
  Mermaid flowchart node labels gain a `<br/>«stereotype»` line
  (`App["App<br/>«executable»"]`) and Nomnoml inlines the stereotype
  into edge endpoints (`[App «executable»] --> [Core «library»]`).
  Closes the "Mermaid/Nomnoml emitter changes" deferred bullet across
  both `classdiagram` and `deps`.
- **M12 follow-up: `DagreLayoutEngine` gains compound-graph layout.**
  When a `LayoutGraph`'s nodes carry `module` values, the engine builds
  the dagre graph in compound mode — one parent node per module, every
  type re-parented beneath it — so dagre clusters the types and reports
  a bounding box per module. Results are parsed into a new
  `LayoutCluster` array on `LayoutGraph`; `SVGRenderer` draws each as a
  tinted, dashed labelled box behind the nodes. Graphs without module
  info are unaffected (plain non-compound layout, empty `clusters`).
- **Internal: duplication cleanup across the package (no behavior
  change; all 870 package tests still pass).** Consolidated repeated
  logic surfaced by `pmd cpd` — the package dropped from 30 copy-paste
  blocks to 4 (the remainder deliberate: base64 bit-twiddling,
  structurally-distinct loop skeletons):
  - XML and nomnoml escaping unified into `String.xmlEscaped` /
    `.nomnomlEscaped`, replacing copies in `SVGRenderer`,
    `SequenceSVGRenderer`, `ActivitySVGRenderer`,
    `ComponentSVGRenderer`, `SyntaxStructure+Nomnoml`, and `DepsScript`.
  - The CLI subcommands share a `CommonDiagramOptions` `@OptionGroup`
    (the `--format` / `--output` / `--config` triplet plus config
    resolution) and an `Optional<ClassDiagramOutput>.present(_:)`
    presenter selector, replacing the per-command `switch output` blocks.
    Entry-point parsing moves to `String.parsedEntryPoint()`.
  - New `TypeStackVisitor` base class hosts the
    class/struct/enum/actor/protocol/extension push-pop walk shared by
    `CallGraphExtractor` and `StateMachineExtractor`;
    `SyntaxStructureBuilder` collapses its five generic-bearing
    type-declaration visitors into one `handleTypeDeclaration` helper.
  - The three class-diagram emitters share `renderDiagramText` (the
    skip / generics / linking flow) and `renderableMember` (the member
    filter) via a new `SyntaxStructure+EmitterShared`.
  - Smaller shared helpers: `String.globPatternToRegex()`,
    `SyntaxStructure.isExcluded(byPatterns:)`,
    `CallGraphExtractor.entryPoints(for:)`, plus within-file dedup in
    `StateScript`, `SequenceScript`, `ActivityGraphBuilder+ControlFlow`
    (`wireBranch`), and `DependencyGraphGenerator` (`typeEdgeBasis`).

### Changed — Studio

- **M14: PlantUML rendering now requires one-time consent, and is no
  longer the sandbox default.** PlantUML previews render via
  `planttext.com` — a third-party HTTPS upload of the user's diagram
  source — which was previously undisclosed: the picker listed "PlantUML"
  alongside the local formats and the first preview silently pushed
  source off-device. Three changes: the App Store build defaults to
  Mermaid so a new user makes no network request without opting in
  (direct builds keep PlantUML as the default for backward
  compatibility); the first selection of `.plantuml` raises a consent
  alert disclosing the upload, with Continue persisting the grant and
  Cancel reverting the format; and the picker now reads
  "PlantUML (planttext.com)" so the network use is visible at the point
  of choice. Required for App Store Review privacy disclosure — the
  nutrition label and privacy policy remain outstanding.
- **M14: Mermaid / Nomnoml HTML builders no longer carry a CDN
  fallback.** `mermaid.min.js`, `graphre.js`, and `nomnoml.js` are always
  bundled into the `.app`, so the `cdn.jsdelivr.net` fallback never fired
  in production — but its presence meant a grep over the binary still
  showed third-party HTTPS references, and the "Mermaid and Nomnoml
  render locally" privacy claim had a silent escape hatch. Each fallback
  is replaced with an inline HTML comment marker, visible in DevTools if
  a build is ever misconfigured but incapable of producing a request.
  Tests now assert the invariant directly: no `https://` reference may
  appear in the emitted HTML regardless of bundle state.
- **Internal: native-canvas and view duplication cleanup (no behavior
  change; Studio's 439 unit and 20 UI tests still pass).** Reduced the
  app from 19 copy-paste blocks to 3 (the remainder the class/sequence
  interactive scaffold, whose modifier order matters for hit-testing):
  - The four native `Canvas` renderers share `canvasPanZoom` and
    `diagramCanvasChrome` view modifiers; the two non-interactive ones
    (activity, component) share a full `DiagramCanvasContainer` body.
    Arrowhead and center→bounds math move to
    `DiagramDrawing.fillArrowhead` and a `CenterPositioned.boundingRect`,
    and the title to `DiagramDrawing.drawTitle`.
  - UI components extracted: `EntryPointPicker` (activity / sequence
    control bars), `AppModePicker` + `PathSummaryLabel` (developer and
    Explorer toolbars), `HistoryListContent` (history list shared by
    `HistorySidebar` and the Explorer sidebar), and `SuggestionHandler`
    + a `.paywallSheet` modifier for the pro-gated suggestion dispatch
    shared by `ExplorerDetailView`, `ExplorerSidebar`, and
    `DiagramDetailView`. Accessibility identifiers are preserved, so the
    UI-test selectors are unchanged.
  - `DiagramViewModel` gains a `resolveEntryPoint()` helper shared by the
    activity and sequence generators.

### Documentation

- **M14 behavior is documented for users.** The sandboxed App Store build's
  differences had shipped with no user-facing documentation at all. The
  Studio User Guide gains an **App Store and Direct Download Builds**
  comparison (default format, `Open Package…` availability, the
  package-dependent features that fall away with it, and the loss of type
  *inference* — not of any diagram type — when SourceKit can't be loaded),
  and Troubleshooting gains matching entries for each symptom.
- **The planttext.com upload is disclosed in prose, not just in the
  consent alert.** A new section states plainly that previewing PlantUML
  sends generated markup — type names, member signatures, relationships,
  but not function bodies or literals — to a third party, that the other
  three formats render locally with no network access of any kind, and
  that the Markup tab is the escape hatch for confidential source.
  Written for the App Store privacy nutrition label, which remains
  outstanding.
- **M11: Xcode Cloud and Fastlane integration guides.** Neither has a
  plugin or marketplace equivalent, so both invoke the CLI directly —
  Xcode Cloud through a `ci_scripts/ci_post_clone.sh` custom build script,
  Fastlane through `sh` in a lane (with a `git diff --exit-code` drift
  check). Both call out `--output consoleOnly` as mandatory on headless
  machines, since the default presenter opens a browser. Closes the last
  open M11 item.
- **Corrected stale statements.** Troubleshooting claimed Mermaid loads
  `mermaid.js` from a CDN and that blocked network access yields a blank
  preview — the CDN fallback was removed and the JS is bundled, so the
  opposite is now true. The Studio guide's Xcode floor was 16.0; the
  embedded package's `swift-tools-version: 6.2` makes it 26.0. Four
  hardcoded `1.0.0` version strings across the user docs are now marked
  as examples so they don't go stale at the next release.

### Changed — Concurrency

- **Every `nonisolated(unsafe)` is gone.** Two sites, both replaced with a
  `Mutex` from `Synchronization` (available at the package's macOS 15
  floor):
  - `BridgeConfiguration.skipSourceKitTypenameSupplement` was one write
    at host start-up racing an unknown number of concurrent reads from
    whichever task was parsing. It held only by the convention that the
    write lands first, which nothing enforced. Setting it is now
    memory-safe at any point, though it remains a start-up decision by
    intent — flipping it mid-generation leaves some files parsed with the
    typename supplement and some without.
  - `SubscriptionManager.transactionListener` needed the opt-out because
    its two accesses straddle the type's isolation: `init` writes on the
    main actor, `nonisolated deinit` reads to cancel. Keeping the deinit
    nonisolated preserves immediate deallocation instead of hopping to
    the actor, so the property carries its own synchronisation.

- **`@unchecked Sendable` audited: 8 of 14 removed.** Six generators
  (Activity, Component, DependencyGraph, ER, Sequence, StateMachine) have
  no stored properties, so the attribute suppressed a check with nothing
  to check; they now declare plain `Sendable`. `ClassDiagramGenerator`
  joined them once `FileCollector`, also stateless, declared the
  conformance it always satisfied. The six that remain are load-bearing
  and now carry the reason in a comment: `DiagramScript` holds a mutable
  `DiagramContext` class, `SyntaxStructure` already documented itself,
  and four test spies never cross an isolation boundary.

### Fixed — Bridge

- **A data race in `SPMPackageReader.describe(at:)`'s timeout flag.** The
  private `UncheckedBox` it used documented a `DispatchGroup` as ordering
  its accesses. That holds for the stderr drain and not for `timedOut`:
  the watchdog is an `asyncAfter` work item outside the group, firing at
  an arbitrary moment, and `watchdog.cancel()` in the `defer` runs after
  the read and cannot stop a block already executing. Both call sites are
  now a `Mutex` and the box is gone.

- **`component --package` no longer hangs on SwiftPM's build lock.**
  SwiftPM locks its scratch directory for the length of a command, and
  `SPMPackageReader.describe(at:)` ran `swift package describe` against
  the package's own `.build`. Describing a package that another SwiftPM
  process was already using — most obviously the one you are building or
  testing from — blocked on that lock forever, with no output and no
  error. The command now runs with `--scratch-path` pointing at a private
  temporary directory, so there is no shared lock to queue behind;
  dependency resolution still reads the shared package cache, so this
  costs no re-cloning (0.32s either way). Chosen over detecting the
  condition, since a pre-flight lock check would race and sniffing
  SwiftPM's "waiting for lock" message would break on any rewording. A
  300s watchdog now also kills the subprocess and throws
  `ReadError.timedOut`, bounding the deadlocks not yet found — set far
  above any honest run, because a first-time resolve over a slow network
  is legitimately slow.
- **`SPMPackageReader.describe(at:)` no longer deadlocks on large
  `swift package describe` output.** It called `waitUntilExit()` before
  draining the child's pipes. Once output outgrows the pipe buffer
  (~64KB on Darwin) the child blocks writing into a full pipe nobody is
  reading while the parent blocks waiting for a child that cannot
  proceed — the CLI hangs with no output and no error. SwiftUMLBridge's
  own describe output is 11.9KB so it never tripped, but a package with a
  few thousand sources does. Both pipes are now drained *concurrently*
  before the wait: sequential draining would fix only the first stream,
  since filling either pipe stalls the child. Regression test generates a
  2,000-source package (~120KB of output) — it hung for over ten minutes
  before the fix and returns in about a second after it.

### Fixed — Studio (test infrastructure)

- **ViewInspector quarantine lifted.** Six tests were disabled because
  ViewInspector 0.10.3 could not read accessibility modifiers on
  macOS 27 — the OS replaced `AccessibilityProperties`' named members
  with a generic storage array. The same upstream PR
  (nalexn/ViewInspector#421, merged 2026-08-09) also fixes a more
  dangerous break: `GeometryProxy` has no public initializer, so
  ViewInspector fabricated one by `unsafeBitCast`-ing a fixed-size zeroed
  struct handling only 48 and 52 bytes; macOS 27 reports 76, and the
  unguarded fallback *trapped* rather than failed, killing the test
  process and reporting unrelated suites as failed.
  `NativeSequenceDiagramView`, `DiagramCanvasContainer`, and
  `NativeDiagramView` all render a `GeometryReader`, so any traversal was
  one scheduling change from crashlooping the target. Pinned to the exact
  upstream revision rather than the branch, since there is still no
  `0.10.4` tag — swap for a version requirement once it lands. The old
  compatibility test asserting `MemoryLayout<GeometryProxy>.size` was 48
  or 52 is replaced by two behavioural preflights, the size-agnostic fix
  having made the assertion both obsolete and wrong.

---

## [1.0.0] — 2026-05-11

First v1 cut. Component diagrams gain full Studio parity with the
other diagram types — including a native SwiftUI canvas, an SVG
format option, and PDF/PNG/SVG export — and CI is finally fully
green across both jobs.

### Added — Component Diagram in Studio

- **`DiagramMode.componentDiagram`** — Studio now surfaces the
  previously CLI-only Component diagram type. New row under the
  "Structural" section of the workspace sidebar (`shippingbox` icon),
  paywall-gated as `ProFeature.componentDiagrams`, with a
  guide-the-user-to-`Open Package…` empty state when no SPM
  package is loaded (Component diagrams are inherently
  package-scoped).
- **`ComponentDiagramGenerating` protocol** — Bridge gains the
  abstraction the other generators already had, so Studio can
  mock-inject `ComponentDiagramGenerator` for tests the same way
  it does class / sequence / deps / state / activity / ER.
- **`ComponentLayout` + `PositionedComponent`** — new public IR for
  laid-out component diagrams, mirroring `ActivityLayout` and
  `SequenceLayout`. Drives the native canvas in Studio.
- **`ComponentSVGRenderer`** — topological-level layout (consumer
  components at the top, depended-on leaves at the bottom; cycle-safe
  via a visiting-set guard) plus a standalone SVG document used as
  the WebView fallback when the user picks `.svg`.
- **`ComponentScript.componentLayout`** — populated when the script
  is rendered in `.svg` format; nil for PlantUML / Mermaid.
- **`DiagramOutputting.componentLayout`** — new optional protocol
  requirement with a `nil` default so existing conformers are
  unaffected.
- **`NativeComponentDiagramView`** — SwiftUI `Canvas` renderer with
  «component» header band, interface list, dotted dependency
  arrows, pan / zoom / ⌘+scroll-wheel zoom, and PDF / PNG / SVG
  export through the existing `DiagramExportMenu` plumbing.
- **Native canvas branches** in `DiagramPreviewView` and
  `DiagramExportMenu` for `componentLayout`. Viewport controls and
  the Export menu now light up in Component mode when `.svg` is
  picked.

### Added — Tests

- **11 new ComponentSVGRenderer tests** covering layout (single /
  multi component, dependency ordering, cycle safety, label-based
  sizing, input-order preservation), SVG output shape, and
  script-level format dispatch including Nomnoml → PlantUML fallback.
- **`MockComponentGenerator`** + dispatch / format-propagation
  coverage in `DiagramViewModelMockTests`.

### Changed — Test Stability

- **Mock generation tests** in `DiagramViewModelMockTests` /
  `DiagramViewModelMockStateTests` and the integration tests in
  `ViewModelFeatureTests` switched from a fixed
  `Task.sleep(for: .milliseconds(500))` (and a 10s wall-clock
  polling helper) to `await viewModel.currentTask?.value`. The
  former raced under CI load on macos-26; the deterministic task
  wait removes the flake without inflating local test wall-time.
- **DashboardUITests** — toolbar Save / Open buttons now carry
  `toolbarSaveButton` / `toolbarOpenButton` /
  `toolbarOpenPackageButton` accessibility identifiers, queried
  with `.firstMatch` to disambiguate the duplicate element the
  macOS 26 accessibility tree exposes on toolbar wrappers.

### Fixed — CI

- **Studio job now actually runs.** Pinned to the `macos-26`
  runner — `macos-latest` is still macOS 15, which can't load
  Studio's macOS 26.4+ test bundle. Bridge stays on
  `macos-latest` because it explicitly targets `.v15` for SPI
  reach.
- **Bridge platform lowered** to `.macOS(.v15)` so the package
  builds on the same CI runner that hosts every other Sequoia
  machine on the team. Studio still targets 26.4+.
- **Code signing disabled** for CI Studio builds
  (`CODE_SIGNING_ALLOWED=NO` + `CODE_SIGNING_REQUIRED=NO` +
  `CODE_SIGN_IDENTITY=`) — the development certificate is
  local-only and not available to runners; the binary isn't
  distributed from CI.
- **Pinned to `latest-stable` Xcode** via
  `maxim-lobanov/setup-xcode` so the Swift 6.2 toolchain the
  Bridge package manifest requires is actually present, and
  stopped hiding `xcodebuild` failures behind `xcbeautify`'s
  exit status.
- **Stale ProFeatureTests count** updated for the new
  `componentDiagrams` Pro feature case.

### Fixed — Bridge

- **`ClassDiagramCommand` help-text line length** — wrapped a 211-
  char `@Option(help:)` string to stay under the 200-char
  hard SwiftLint cap.

---

## [0.3.0] — 2026-05-09

This release lands every diagram type planned for the v1.0 surface
(seven total), the SwiftUML Studio macOS app with Explorer / Developer
modes and a Pro tier, the SwiftSyntax-primary parser, native SVG
rendering, and the Swift 6 strict-concurrency migration. Remaining
v1.0 work is App Store / SPI / Homebrew distribution and a small
backlog of explicitly-deferred Studio integrations called out below.

### Added — Diagram Types

- **Dependency graphs (M4)** — `swiftumlbridge deps` CLI command with `--modules`, `--types`, `--public-only`, `--exclude`; module-level and type-level dependency analysis with cycle detection; PlantUML and Mermaid emitters
- **Activity diagrams (M5)** — `swiftumlbridge activity` CLI; control-flow extraction from imperative function bodies (branches, loops, `switch`, `do/catch`); native SVG renderer
- **State machine diagrams (M6)** — `swiftumlbridge state` CLI; enum-driven state machine detection with confidence scoring, where-clause guards, property-wrapper enum inference; PlantUML, Mermaid, and SVG emitters
- **Entity-Relationship diagrams (M7)** — `swiftumlbridge er` CLI; SwiftData `@Model` and `@Relationship` extraction; PlantUML entity and Mermaid `erDiagram` emitters
- **ER expansion: Core Data + GRDB + SQLite.swift (M7+)** — `swiftumlbridge er` now also accepts Core Data `.xcdatamodeld` bundles (XML parsed via `XMLDocument`, version selected via `.xccurrentversion`, parentEntity surfaced as an "is a" edge) and Swift sources containing GRDB (`FetchableRecord`/`PersistableRecord`/etc. with `belongsTo` / `hasMany` / `hasOne` typed cardinality) or SQLite.swift (`Table("name")` + `Expression<T>("col")` namespace types). Studio's Open dialog accepts `.xcdatamodeld`. Closes all four sub-milestones (C1, C2, G1, G2) of `docs/internal/er-diagram-expansion-plan.md`.
- **Component diagrams** — new `swiftumlbridge component --package <Package.swift>` subcommand. Maps SPM targets to UML components, lists each target's public types as provided interfaces, and renders `target_dependencies` as `..>` edges. PlantUML emits standard `component` syntax with `<<library>>` / `<<executable>>` / `<<test>>` stereotypes; Mermaid falls back to a `flowchart TD` with subgraphs (Mermaid lacks a dedicated component dialect). Test targets are excluded by default; `--include-test-targets` opts in. Fills #4 ("Component diagram") in the prioritized ranking of `docs/internal/missing-uml-diagrams.md`. Studio integration deferred.

### Added — Output Formats

- **Nomnoml** class diagram emitter with locally bundled JS for offline rendering
- **Native SVG** format with Dagre layout via JavaScriptCore (Phase D), plus a SwiftUI `Canvas` renderer for in-app display

### Added — Parsing

- **SwiftSyntax-primary parser (M5)** — replaces SourceKitten as the primary AST source for newer functionality; SourceKitten retained for declarations
- **Macro-aware stereotypes** — `MacroConformanceTable` maps macros (`@Observable`, `@Model`, etc.) to synthetic conformances surfaced in diagrams
- Attribute fields exposed on `SyntaxStructure` for macro-aware diagrams
- **Multi-module SPM cross-references (M12)** — public `SPMPackageDescription` / `SPMTargetDescription` types and an `SPMPackageReader` that runs `swift package describe --type json`; new `ClassDiagramGenerator.generateScript(forPackage:packageRoot:)` entry tags each parsed type with its owning target. PlantUML emits the module as an additional stereotype (`<<class>> <<Networking>>`). Surfaced via `swiftumlbridge classdiagram --package <Package.swift>`. Mermaid/Nomnoml emitter changes, `--package` on `deps`, and Studio integration deferred.
- **`SequenceParticipant.sourceLocation`** — sequence-diagram participants now carry the source location of their underlying type so the Studio app can support reveal-in-source on participant clicks. `SequenceSVGRenderer.computeLayout` accepts an optional `typeLocations: [String: SourceLocation]` map that `SequenceDiagramGenerator` builds from a second pass over each file.

### Added — Diagram Interaction

- **Unified `DiagramViewport`** shared by the class, sequence, and activity native canvases — replaces three duplicated copies of scale/offset state
- **Floating zoom toolbar** (top-trailing): zoom in / zoom out / fit-to-window / actual size / reset, with a live percent label and standard mac shortcuts (⌘= ⌘− ⌘9 ⌘0 ⇧⌘R)
- **Single-click node selection** on class diagrams — selected node is drawn with an accent-colored ring; clicking the canvas background clears the selection
- **`SourceLocation` on `LayoutNode`** — public framework type carrying file path + 1-based line/column, populated by `SyntaxStructureBuilder` from a SwiftSyntax `SourceLocationConverter` for class / struct / enum / actor / protocol / extension declarations
- **"Reveal in Source"** floating button (⌘J) — when a node with a known `sourceLocation` is selected, opens the file in the developer-layout source pane, scrolls to the line, and highlights it in yellow
- **`SourceEditorView` rewritten** as an `NSViewRepresentable` around `NSTextView` to support line scrolling and back-fill highlighting (replaces the previous disabled `TextEditor`)
- **Hover tooltips** on class-diagram nodes — top-leading floating panel showing the node's stereotype, label, and (when available) the source `filename:line`
- **Diagram export menu** (top-trailing) — saves the currently-displayed diagram as PDF (vector, via SwiftUI `ImageRenderer` + `CGContext` PDF consumer), PNG (raster, 2× retina), SVG (when the script's format is already SVG), or source text (`.puml` / `.mmd` / `.nomnoml`) for WebView-rendered formats. Menu items adapt to what the active script supports.
- **Sequence-diagram selection + click-to-source** — single-click a participant box (top or bottom mirror) selects it (accent ring), hover shows the `NodeInfoTooltip`, and "Reveal in Source" jumps to the underlying type's declaration when known. Mirrors what class diagrams gained in the earlier phases.
- **Cmd+scroll-wheel zoom** on all three native canvases — wraps the SwiftUI canvas in an `NSHostingView` subclass that intercepts ⌘+scroll and calls `viewport.zoomIn`/`zoomOut`. Non-⌘ scroll falls through so trackpad pan still works. Cursor-centered zoom deferred.
- **Arrow-key navigation between selected nodes** — when a class- or sequence-diagram canvas has keyboard focus, arrow keys move the selection to the spatially nearest node in that direction (via `NativeDiagramGeometry.nextNode` — picks the closest candidate strictly past the current node along the dominant axis); Esc clears selection. Sequence diagrams only honor left/right since participants share a single row. Pressing an arrow with nothing selected picks the leftmost-topmost node as the starting point.

### Changed — Theming

- **Dark mode polish across native canvases and WebViews.** Native renderers now use `Color(nsColor: .labelColor)` / `.controlBackgroundColor` / `.textBackgroundColor` instead of hardcoded near-white/near-black values, so diagrams render correctly in dark mode. Activity-diagram start/end terminals and fork/join bars switched from a near-black fill (which disappeared into the dark background) to `.labelColor`. Mermaid in `DiagramWebView` now reads `colorScheme` and emits `theme: 'dark'` with a dark page background when applicable; Nomnoml and the SVG fallback adapt their page background. PlantUML remote rendering remains light-only (planttext.com is outside our control); Nomnoml's canvas content also stays light because nomnoml.js draws with hardcoded colors — both documented as known limitations.

### Added — Studio App

- **Two app modes** (`AppMode`): `explorer` (insight-driven default) and `developer` (full-featured three-pane workspace), toggled via the toolbar Picker
- **Project Dashboard** (`ProjectDashboardView`) with stats, insights, and one-click suggestion cards
- **InsightEngine** — plain-language project insights derived from `ProjectAnalyzer`
- **SuggestionEngine** + `SuggestionDispatcher` — actionable diagram suggestions with confidence scoring
- **Explorer Mode** — simplified UI for non-developer users (`ExplorerSidebar`, `ExplorerToolbar`, `ExplorerDetailView`)
- **Pro subscription tier** (StoreKit 2) — `SubscriptionManager`, `SubscriptionProviding`, `FeatureGate`, `PaywallView`, `ReviewReminderManager`, `Configuration.storekit`
- **Architecture Change Tracking (Phase 4)** — diff view comparing snapshots over time for Pro subscribers (`ArchitectureDiffView`, `ProjectSnapshot`, `SnapshotManager`)
- **3-pane NavigationSplitView** layout with sidebar / detail / inspector
- **History sidebar** with diagram restoration and entry-point menu
- **File browser sidebar** with tabbed preview
- **Live-updating preview** with explicit save action
- **MarkupView** annotation overlay tied to diagram entities
- **Inspector strip** + per-mode controls (`SequenceControlsView`, `ActivityControlsView`)
- **SPM package mode** — new "Open Package…" toolbar button (⇧⌘O) opens an SPM directory and runs `swift package describe` off the main actor; class-diagram generation switches to the module-aware `generateScript(forPackage:)` entry. Each native-canvas node gets a thin colored stripe along its bottom edge with the owning module's name (deterministic per-module color via `NativeDiagramGeometry.moduleColor`). The `ClassDiagramGenerating` protocol gained a default-implementing `generateScript(forPackage:)` so mocks degrade gracefully to the path-based flow. Per-module dashboard and module-grouped layout deferred.

### Added — Tests & Quality

- ViewInspector test coverage for `ProjectDashboardView`, `ArchitectureDiffView`, `PaywallView`, `DiagramPreviewView`, `HistoryItemRow`, `SnapshotRowView`, `MarkupView`
- Geometry helpers extracted from `NativeDiagramView` and `NativeSequenceDiagramView` for unit-testable layout
- Protocol abstractions (`DiagramGenerating` family, `SubscriptionProviding`) for dependency-injected testing
- SampleProject fixture enriched for state-machine and sequence-diagram coverage
- 89% test coverage on the Bridge package, 70%+ on the Studio app

### Changed

- **Project rename**: `SwiftPlantUMLstudio` → `SwiftUMLStudio` (working dir, GitHub repo, all targets)
- **Migrated persistence from Core Data to SwiftData** (`PersistenceController`, `DiagramEntity`, `ProjectSnapshot`)
- Modernized to macOS 26 `Tab` API in detail pane (replacing deprecated `tabItem()`)
- Moved project analysis off the main actor to avoid UI blocking
- Switched `Task.sleep` to `Duration`-based API
- Async/await for notification authorization request
- PRD revised to v1.2 covering both Bridge and Studio as first-class products
- CLAUDE.md refreshed to reflect post-M10 state (six diagram types, Swift 6 strict concurrency, Studio architecture)

### Fixed

- Sequence diagram regeneration bug from file-browser sidebar
- `@MainActor` test hangs and Core Data crashes on macOS 26 beta
- DiagramEntity crash; toolbar overflow on small windows
- Empty-paths crash in `ProjectAnalyzer`
- Test isolation issues (UserDefaults injection, removed no-op `.serialized`)
- All SwiftLint violations (multiple cleanup passes — final state: zero warnings, zero errors)
- Accessibility labels and deprecated APIs in native Canvas views
- Stale `ProFeatureTests` and `DiagramModeTests` after enum cases were added

### Removed

- Obsolete plan docs from earlier phases

---

## [0.2.0] — 2026-02-28

### Added

- **M2 — Mermaid.js class diagram output** — first-class Mermaid emitter alongside PlantUML
- **M3 — Sequence diagrams** — static call-graph extraction (`CallGraphExtractor`) and `SequenceDiagramGenerator` with PlantUML and Mermaid emitters; `--depth` and `--entry` CLI flags
- Studio user guide
- GitHub README

### Changed

- Eliminated all force unwraps and `@unchecked Sendable` annotations from the parsing and emitter layers

### Fixed

- SwiftLint violations across the SwiftUMLBridge package

---

## [0.1.0] — 2026-02-27

### Added

- SwiftUMLBridge local Swift package (M0): three-layer parsing/model/emitter architecture powered by SourceKitten, swift-argument-parser, and Yams
- `swiftumlbridge classdiagram` CLI command with `--format`, `--output`, `--sdk`, and `--exclude` options
- `BridgeLogger` singleton wrapping `os.Logger` (replaces SwiftyBeaver)
- macOS SwiftUI studio front-end (M1): file picker, PlantUML preview via planttext.com WebView, toolbar Generate button
- User guide, tutorial, and reference documentation in `docs/`
- Test suite raising SwiftUMLBridge framework coverage from 35% to 89% (229 tests)

### Changed

- **Swift 6 strict concurrency** (`846adfa`):
  - Enabled `swiftLanguageMode(.v6)` in `Package.swift` and `SWIFT_VERSION = 6.0` in the Xcode project for all targets
  - `DiagramPresenting` protocol replaced callback-based `present(script:completionHandler:)` with `async func present(script:)` and added `Sendable` conformance
  - `ClassDiagramGenerator.generate()` methods are now `async`; `DispatchSemaphore`-based `outputDiagram()` removed
  - New public `ClassDiagramGenerator.generateScript(for paths: [String], ...)` synchronous method as the GUI integration point
  - `BrowserPresenter.present()` wraps `NSWorkspace.shared.open()` in `await MainActor.run {}`
  - `BridgeLogger.shared` changed from `var` to `let`; class marked `@unchecked Sendable`
  - `DiagramScript` and `SyntaxStructure` marked `@unchecked Sendable`
  - Full `Sendable` conformance added to all model value types: `Color`, `Theme`, `Version`, `Stereotype`/`Stereotypes`/`Spot`, `Configuration`, `AccessLevel`, `ExtensionVisualization`, `RelationshipInlineStyle`, `RelationshipStyle`, `Relationship`, `RelationshipOptions`, `FileOptions`, `ElementOptions`, `PageTexts`
  - Static mutable singletons and collections converted from `var` to `let`
  - `ClassDiagramCommand` and `SwiftUMLBridgeCLI` migrated to `AsyncParsableCommand`
  - App `DiagramViewModel` replaced GCD + `SwiftUIPresenter` with `Task { await Task.detached { }.value }`
- `Color` enum cases converted to camelCase
- Yams dependency bumped from 5.0.0 to 6.0.0

### Removed

- `SwiftUIPresenter.swift` — no longer needed after async protocol migration
- `outputDiagram(for:with:processingStartDate:)` internal method on `ClassDiagramGenerator`
- All `DispatchSemaphore` usage

### Fixed

- All SwiftLint violations resolved at project inception
