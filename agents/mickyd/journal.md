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

## 2026-11-12 live
- did: T3 for the approved `--no-sign` proposal. Worktree
  `~/OpenCode/.agents/mickyd-2026-11-12`, branch `agents/mickyd-2026-11-12` from
  `51412b5`. In `Scripts/build.sh`: `SIGN=1` default, `--no-sign` in the usage
  block and parser, a guard refusing `--no-sign` with install, the build given
  `CODE_SIGNING_ALLOWED=NO`, the signing step reported as
  `signing skipped (--no-sign)`, the verify step asserting `Contents/_CodeSignature`
  is absent, and the signature line reporting `unsigned (linker adhoc only)`.
  One README example plus a sentence. Gate in the worktree:
  `Scripts/build.sh --no-install --no-sign` → 10 tests passed, Release built
  (x86_64 + arm64), `codesign --verify` fails *code object is not signed at all*;
  the same gate without the flag (`--no-install`) → ad hoc re-sign, verify
  passes, no keychain touched (`ls -l` on both identity files: absent).
  `project.pbxproj` stayed clean. Commit `2c5ff17` on the branch; not merged.
- found: `codesign -dv` does **not** fail on an unsigned bundle. The arm64 linker
  stamps a minimal ad hoc stub (`flags=0x20002(adhoc,linker-signed)`,
  `Sealed Resources=none`, `Info.plist=not bound`), so the proposed proof — a
  failing `codesign -dv` — never happens; the real test is the absent seal
  (`Contents/_CodeSignature`, `codesign --verify`). Also: Xcode ad hoc signs the
  product during `xcodebuild build`, so skipping the signing step alone would
  have left a signed bundle and made the flag a no-op; `CODE_SIGNING_ALLOWED=NO`
  is what makes it signature-free. `decisions.md` needs a follow-up entry when
  the branch merges, qualifying the 2026-11-11 "the gate may sign" decision.
- wrote: `knowledge/build-and-sign.md` (flag row, branch state, "What unsigned
  means on arm64"), charter trap, `inbox.md` proposal status.

## 2026-11-12 live
- did: follow-up on branch `agents/mickyd-2026-11-12` after Eric's independent
  run failed. Cause: the `--no-sign` assertion tripped on
  `Contents/_CodeSignature/CodeResources` dated 16:58 from the earlier signed
  run — xcodebuild reused the incremental product and, with signing disabled,
  never removed the stale seal. Fixed at the cause rather than deleting the seal:
  with `SIGN=0` the script now removes the existing `$BUILT_APP` before building
  and reports `discarded the previous build (it may carry a signature)`, so the
  app is genuinely rebuilt by an unsigned invocation (a stale seal would also
  leave a certificate-signed executable behind on a machine with an identity).
  The assertion stays strict: `Contents/_CodeSignature` must be absent, never a
  warning. Commit `f4f565e` on the branch, not merged. Four-run proof in one
  tree: signed → `--no-sign` (seal absent, `codesign --verify` fails *code
  object is not signed at all*) → `--no-sign` again (exit 0, idempotent) →
  signed (`codesign --verify` exit 0).
- found: `--no-sign` must not trust `$DERIVED`. xcodebuild treats the existing
  .app as up to date, and a disabled-signing build leaves whatever seal and
  embedded signature were already there — so the first report's green run was an
  artefact of run order (that tree's `--no-sign` run happened before the ad hoc
  one). `knowledge/build-and-sign.md` says only that the flag "asserts the
  bundle was never sealed"; it needs the rebuild-from-scratch and idempotence
  detail on the next main run (this follow-up was scoped to journal and inbox).
- wrote: this entry and the `inbox.md` proposal status; branch commit `f4f565e`.
