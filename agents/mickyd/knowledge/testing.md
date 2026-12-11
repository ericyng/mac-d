# Testing

What `MacDTests/` covers, what it does not, and what "green" is worth.

## The target exists

`MacDTests` is a real unit-test target in `project.yml:36-47`, wired into the
`MacD` scheme as a test target (`project.yml:33-35`). `PROGRESS.md` now says so
too (refreshed 2026-11-12).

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
(`Scripts/build.sh:111-130`), then builds the requested configuration
(`:133-159`), signs — or, under `--no-sign`, confirms nothing sealed the bundle
(`:162-192`) — and verifies the bundle (`:195-229`). So green means:

- compiles with no errors in Debug (tests) and in the built configuration;
- those ten tests pass;
- the produced bundle has the right id, executable and version, and either a
  verifying signature or (with `--no-sign`) no seal at all.

It does **not** prove:

- no UI regressions — there are no UI or snapshot tests;
- no warnings. Warnings are printed (`Scripts/build.sh:155`) but never fail the
  build. A green run is not a warning-free run.
- anything about the vault contract beyond the six unit tests above — the
  watcher, scanner, iCloud skipping and live preview have no tests.

## Running the gate as an agent

```bash
Scripts/build.sh --no-install --no-sign   # tests + Release build, no install, no launch, unsealed
Scripts/check.sh                          # does not exist in this repo
```

- Always pass `--no-install`; the default installs to /Applications and launches
  (`Scripts/build.sh:30-33,272-280`).
- `--no-install` exits before install and launch (`Scripts/build.sh:232-236`), so
  "no launch" comes from that early exit, not from `--no-launch` — `--no-launch`
  only affects the path after an install actually happens.
- `--no-sign` (`Scripts/build.sh:48`) skips the signing step, so the run cannot
  reach a keychain at all; it refuses to combine with install (`:68-72`) and
  asserts the seal is absent (`:196-202`). Without it the gate signs: on this Mac
  no local identity exists, so it falls back to ad hoc and touches no keychain;
  see `build-and-sign.md`.
- The test step starts the app binary as the test host: `TEST_HOST` is
  `MacD.app/Contents/MacOS/MacD` (`project.yml:47-48`). That is the host process,
  not an app launch into the session, and MacD taps no input.
- `--no-tests` exists (`Scripts/build.sh:45`) but a run without tests is **not** a
  green gate. Do not use it to make a run pass.
- The gate regenerates the committed `MacD.xcodeproj` via `xcodegen`
  (`Scripts/build.sh:102-108`) and writes `build/DerivedData` (gitignored,
  `.gitignore:5-6`). Expect a possibly dirty tree from the pbxproj.

## Recorded results

- 2026-11-14 (`main` at `a2af950`): `Scripts/build.sh --no-install --no-sign`
  twice in a row → both exit 0, 10 tests passed, Release build for arm64 +
  x86_64, `signature   unsigned (linker adhoc only)`, `Contents/_CodeSignature`
  absent after each. The second run printed `discarded the previous build`,
  which is how the flag keeps the result independent of an earlier signed build.
- 2026-11-12: `Scripts/build.sh --no-install` → 10 tests passed, Release build
  for arm64 + x86_64, ad hoc signature verified. No local identity on this Mac.
- 2026-11-07: Debug build succeeds with no Swift warnings; settings harness,
  tag indexing (2,000 notes, 13 tags, ~15 ms) and wikilink tests pass —
  `PROGRESS.md:123-136`. The first two were external harnesses, not repo tests.
- The 10-test count matches the run above; `Scripts/build.sh:111-113` prints it.
