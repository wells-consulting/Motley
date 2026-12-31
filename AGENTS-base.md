# Shared Agent Guide

Read `VOICE.md`, `TERMS.md`, and this file before you change code or text. The project’s `AGENTS.md` adds its own rules and wins for this project. `VOICE.md` wins on writing style.

## Communication

Be concise. Skip narration of your thought process: do the work, then summarize it briefly. Don’t announce each step, and don’t praise. Give the cold truth, and work with the least back-and-forth.

## General

- Reduce indentation. Use guards, early returns, and `continue`.
- Use enums instead of booleans for a parameter with named states.
- Comment why, not what. Skip a comment that repeats the code. Use examples when they help.
- Don’t touch code unrelated to the change. Don’t add comments to a block you didn’t create or modify. Change as few lines as the feature allows.
- **A lint warning means you’re not done.** Don’t disable a rule or write the pattern planning to fix it later. When silencing a rule is the only option, use `// swiftlint:disable rule` with a matching `// swiftlint:enable rule`, or `// swiftlint:disable:next rule` for one line, keep the block small, and say why it’s there.
- Use the agent’s built-in file tools for edits: `edit` for targeted changes and `write` for new files or whole rewrites. Use a script for mechanical changes across many files or for generated files, and check the result with `git diff`.

## Branches and worktrees

Branch names are `<type>/[<reference>-]<slug>`. The first part is a folder in Git UI tools, so the name has one slash and nothing nested below it.

| Type | Use |
| --- | --- |
| `feature/` | New behavior or UI |
| `fix/` | Bug fix or regression |
| `refactor/` | No intended behavior change |
| `chore/` | Build, dependencies, scripts, lint |
| `docs/` | Plans, notes, reference |
| `spike/` | Investigation; merge the findings and delete the branch |
| `release/` | Release cuts and maintenance lines, such as `release/2.5.0` |

- The slug is lowercase kebab-case, 2-4 parts, with no names or dates. Keep the whole name under 40 characters when it fits, and never over 60. A release slug may carry dots: `release/2.5.0`, `release/2.5.x-tvos`.
- A reference is optional, and there is only one. Count it as one of the slug’s parts. Use a ticket number when there is one, or the six-character diagnostics reference: `fix/1234-library-scroll`, `fix/twc4ep-player-audio`. If a branch has both, the ticket goes in the name and both go in the commit.
- Branch from a remote main (`github/main` or `corktree/main`) into the local name. `corktree/...` and `github/...` are remote-tracking refs, not local branches.
- No `wip/` or long-lived personal branches. A draft pull request or a stash is for work that isn’t ready.

Each task gets its own worktree at `~/Sources/Worktrees/<Project>-<type>-<slug>` when `~/Sources/Worktrees` exists, with the slash in the branch name replaced by a dash. If that folder isn’t available, put the worktree beside the main checkout at `../<Project>-<type>-<slug>`. The branch is always the worktree’s directory name, one branch per worktree, and the main checkout stays on `main`. Siblings keep each worktree’s `build/`, DerivedData and SourcePackages separate; don’t nest a worktree inside the repo.

```bash
Scripts/create-worktree.sh feature/offline-downloads
Scripts/create-worktree.sh --reference 1234 fix/1234-library-scroll
Scripts/create-worktree.sh --reference TWC4EP --record Documents/Findings/player-audio.md fix/twc4ep-player-audio
Scripts/create-worktree.sh fix/tvos-settings-focus corktree/main
```

`create-worktree.sh` checks the name, creates the branch and worktree, and records the branch’s metadata. It doesn’t fetch, so fetch first when the base should be current, and it leaves the branch without an upstream; the first `git push -u github <branch>` sets one. For a `spike/` branch that was never merged, delete it with `git branch -D` after removing the worktree.

### Keeping the source

The branch name is a handle, not the record. A ticket, diagnostics bundle, forum thread or other starting point goes in two places instead.

- The local sidecar is `devprocess-branches.jsonl` in the `.git` folder all worktrees share. `create-worktree.sh` adds the branch and its reference; `Scripts/manage-branch.py set`, `show` and `clear` add, print and remove entries later. It can hold the local bundle path and tester folder, so it stays out of git.
- The durable record is a tracked file on `main`, passed with `--record`, such as `Documents/Findings/<name>.md` where the project has Findings, or the ticket itself. The sidecar points at it. A diagnostics reference needs `--record`; a ticket doesn’t. If the file moves under `Documents/`, update the record path.

Every commit on a branch with a reference ends with the matching trailer:

```text
Diagnostics: TWC4EP
```

`Issue: 1234` is for a ticket and `Reference: <code>` is for another source. The `commit-msg` hook uses the sidecar to require the trailer, so the reference survives a merge, a squash and the deleted branch. Put dates, build numbers, devices and extra links in the commit body or the tracked record, not in the branch name. A branch made without `create-worktree.sh` gets its metadata before the first commit:

```bash
Scripts/manage-branch.py set --reference TWC4EP --record Documents/Findings/player-audio.md fix/twc4ep-player-audio
```

After merging a branch into `main`, remove its worktree, local branch and sidecar in the same step. When you ask whether to merge, say that the cleanup is included. Keep them only if there’s a real reason to expect more work on the change, and tell the user what it is.

- Before removing them, check that the branch is merged, the worktree has no uncommitted or untracked files, and no other session is working in it. A new branch with no commits also shows up as merged, so look at its files too.
- Use `git worktree remove` without `--force` and `git branch -d`. If git refuses, stop and tell the user.
- Clear the sidecar with `Scripts/manage-branch.py clear <branch>`.
- Only clean up the branch you just merged. Leave `release/` branches and other sessions’ worktrees alone, and ask before deleting a branch on a remote.

## Swift

- Always choose async/await APIs over closure-based variants when they exist.
- Assume strict Swift concurrency rules. Never use Grand Central Dispatch; use modern Swift concurrency.
- `@Observable` classes are `@MainActor`, with a `nonisolated init` where an `EnvironmentKey.defaultValue` makes one. No `ObservableObject`, `@Published`, `@StateObject`, `@ObservedObject`, or `@EnvironmentObject` in new code. If one is already there, leave it unless the change touches it.
- Shared data lives in `@Observable` classes, owned with `@State` and passed with `@Bindable` or `@Environment`.
- `Sendable` value types. Actors hold shared mutable state that needs isolation.
- Prefer Swift-native and modern Foundation APIs: `replacing(_:with:)` instead of `replacingOccurrences(of:with:)`, `URL.documentsDirectory`, and `appending(path:)`.
- Never use legacy `Formatter` subclasses such as `DateFormatter`, `NumberFormatter`, or `MeasurementFormatter`, and never use C-style string formatting such as `String(format: "%.2f", value)`. Use `FormatStyle`: `date.formatted(date: .abbreviated, time: .shortened)`, `Date(inputString, strategy: .iso8601)`, `.number.precision(.fractionLength(2))`, or `Text(value, format: ...)`.
- Prefer static member lookup: `.circle`, not `Circle()`; `.borderedProminent`, not `BorderedProminentButtonStyle()`.
- Filter user input with `localizedStandardContains()`, not `contains()`.
- Avoid force unwraps and force `try` unless the failure is unrecoverable.
- **No `try?`.** Use `do`/`catch` and handle or log the error, or `log.do("activity") { ... }` when a failure is allowed. Swallowing errors isn’t allowed.
- **No global variables or free functions.** Put them in an enum: `enum Constants { static let value = 1234 }`.
- **No `Bool?`.** Use a plain `Bool` with a default, or an enum if “unset” is a real state.
- **No SF Symbol strings** (`systemName: "..."`, `systemImage: "..."`, or `SFSymbol.x.rawValue`). Use Motley’s `SFSymbol`: `Image(.some_case)` or `Label(..., symbol: .some_case)`. Only the project’s symbol-mapping file may turn a name into a string.
- **No Unicode escape sequences** for printable characters. Type the character itself instead of `\u{201C}`; Swift source is UTF-8.
- **Copyright header** in every file. **Sort imports**, with blank lines between groups. Use **trailing commas** in multiline declarations, calls, and collection literals. Make `@State` private. Use early returns.
- Put attributes on the **line before** the declaration. That covers `@ViewBuilder`, `@discardableResult`, `@ObservationIgnored`, `@available`, and the like. `@MainActor @Observable` stay together above the `final class`; property wrappers (`@State private var`, `@Binding private var`, `@Environment(\.dismiss) private var`, `@FocusState private var`) and `@ObservationIgnored` on a stored property stay on one line.
- **One type per file.** Nest a type inside its parent, or keep it in the same file, only when it needs `private` or `fileprivate` access.
- Use `final class` for types nothing subclasses.
- Access control: `private` for internal state and helper methods; `private(set)` for what’s readable outside and writable inside; no explicit `internal`.

## Code layout

- Blank lines are placed by hand. If the body has blank lines separating sections, add one after the opening brace; if it’s compact, don’t. Never add a blank line before the closing brace.
- Long parameter lists wrap one per line, with the closing paren on its own line.
- `// MARK: - Section Name` starts a section, in Title Case. `// MARK:` without the dash is a subsection.
- `guard let self else { return }` in escaping closures.
- Small helpers inside a function are fine when only that function uses them.
- Prefer a clear, slightly repetitive `switch` over something clever.

## SwiftUI

- Use `foregroundStyle()`, not `foregroundColor()`. Use `clipShape(.rect(cornerRadius:))`, not `cornerRadius()`. Use the `Tab` API, not `tabItem()`. Use `scrollIndicators(.hidden)`, not `showsIndicators: false`.
- Never use the one-parameter `onChange()`: use the two-parameter variant or none.
- Never use `onTapGesture()` unless you need a tap’s location or count. Everything else is a `Button`.
- Never use `Task.sleep(nanoseconds:)`; use `Task.sleep(for:)`.
- Never use `UIScreen.main.bounds` to read the available space. Use `navigationDestination(for:)` with `NavigationStack`, not `NavigationView`.
- Don’t use `GeometryReader` when a newer alternative works, such as `containerRelativeFrame()` or `visualEffect()`.
- Don’t break views up with computed properties. Put subviews in new `View` structs. Avoid `AnyView` unless it’s absolutely required.
- Don’t force specific font sizes; use Dynamic Type. Don’t apply `fontWeight()`; use `bold()`.
- Don’t hard-code padding and stack spacing unless asked. Don’t use UIKit colors in SwiftUI code.
- When an image labels a button, give it text too: `Button("Tap me", systemImage: "plus", action: ...)`.
- Prefer `ImageRenderer` to `UIGraphicsImageRenderer`.
- For `ForEach` over an enumerated sequence, don’t convert it to an array: `ForEach(x.enumerated(), id: \.element.id)`.
- Use the newest scrolling APIs for item scrolling and positioning, such as `ScrollPosition` and `defaultScrollAnchor`. Avoid `ScrollViewReader`.
- Put view logic in a view model or similar, where it can be tested.
- A `#Preview` that uses a fixture or `Preview Content` sits inside `#if DEBUG`, or an archive fails while previews still compile.
- In a view, `@FocusState` properties come first, then `let` fields, `@Binding` properties, `@State` properties, the initializer, `var body`, `@ViewBuilder` subviews, and helper methods. (Project-specific view layout rules may add to this.)

## Documentation

- Markdown in `Documents/` isn’t hard-wrapped: one line per paragraph, list item, and table row. Code blocks keep their own lines. This is a Markdown rule only; Swift and other source files follow the formatter.

## Build queue

Every heavy build or test on this Mac goes through `xq`, a queue all projects, terminals, and agents share. It runs one job at a time and lends each simulator to one job.

- Wrap a direct `xcodebuild`, `swift build`, or `swift test`: `xq run --label "<Project> <what>" -- <command>`. A waiting job prints its place in the queue on stderr; let it wait instead of retrying or starting something else.
- Heavy scripts queue themselves through `Scripts/lib/xq.sh` when the project has it. Run them normally, not inside `xq run`.
- While you work, run only the suites the change touches. Run the project’s full check, such as `Scripts/verify-platforms.sh`, once when the change is ready. Where the project has `Scripts/lib/check-log.sh`, that check skips what already passed for the same code in any worktree, so don’t repeat it after a merge or before a push.
- `xq` can’t see Xcode’s MCP tools or XcodeBuildMCP. Hold a turn around them with the xq `take` and `give` tools, or with `xq take --label "<Project> in Xcode"` and `xq give <number>` in the same shell. Name the simulators you’ll use with `--sim`, and give the turn back before running a project script or pushing, also when the work failed.
- Don’t use a simulator that `xq status` says is lent to another job. Use `xq status` and `xq explain` to see the queue, and read `xq guide` once before the first queued job.
- Without `xq` installed, scripts and direct commands run normally.

## Files shared through DevProcess

`DevProcess.lock` lists the scripts, hooks, config, and guides copied from `~/Sources/DevProcess`. Don’t edit them in the project: change them in `~/Sources/DevProcess/Shared/`, then run `~/Sources/DevProcess/bin/sync.sh` on each project that uses the file. Where the project has `Scripts/check-shared.sh`, its pre-push hook fails when a locked file differs. What differs in the project, such as source folders, lives in `Scripts/project.env`.

## Skills

A project’s own skills live in `.agents/skills/<name>/SKILL.md`, the neutral path OpenCode reads. Claude Code reads `.claude/skills/`, so each project commits a relative symlink there. Edit the real file, and keep frontmatter to `name` and `description`: anything else belongs to one agent and the other ignores it.
