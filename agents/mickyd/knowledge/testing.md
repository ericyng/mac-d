# Testing

What `MacDTests/` covers, what it does not, and what "green" is worth.

## The target exists

`MacDTests` is a real unit-test target in `project.yml:36-47`, wired into the
`MacD` scheme as a test target (`project.yml:33-35`). `PROGRESS.md:112` still says
"no Xcode test target yet; verification harnesses live outside the repo" — that
is **out of date**; see `known-issues.md`.

One file, `MacDTests/MacDTests.swift`, 131 lines, 10 test methods
(`grep -c 'func test' MacDTests/MacDTests.swift` → 10 on 2026-11-11).

## What is asserted

| test | covers | source |
| --- | --- | --- |
| `testFrontmatterParsing` | two frontmatter entries parsed in order, body stripped | `MacDTests.swift:21-37` |
| `testFrontmatterParsingWithoutClosingDelimiterReturnsOriginal` | an unterminated `---` block is body, not frontmatter | `MacDTests.swift:39-44` |
| `testComputeTags` | frontmatter + inline tags merged, deduped, sorted; `a/b` tags kept | `MacDTests.swift:46-50` |
| `testWikilinkTargets` | `[[Page]]`, `[[Folder/Other\|Alias]]`, `[[Heading#h]]`; bare `[[#skip]]` is not a target | `MacDTests.swift:52-58` |
| `testWikilinkMarkdownPreprocess` | links rewritten to `macd-note://note?target=`, alias display text, inline code untouched | `MacDTests.swift:60-66` |
| `testWikilinkMarkdownSkipsFencedCode` | fenced code keeps `[[InsideFence]]` literally | `MacDTests.swift:68-78` |

## What is measured, not asserted

Four "instrumented performance" tests print timings and assert only that the
output is non-empty — `MacDTests.swift:80-130`:

- parse of a ~4,000-line synthetic note (`:82-90`)
- `WikilinkMarkdown.preprocess` on the same (`:92-100`)
- `MarkdownSyntaxHighlighter.apply` into a real `NSTextView` (`:102-115`)
- file read + parse, printing read and parse separately (`:117-130`)

They are **not** perf gates. A slow machine, or a regression, cannot fail them —
the assertion is `XCTAssertFalse(parsed.body.isEmpty)` (`MacDTests.swift:89`) and
friends. Read the printed `[perf-test][…]` lines; do not claim a perf result from
a green run.

## What a green gate proves

`Scripts/build.sh` runs `xcodebuild … test` in Debug and fails on a non-zero exit
(`Scripts/build.sh:98-110`), then builds the requested configuration
(`:118-138`), signs (`:141-169`) and verifies the bundle (`:172-191`). So green
means:

- compiles with no errors in Debug (tests) and in the built configuration;
- those ten tests pass;
- the produced bundle has the right id, executable, version and a verifying
  signature.

It does **not** prove:

- no UI regressions — there are no UI or snapshot tests;
- no warnings. Warnings are printed (`Scripts/build.sh:133`) but never fail the
  build. `PROGRESS.md:91` claims "no Swift warnings" as a one-off observation on
  2026-11-07, not an enforced property.
- anything about the vault contract beyond the six unit tests above — the
  watcher, scanner, iCloud skipping and live preview have no tests.

## Running the gate as an agent

```bash
Scripts/build.sh --no-install      # tests + Release build, no install, no launch
Scripts/check.sh                   # does not exist in this repo
```

- Always pass `--no-install`; the default installs to /Applications and launches
  (`Scripts/build.sh:29-31,235-242`).
- `--no-install` exits before install and launch (`Scripts/build.sh:194-198`), so
  "no launch" comes from that early exit, not from `--no-launch` — `--no-launch`
  only affects the path after an install actually happens.
- Signing still runs. On this Mac no local identity exists, so the gate falls back
  to ad hoc and touches no keychain; see `build-and-sign.md`.
- The test step starts the app binary as the test host: `TEST_HOST` is
  `MacD.app/Contents/MacOS/MacD` (`project.yml:47-48`). That is the host process,
  not an app launch into the session, and MacD taps no input.
- `--no-tests` exists (`Scripts/build.sh:43`) but a run without tests is **not** a
  green gate. Do not use it to make a run pass.
- The gate regenerates the committed `MacD.xcodeproj` via `xcodegen`
  (`Scripts/build.sh:90-91`) and writes `build/DerivedData` (gitignored,
  `.gitignore:5-6`). Expect a possibly dirty tree from the pbxproj.

## Recorded results

- 2026-11-07: Debug build succeeds with no Swift warnings; settings harness,
  tag indexing (2,000 notes, 13 tags, ~15 ms) and wikilink tests pass —
  `PROGRESS.md:89-98`.
- The 9-test count above is from reading the file, not from a run; a run prints
  the real count via `Scripts/build.sh:111-113`.
