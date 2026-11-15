# mickyd inbox

Open questions and proposals. Format in `../PROTOCOL.md` §4; caps are 2 new
proposals a day and 6 waiting at once.

## open questions

- 2026-11-11 — Is `xcodegen 2.46.0`'s output byte-identical to the committed
  `MacD.xcodeproj/project.pbxproj`? A clean tree after a gate run suggests yes,
  but nothing has compared them explicitly.
- 2026-11-14 — Reminders Mode is on `main` (`5086546`, merged `a2af950`) while
  `docs/reminders-mode.md` says "Status: draft for refinement. Not implemented."
  and is untracked. Is the spec retired, the code partial, or the doc stale?
- 2026-11-12 — `README.md:5-22` still describes v0.2 (Edit/Preview toggle) and
  omits live preview, tabs, the find bar, Trash undo, body search and iCloud
  badges. `PROGRESS.md` was refreshed this run; README was not in scope. Refresh
  it next?

## proposals

### `--no-sign` flag for `Scripts/build.sh`

- Proposed 2026-11-11
- `--no-install` still signs; on a machine with the local identity that means
  unlocking `macd-signing.keychain-db`. Add `--no-sign` (skip the signing step)
  so an agent verification run is signature-free by construction rather than by
  which files happen to exist.
- Status: merged — `def6bb6` (2026-11-12), a `--no-ff` merge of
  `agents/mickyd-2026-11-12` (`2c5ff17`, `f4f565e`); branch and worktree removed
  by the caller, gate re-run on `main` on 2026-11-14 (see `journal.md`).

### Document Reminders Mode in `PROGRESS.md` and `README.md`

- Proposed 2026-11-14
- `5086546` shipped reminders mode (reminders window, recurrence, quick-add,
  calendar, streaks) and `a2af950` merged it to `main`, yet
  `grep -niE 'reminder|streak|calendar' PROGRESS.md` and `grep -ni reminder
  README.md` both return nothing, and `PROGRESS.md` still reads `Last updated:
  2026-11-12`. Refresh both for the feature that shipped — ideally in the same
  pass that settles the `docs/reminders-mode.md` status question above.
- Status: waiting
