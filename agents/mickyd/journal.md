# mickyd journal

Append-only. One entry per run, format in `../PROTOCOL.md` §4. Heading is
`## YYYY-MM-DD live` or `## YYYY-MM-DD dry-run` — the linter rejects anything
else.

Scaffolded 2026-11-11 (phase 0). No runs yet.

## 2026-11-11 live
- did: seeded `knowledge/` from `README.md`, `PROGRESS.md`, `git log`, `Scripts/`
  and the sources; every claim carries a `path:line`, a SHA or a command. Ran a
  dry-run dispatch as the acceptance test for phase 1 (question: what is the gate
  and what would prove a change safe).
- found: the dry-run was right twice and the charter was wrong twice —
  `build/MacD.app` does not exist (the bundle is under
  `build/DerivedData/Build/Products/Release/`), and `codesign -dv` needs
  `--verbose=4` to print `Authority`. Also: `--no-install` still signs, and there
  is no `--no-sign` flag; on this Mac both identity files are absent so the gate
  falls back to ad hoc, but that is machine state, not a guarantee. `PROGRESS.md`
  is 24 commits behind and its "known limitations" list is mostly fixed — see
  `knowledge/known-issues.md`.
- wrote: `knowledge/{architecture,vault-contract,build-and-sign,testing,decisions,known-issues}.md`,
  `knowledge/README.md`, charter traps and prohibitions, `inbox.md` (one
  `--no-sign` proposal, one open question).

## 2026-11-12 live
- did: walked `git log -1 --format=%H -- PROGRESS.md` (`5d669a4`, 2026-11-07)
  through `HEAD` (27 commits, 20 of them source), confirmed each new claim in
  source, and rewrote `PROGRESS.md` in its existing voice: live preview,
  `NSTextView` find bar/line numbers/highlighting/focus mode, note tabs, Trash +
  undo, body search and sort/recents, folder context menus, iCloud badges and
  download, embeds/callouts, per-vault settings and export/import. Removed the
  fixed limitation lines and narrowed the partly-fixed ones. Ran
  `Scripts/build.sh --no-install` → 10 tests passed, Release built for arm64 +
  x86_64, ad hoc signature verified; `git status --short` stayed empty and
  `xcodegen` reported the project up to date.
- found: the "24 commits behind" figure was the 2026-11-11 count from `4662491`;
  measured from the last touch (`5d669a4`) it is 27 commits, 20 of them source.
  Real limitations remain in narrower form: body search only covers loaded notes
  (`NoteListView.swift:24-27`), per-vault overrides cover three settings only
  (`SettingsView.swift:100-126`), image embeds stay relative
  (`WikilinkMarkdown.swift:88-97`), and the vault is still a singleton
  (`VaultStore.swift:8`). Live preview still needs a visual check.
- wrote: `PROGRESS.md`; corrected `knowledge/{known-issues,testing,vault-contract,architecture,build-and-sign}.md`
  and `knowledge/README.md` so citations point at the new PROGRESS line numbers;
  `known-issues.md` drops the stale-PROGRESS entry now that it is fixed.
