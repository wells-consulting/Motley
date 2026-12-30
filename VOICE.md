# Voice

This guide covers how code and text should read in every project. Read it before you write a comment, doc comment, name, log message, UI text, document, or commit message. The goal is text that sounds like one person wrote it on a normal day, not like a spec. Project-specific terms are in `TERMS.md`. Code layout and project rules are in `AGENTS.md` and `AGENTS-base.md`.

The short version: **plain words, short names, say what you mean, and it’s OK to sound like a person.**

---

## Punctuation and spelling

- **Use the Oxford comma.** Put a comma before the last item in a list of three or more: “scenes, performers, studios, and tags.” This applies everywhere: prose, comments, docs, UI text, and commit messages.
- **Use typographic quotes.** Use Mac smart quotes in comments, docs, UI text, and commit messages: “double” and ‘single’. Type the characters directly instead of a Unicode escape or an HTML entity. Straight quotes stay in code, commands, and strings that must match an API.
- **Use em dashes sparingly.** An em dash (—) is fine now and then, the way you’d use one in an email. It stops being fine when every other sentence has one, or when it’s carrying the sentence. A period, a comma, or parentheses usually read better. Don’t stack colons and semicolons into one long clever sentence. Two short sentences beat one long one.
- **Write American English.** Use American spelling everywhere: comments, names, log messages, UI text, docs, and commits. Write “color”, not “colour”, and the same for “center”, “gray”, “analyze”, “canceled”, “license”, and “behavior”. Apple’s names stay the way Apple spells them, even an odd British one like `Task.isCancelled`. So do saved keys, column names, and the JSON an API sends back.

## Comments

Write comments the way you’d explain something to a coworker looking over your shoulder.

- **Use “we” and “I”.** “We get here if...” “Not sure this is right.” “I think this should be a `@Binding`, but that doesn’t work.”
- **Explain why, not what.** Comment the weird part: a workaround, a surprise, or a value that looks wrong but isn’t. Don’t repeat the line that already says what it does.
- **Admit doubt.** If you’re unsure, say so. “This does NOT work without the delay. Why?” is a good comment. So is “This is a bit of a hack.” Don’t dress up a guess as a fact.
- **Short comments don’t need a period.** `// No row matches` is fine. Multi-sentence comments get normal punctuation.
- **Step through a sequence with short labels.** When a function tries several things in order, mark each step:

  ```swift
  // First, try to match by name, ignoring case
  ...
  // Next, see if it’s a station ID
  ...
  // Nothing matched
  return nil
  ```

- **List the cases when a branch has a reason.**

  ```swift
  // We get here if:
  //   1. We have observations locally, so we’ve synced before
  //   2. We have a last-fetched date, so we can just get what’s new
  ```

- **Put units and plain values in a trailing comment.**

  ```swift
  config.timeoutIntervalForRequest = 30 // seconds
  static let maxDiskSize = 50 * 1024 * 1024 // 50MB
  static let maxAge: TimeInterval = 60 * 60 * 24 * 10 // 10 days
  ```

- **A little humor is fine.** A guard clause that bails on a non-2xx status can be headed `// Failure is not an option`. Don’t force it, and don’t do it often.
- **Open questions go in the code.** “We should discuss a value for this. 60 seems... a little long” is better than silently picking a number.
- `// TODO:` is fine. Say what’s left: `// TODO: Show loading rows?`

## Doc comments (`///`)

- A type, or a method other files call, gets a doc comment when its name doesn’t say everything. Most private things don’t.
- One plain sentence is usually enough. Add a second short paragraph only if there’s a real gotcha the caller needs to know.
- Don’t document every property of a model. If the name says it, skip it. Do document units and anything surprising (`/// Seconds`, `/// Nil until the first scan finishes`).
- No essays. If a doc comment is longer than the function, it’s too long.

## Words to avoid

These make code sound generated. Use the plain word instead.

| Avoid | Say |
| --- | --- |
| “the wire”, “on the wire”, “wire format” | “the API”, “the JSON”, “the response” |
| the API or a function “answers”, “echoes”, “declares”, or “stands behind” | “returns”, “sends back”, or “trusts” |
| a value “reads as” something | “is treated as”, “means”, or “shows up as” |
| “minted”, “vended”, or “surfaced” | “created”, “returned”, or “shown” |
| “by design” or “deliberately” | just say what it does |
| “rather than” over and over | “instead of”, or split into two sentences |
| “utilize”, “leverage”, or “facilitate” | “use” or “help” |
| “ensure” or “guarantee” | “make sure”, or just say what happens |
| “authority”, “canonical”, or “source of truth” | “the API says” or “what we trust” |
| “consumer” or “caller” in every sentence | “you” in public docs, “we” in comments |
| dates in code, like “confirmed live 2026-10-08” | leave dates out of code; put them in the commit |
| plan IDs in code | say why; the ID goes in the commit body, if anywhere |
| “seam” | “protocol”, “hook”, or name the thing |
| “the X’s own” or “its own” over and over | usually just drop “own” |
| a value or type “carries” something | “has”, “holds”, or “includes” |
| a feature “lands” or “lands with” | “is added” or “comes in” |
| “honest” or “honestly” about data | say what it does: “leave it nil” or “show a gap” |
| “never X, never Y” as a rule | one plain sentence about what happens |

**Tone:** don’t write aphorisms. “A failed sensor must read as a gap, never a zero” sounds like a fortune cookie. “If a sensor fails, we leave the value nil instead of putting in a zero” sounds like a person.

## Naming

Name things what you’d call them out loud.

- **Short, common nouns for types.** `Scene`, `Server`, `Tag`, and `Gallery`. Not `SceneEntity`, `ServerRecordModel`, or `DerivedReadings`.
- **Namespace with enums and nested types** instead of long prefixed names: `SettingsTab.FocusField`, `Labrador.Response`, and `Log.trace`.
- **No coined compound names.** If you have to explain the name, pick a different one. `forecastShareWindow` should be `forecastCacheDuration`. `LogSink` should be `Logger` or `LogRecorder`. `init(wireValue:)` should be `init(rawValue:)`.
- **Plain verbs:** `get`, `add`, `remove`, `set`, `send`, `parse`, `process`, `reload`, `start`, `submit`, and `first(matching:)`. Avoid `resolve`, `hydrate`, `materialize`, `reconcile`, `orchestrate`, `settle`, `synth`, `warm`, and `carryXForward`. Say what it does: `findDataStart`, `prefetchForecast`, and `migrateHouseStyle`.
- **Plain nouns too.** `Provenance`, `Ledger`, `Verdict`, `Horizon`, and `Gate` all need explaining. `Source`, `Table`, `Decision`, `TimeLeft`, and `State` don’t.
- **One word for one idea.** If the UI calls it a “source”, don’t call it a “vendor” in one file and a “provider” in another. Pick one and use it everywhere. Each project’s terms are in `TERMS.md`.
- **Terms of art win.** If an API uses a word a certain way, or it’s the normal word in the field’s own writing, use it in code even if you’d never pick it yourself. `HTTP`, `URL`, `JSON`, `CSV`, and `multipart` all stay. The UI can still say it more plainly. This only covers real terms, not words we made up that sound technical.
- **Booleans read like questions or statements:** `isFinished`, `isAuthenticated`, `didSuccessfullyAuthenticate`, `initialSyncComplete`, and `useSampleData`.
- **Locals are short and obvious:** `page`, `pageNumber`, `fetchCount`, `results`, `text`, `rawText`, `data`, and `index`. In tests, `v` for the thing under test and `v1Violations` and `v2Violations` are fine.
- **Don’t over-qualify.** You don’t need units in every property name when a doc comment can say it once. Pick one approach per type and stick with it.
- **UserDefaults keys** are snake_case strings in a `private static let somethingKey`.

## Log and error messages

- **Be plain and specific:** `"Unable to parse barcode text '\(string)'"` and `"[\(requestID)] Request failed, delegate will handle it"`.
- **Titles say what went wrong.** Project-specific alert title rules are in `TERMS.md`.
- **Request and response logs are terse:** `[12] -> GET /stations, 0 bytes` and `[12] <- 200 OK, 4.2 KB, 183 ms`.

## Commit messages

- Short subject, Title Case, present tense, and describes the change: “Fixes rate limiter burst”, “Adds observation buckets”, “Removes unused code”, and “Tries to fix the build server”.
- Informal is fine: “Scan button weirdness” is a real subject line someone wrote.
- No colons with a clever tagline (“Match the wire: live-verified stats...”).
- Details, dates, and links go in the body, if they’re needed at all.
- If an assistant helped, end the message with the trailer `Assisted-by: AI (<model>)`, after a blank line. Name the model the way the tool reports it, not a provider slug or a value copied from this file. No `Co-Authored-By` trailer and no “Generated with” line, whichever agent wrote the commit.

---

## Before and after

The “before” is the generated voice; the “after” is what we want.

**A cache constant**

```swift
// Before
/// How long one fetched forecast answers a second caller for the same
/// place without repeating the request. One screen commonly wants both
/// the hours and the days, which are the same payload's two halves; a
/// minute covers that without making the forecast stale.
private static let forecastShareWindow: TimeInterval = 60

// After
// A screen usually wants both the hourly and daily forecast, and they come
// back in the same response. Hang on to it for a minute so we don't ask twice.
private static let forecastCacheDuration: TimeInterval = 60 // 1 minute
```

**Latest observation**

```swift
// Before
/// The endpoint answers with its recent rows; the newest one that maps is
/// returned, so a failed sensor on the last row reads as the last good
/// reading rather than as no data at all.

// After
/// The station's most recent observation.
///
/// The API sends back a few recent rows. If the newest one is bad (a sensor
/// failed, say), we use the one before it instead of returning nothing.
```

**A rule written as an aphorism**

```swift
// Before
/// A row without a timestamp or temperature is discarded (`nil`) — a
/// failed sensor must read as a gap, never a zero.

// After
/// A row without a timestamp or temperature returns `nil`, so a failed
/// sensor is a gap and not a zero.
```

**Why something isn’t private**

```swift
// Before
/// Exposed so tests can hand this a fake fetcher without a network
/// dependency, the same seam `EnergyRepository.init(fetcher:
/// storage:settings:)` offers for Tesla.

// After
// So tests can pass a fake fetcher
```

---

## Checklist before you hand back a change

1. Run `Scripts/check-voice.sh --diff`. It looks for the words above, plan IDs, dates, and British spellings. Rewrite what it finds unless it’s a false hit (“own” in a normal sentence). A couple of em dashes in a file is fine; a pile of them isn’t.
2. Check the punctuation: Oxford commas in lists of three or more, smart quotes in prose, and no Unicode escapes for printable characters.
3. Read each new comment out loud. If it sounds like documentation from a standards body, make it plainer.
4. For each new name, ask: would you say this out loud to another developer? Is it the same word the rest of the app uses for that thing?
5. Is anything uncertain? Say so in a comment instead of hiding it.
