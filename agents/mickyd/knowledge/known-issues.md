# Known issues

Live problems and stale claims. Each entry says what is wrong, where, and how you
know. When one is fixed, delete it here and put the fix in `decisions.md` or
`journal.md`.

## Stale documentation — `PROGRESS.md` is 24 commits behind

`PROGRESS.md:6` says `Last updated: 2026-11-07`, and its commit list stops at
`4662491` (`PROGRESS.md:87`). `git log --oneline 4662491..HEAD | wc -l` → 24 on
2026-11-11, including live preview, note tabs, find bar, Trash deletion, body
search, iCloud badges, settings import/export and a test target.

Consequences — do **not** quote these as current:

| `PROGRESS.md` line | claim | reality |
| --- | --- | --- |
| `:112` | "No Xcode test target yet; verification harnesses live outside the repo" | `MacDTests` target exists (`project.yml:36-47`) |
| `:106` | "Delete is a permanent `FileManager.removeItem` (no Trash, no undo)" | moved to Trash with undo, commit `c333693` |
| `:108` | "No in-editor find/replace or syntax highlighting" | find bar, line numbers and highlighting, commit `4d55e19` |
| `:107` | "Search matches titles only" | body search + sort/recent modes, commit `0080c5a` |
| `:109` | "One vault at a time; no tabs or multiple windows" | note tabs with per-window state, commit `0607a46` |
| `:110` | "Menu bar 'Show MacD' … may not reopen one" | fixed, commit `3062ff7` |
| `:113` | "Settings are global … cannot be exported/imported" | export/import + per-vault overrides, commit `005cf48` |
| `:114` | "No attachment/embed handling" | embeds and callouts converted, commit `f00b110` |
| `:24-25` | "Edit/Preview segmented toggle. Editor is a plain `TextEditor`" | three modes and an `NSTextView` editor, commits `6d1c196`,`4d55e19` |

`PROGRESS.md` refresh is a phase 2 job; until then, cite `git log` for anything
after 2026-11-07.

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
do not render the preview (`testing.md`).

## Gate can dirty the working tree

`Scripts/build.sh:90-91` runs `xcodegen generate`, which rewrites the **committed**
`MacD.xcodeproj/project.pbxproj` (`PROGRESS.md:188-189`). A verification run on a
clean checkout can therefore leave `git status` non-empty with no source change.
Do not revert it silently and do not assume someone edited the project.

## Warnings never fail the gate

`Scripts/build.sh:133` prints up to 5 warnings and moves on. "Build succeeded" is
not "no warnings", despite `PROGRESS.md:91`.

## Perf tests cannot fail

The four `testInstrument*` tests assert only non-empty output
(`MacDTests.swift:82-130`). They exist to print `[perf-test][…]` timings. A
regression in parse, preprocess or highlighting cost will pass the gate.

## Pre-existing warning on very large vaults

The `reentrant NSTableView delegate` warning on very large vaults is pre-existing,
reproduced on the 0.2 baseline — `PROGRESS.md:190-191`. Not a regression you
introduced.

## Menu bar "Show MacD" (historical)

Was listed as "worth confirming" at `PROGRESS.md:110-111`; commit `3062ff7`
reopened the window. No live issue.

## Live preview: active-line marker behaviour

Markers are revealed on the active line and hidden elsewhere —
`MarkdownTextEditor.swift:355,364`, commit `eb60352`. Expected, not a bug: a
rendered list that shows its source markers is the behaviour when the cursor is on
that line.
