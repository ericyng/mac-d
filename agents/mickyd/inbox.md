# mickyd inbox

Open questions and proposals. Format in `../PROTOCOL.md` §4; caps are 2 new
proposals a day and 6 waiting at once.

## open questions

- 2026-11-11 — Is `xcodegen 2.46.0`'s output byte-identical to the committed
  `MacD.xcodeproj/project.pbxproj`? A clean tree after a gate run suggests yes,
  but nothing has compared them explicitly.
- 2026-11-12 — `README.md:5-22` still describes v0.2 (Edit/Preview toggle) and
  omits live preview, tabs, the find bar, Trash undo, body search and iCloud
  badges. `PROGRESS.md` was refreshed this run; README was not in scope. Refresh
  it next?

## proposals

### `--no-sign` flag for `Scripts/build.sh`

- Proposed 2026-11-11
- `--no-install` still signs; on a machine with the local identity that means
  unlocking `macd-signing.keychain-db`. Add `--no-sign` (skip
  `Scripts/build.sh:141-169`) so an agent verification run is signature-free by
  construction rather than by which files happen to exist.
- Status: awaiting Eric — branch `agents/mickyd-2026-11-12`, commits `2c5ff17`, `f4f565e`
