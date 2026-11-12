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
