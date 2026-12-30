# Desired outcomes

What people should be able to do with SwiftUML Studio and its command, `swiftumlbridge`, the features that serve each outcome, and what is missing. **Two things matter most. Several diagrams say something false and look complete, such as an enum with one case out of four. And by default the command opens a public website with the diagram in its address, unless it is too big for one, and the README doesn't say so.**

It is for a Swift developer who has to understand a codebase, often one they didn't write, well enough to change it. This page puts the command first and the Mac app second. The app was only read, not run, and has no features here. Three smaller groups are served without an outcome of their own: teams that make diagrams in CI, for whom there is a line under outcome 8; people who write or review documentation; and developers who call `SwiftUMLBridgeFramework` from their own code, whose guide wasn't tried.

Each feature is listed once, under the outcome it mainly serves. A *gap* is something the docs promise that no scenario shows. A *mismatch* is something they promise that isn't so. *Not met* means that the project does what its docs say, and that isn't enough. Most of it was found on 29 December 2026, by following the guides, drawing small samples, and drawing [five real projects](#how-this-was-measured). Issues with a number below 366 were open already, and not all were tried again.

**Wrong docs:** some steps in the [README, tutorial and samples](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/396) don't work, and the app's guide [describes buttons that aren't there](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/395).

## What to work on next

The most serious first, as judged from this page on 29 December 2026. The order is a suggestion.

1. **A diagram goes to a public website, and the first page people read doesn't say so.** The README's first example sends the names in someone's code to planttext.com if the diagram is small, such as that of one folder. A bigger one is refused, but version 1.2.0, the latest release, sends any. *The README can say it today, small. Decision first for the rest:* should the command print, or draw on this Mac, unless told otherwise? [Issue 388](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/388), outcome 9.
2. **Three everyday things are drawn wrong, with nothing to show it.** `case a, b, c` loses all but the first case, `break` and `continue` go to the wrong step, and a diagram of only the public API shows private names. *Three fixes. The first is the smallest: a shared function with the three places that call it, and one place for SVG. The others are medium.* Issues [371](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/371), [367](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/367) and [373](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/373), outcomes 2, 3 and 6.
3. **The module graph reports cycles that aren't there.** It did in three of five real projects, because it takes a file's folder for its module. *Decisions first:* use the folder after `Sources`, as class diagrams do? And what is the module of an app's own files, which have no such folder? *Then small to medium.* [Issue 374](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/374), outcome 4.
4. **There is no first picture of a real project that can be read.** PlantUML is refused as too big for a web address, Mermaid draws at most 50,000 characters, which nothing says, and as SVG a small app of 40 files is 96,000 pixels wide. The command built as the guide says also crashes on SVG. *The docs first, small: start with one folder, and copy the bundle too. Then the layout, larger.* Issues [389](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/389) and [387](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/387), outcome 1.
5. **A renamed folder empties a saved graph, and the build stays green.** `deps` on a folder that isn't there writes an empty graph and succeeds. *Fix, small: class diagrams already have the check.* [Issue 378](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/378), outcome 8.

After these, the biggest question is whether a diagram should show [what uses what](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/377). The specs say that using a type isn't a relationship, and in an app most arrows then go to Apple's types, such as `View` and `Sendable`.

**Check soon, as it takes a minute:** activity diagrams in PlantUML, the default, [may not be readable at all](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/370) when a step has a string in it. There was no PlantUML here to try it with.

For the Mac app, the first question is [where people can get it](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/392).

## 1. I can get from the README to a picture of my own code that I can read

- **Features:** none. The steps are in the docs, and a scenario can't follow them.
- **Works:** building from source takes about four minutes, and all seven [samples](../../docs/samples/README.md) run with the command they give. A class diagram of an app with 44,802 lines takes half a second.
- **Not met:** a class diagram of a whole project is [one very wide row](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/389), and the docs' ways to cut it down still leave one. One folder of about 30 types is some 6,000 pixels wide, which can be read by scrolling. As Mermaid, all five projects are over the 50,000 characters that it draws.
- **Mismatches:**
  - the command built as the [user guide](../../docs/user/user-guide.md#build-from-source) says [crashes on `--format svg`](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/387), which is the tutorial's first picture.
  - nobody [can get the Mac app](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/392) without building it, though the guide says that it ships in two forms.
- **Met when:** someone who has never seen the project gets there with their own code in one sitting, without the troubleshooting page. Not measured.

## 2. I can see how a project I don't know is put together

- **Features:** [the arrows of a class diagram](Features/class/relationships.feature), [what is in its boxes](Features/class/members.feature) and [the targets of a package](Features/component/targets.feature).
- **Works:** 60 arrows picked at random from five projects were all in the source, between the right types. All 42 components and 163 arrows of WordPress-iOS's package were right.
- **Mismatches:**
  - only the [first case of `case a, b, c`](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/371) is drawn, and [macros](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/372) aren't drawn at all.
  - a component [lists types it only extends](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/376), Apple's included, and leaves out nested ones.
- **Not met:**
  - there is [no line for a type that holds or uses another](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/377). In IceCubesApp, a SwiftUI app, 679 pairs of types where one has a property of the other have none, and 92% of the arrows to supertypes go to types outside the project.
  - two types with one name can be mixed up, [without `--package`](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/302) and, less often, [with it](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/303).
  - an app made of [several local packages](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/375) can't be drawn as components, and dependencies on other packages aren't drawn or mentioned.
- **Gaps:** no scenario shows a generic type's parameters in its box, the marks for `@MainActor` and `@Observable`, or the module names that `--package` adds.
- **Met when:** after half an hour someone can name the main parts and the types that matter most, and a person who knows the code agrees. Not measured.

## 3. I can follow what a piece of code does when it runs

- **Features:** [the calls a method makes](Features/sequence/calls.feature), [the ways through it](Features/activity/control_flow.feature), and [the states something can be in](Features/state/detection.feature).
- **Mismatches in activity diagrams:** `break`, `continue`, `fallthrough` and a `throw` that is caught [go to the wrong step](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/367), two `async let`s are drawn [one after the other](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/369), and [`await` is written twice](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/364). In PlantUML they [may fail on a string](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/370).
- **Mismatches in the others:** a state is drawn as [final when the code can leave it](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/383), and a sequence diagram can [follow a call into the wrong body](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/304).
- **Not met:**
  - a sequence diagram [stops at a call on a property](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/385), even when its type is written. For 11 methods in real projects there were 191 arrows, and 184 notes for calls of any kind that couldn't be placed, closures and Swift's own methods included. [Some other calls](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/337) aren't followed either.
  - an enum whose cases hold values, the usual way to write a state, [is never drawn](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/384), and neither is [an optional one](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/310). Of 34 state machines found in real projects, 33 had low confidence.
  - a state machine spread over several files [misses a value written through a typealias](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/355), as the guide says, and a local variable with the property's name [can count as the property](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/311).
  - a loop's `where`, a `defer` and a labelled loop [come out wrong or empty](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/368).
- **Met when:** someone draws a flow they don't know, such as signing in, then steps through it in the debugger and finds nothing that matters missing. Not measured.

## 4. Before I change something, I can see what depends on it

- **Features:** [which types are built on which](Features/deps/types.feature) and [which modules import which](Features/deps/modules.feature), both with their cycles.
- **Mismatches:**
  - `import struct Foundation.Date` [makes a module of its own](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/374), which leaving out `Foundation` doesn't leave out.
  - with `--package`, a target that stands alone [is missing from three of the four formats](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/375), and one with a hyphen may break PlantUML.
- **Not met:**
  - a file's folder is taken for its module, as the guide says, so folders in a module [hide cycles and make them up](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/374). One arrow is drawn for every import line.
  - only inheriting and conforming count, so "what uses this type?" [has no answer](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/377).
- **Open question:** is a class that conforms to a protocol [inheriting from it](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/397)? The class diagram says no. `deps` says yes, and so do its docs.
- **Met when:** someone renames a type, and the files that stop compiling are the ones that the graph named. Today most wouldn't be.

## 5. I can see what data my app keeps, and how it fits together

- **Features:** [SwiftData](Features/er/entities.feature), [Core Data](Features/er/core_data.feature), [GRDB](Features/er/grdb.feature) and [SQLite.swift](Features/er/sqlite.feature).
- **Works:** all 62 entities and 542 attributes of WordPress-iOS's Core Data model are right.
- **Mismatches:**
  - Core Data: a many-to-many [is drawn as one-to-many, and a one-to-one as many-to-one](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/381). That is 18 of that model's 47 relationships, and 17 more say "exactly one" where there may be none.
  - SwiftData: some [attributes](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/340) and [relationships](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/341) are missing, and [others are doubled](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/341).
  - GRDB: a record that [conforms in an extension](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/379) isn't found, as in GRDB's own demo app, and computed properties are drawn as columns.
  - SQLite.swift: [foreign keys](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/380) are never drawn, and tables written as plain constants aren't found.
- **Not met:** `er` on a project's folder [doesn't find its Core Data model](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/378), and says that there is none.
- **Open question:** what to do with [keys, versions and inheritance](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/342) of SwiftData models.
- **Met when:** someone who knows the data finds no mistakes in the diagram.

## 6. I can cut a diagram down to what I want to show

- **Features:** [which files are read](Features/files/exclude_paths.feature). What the configuration does to arrows and members is in outcome 2's features.
- **Mismatch:** a diagram of only the public API [shows private names](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/373) from extensions, and leaves out what a public protocol or enum holds. On this project's own framework, the tutorial's settings leave 95 private and 334 internal members in.
- **Not met:** no option draws [one type and its neighbours](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/389).
- **Gaps:** hiding types by name, themes, titles and the rest of the [configuration file](../../docs/user/reference.md#configuration-file-schema). Those tried worked.
- **Met when:** someone publishes a diagram of their public API and nothing in it is private.

## 7. I can tell how far to believe a diagram

Someone who doesn't know the code can't see that a diagram is wrong, so it has to say what it left out.

- **Features:** none of its own. Scenarios on [state machines](Features/state/detection.feature) show the confidence and the notes, and those on [calls](Features/sequence/calls.feature) show the note for one that isn't resolved.
- **Not met:**
  - a [state or sequence diagram doesn't say](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/382) what it leaves out: a transition, calls past the depth limit, or that two calls are the two sides of an `if`.
  - a file that [can't be read](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/378) is left out without a word, and one that doesn't parse is half read.
- **Gap:** the warnings about [code nested too deep](../../docs/user/reference.md#root-command) to read. Both appeared when tried.
- **Met when:** for everything on this page that a diagram leaves out, the diagram or the command says so. For most of it, neither does today.

## 8. A diagram in my docs or CI is right, and stays right

- **Features:** none.
- **Works:** the same code gave the same text on every run, in five projects, and a run left nothing in the project.
- **Not met:** `deps` on a folder that isn't there [writes an empty graph and succeeds](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/378), so a renamed folder empties a saved graph and the build stays green.
- **Mismatches:**
  - a type called `Note`, `Link` or `Box` makes a Mermaid sequence diagram [that can't be drawn](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/386).
  - the recipes for CI [install version 1.0.0](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/387), with bugs that the docs say are fixed.
- **Gaps:** no scenario shows the exit codes, the four formats side by side, or that the same code gives the same text.
- **Met when:** a diagram on GitHub is drawn as it should be, and the build fails whenever it couldn't be made. Not tried: GitHub's own Mermaid, and the action.

## 9. My code stays on my Mac unless I choose otherwise

- **Features:** none.
- **Works:** `--output consoleOnly` only prints. `--format svg` draws on the Mac, except for `state` and `er`, which have no SVG and open mermaid.live. By its code, the Mac app draws everything but PlantUML itself, and asks before it sends that.
- **Not met:** without `--output`, the command [opens a public website with the diagram in the address](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/388), if it is under 8,000 characters or isn't PlantUML. The user guide names the site; the README and `--help` don't.
- **Gap:** no scenario shows what is sent, where, or that nothing is when it is [too big](../../docs/user/reference.md#diagrams-too-big-for-planttextcom).
- **Met when:** nobody is surprised. The command says where a diagram is going before it goes, or doesn't send it.

## 10. I can see how a project changes, and what I saved is still there

This is the Mac app's, and all of it comes from reading the code.

- **Features:** none. The app has unit tests, and its features would need a place of their own.
- **Works,** by its code: opening a project again compares it with the last snapshot of the same files.
- **Mismatches:**
  - the comparison after saving a snapshot [is always zero](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/391), because the snapshot is compared with itself.
  - a saved diagram [is drawn again from today's files](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/390), unless the same files and settings are still chosen. In Explorer it can't be opened at all.
- **Not met:** if the app can't open its database, it [crashes at every launch](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/394).
- **Open question:** [what is paid for](https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/393)? The paywall sells three things that are free, and when the store can't be reached everything is.
- **Met when:** someone opens last month's diagram beside today's and sees what changed.

## How this was measured

- **Five real projects,** as they were on 29 December 2026: Gifski (40 Swift files), swift-argument-parser (171), vapor (305), IceCubesApp (431) and WordPress-iOS (3,630). Arrows were checked against the source, and the Core Data model against its own file.
- **The guides:** each step of the tutorial for the command, the build from source, and the commands of all the samples, always with `--output consoleOnly`.
- **Not tried:** sending a diagram to a website, PlantUML itself, Homebrew, the GitHub Action, Xcode Cloud, Fastlane, the Mac app, and calling the framework from other code. GRDB samples were compiled; SQLite.swift ones weren't.
