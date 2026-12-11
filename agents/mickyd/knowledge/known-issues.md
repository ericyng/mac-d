# Known issues

Live problems and stale claims. Each entry says what is wrong, where, and how you
know. When one is fixed, delete it here and put the fix in `decisions.md` or
`journal.md`.

## Live preview is a known-fragile area

Six commits on 2026-11-11 alone, five of them fixes in the same file:

- `6d1c196` add live preview mode (`AppSettings`, `EditorView`,
  `MarkdownTextEditor` +196/−51)
- `9929f9b` render like reading, edit the active line as source
- `883c75a` cursor-aware markers and task toggles
- `ab10e17` live-render bullets and numbered lists
- `710ff85` fix ordered and mixed list rendering (−92/+…)
- `eb60352` fix marker-hiding layout for rendered lists (1 line)

Treat any change here as needing a visual check, not just a green gate: the tests
do not render the preview (`testing.md`). `PROGRESS.md:144-146` now says the same.

## Gate can dirty the working tree

`Scripts/build.sh:102-108` runs `xcodegen generate`, which rewrites the **committed**
`MacD.xcodeproj/project.pbxproj` (`PROGRESS.md:240-241`). A verification run on a
clean checkout can therefore leave `git status` non-empty with no source change.
Do not revert it silently and do not assume someone edited the project.

## Warnings never fail the gate

`Scripts/build.sh:155` prints up to 5 warnings and moves on. "Build succeeded" is
not "no warnings". The one-off "no Swift warnings" claim was removed from
`PROGRESS.md` on 2026-11-12; nothing enforces it.

## Perf tests cannot fail

The four `testInstrument*` tests assert only non-empty output
(`MacDTests.swift:82-130`). They exist to print `[perf-test][…]` timings. A
regression in parse, preprocess or highlighting cost will pass the gate.

## Pre-existing warning on very large vaults

The `reentrant NSTableView delegate` warning on very large vaults is pre-existing,
reproduced on the 0.2 baseline — `PROGRESS.md:249-251`. Not a regression you
introduced.

## Live preview: active-line marker behaviour

Markers are revealed on the active line and hidden elsewhere —
`MarkdownTextEditor.swift:355,364`, commit `eb60352`. Expected, not a bug: a
rendered list that shows its source markers is the behaviour when the cursor is on
that line.
