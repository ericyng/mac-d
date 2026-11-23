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

## 2026-11-14 live
- did: post-merge run for `--no-sign`, which `main` has carried since `def6bb6`
  (2026-11-12); the branch and its worktree are gone, removed by the caller, and
  `main` has moved on to `a2af950`. Ran the gate twice on `main`:
  `Scripts/build.sh --no-install --no-sign` → exit 0, `10 tests passed`, Release
  built, `signing skipped (--no-sign)`, `signature   unsigned (linker adhoc
  only)`; the second run was identical and printed `discarded the previous build
  (it may carry a signature)`. After each, `Contents/_CodeSignature` was absent,
  `codesign --verify --deep --strict` exited 1 *code object is not signed at
  all*, and `codesign -dv --verbose=4` printed `flags=0x20002(adhoc,
  linker-signed)`, `Sealed Resources=none`, `Internal requirements=none`. Ran
  inline by the caller session because the subagent dispatch was rejected before
  it started ("Free usage limit reached"), so this gate output is the caller's
  run, not a dispatched agent's.
- found: the flag is idempotent on a tree with build history because it deletes
  `$BUILT_APP` before building (`Scripts/build.sh:135-142`) — "unsigned" is a
  property of the invocation, not of what `$DERIVED` happens to hold. Also:
  later commits renumbered `build.sh` (CONFIG 27→28, every flag one line down,
  `--sign` 47→50), so every citation in `build-and-sign.md`, `testing.md`,
  `known-issues.md` and the charter was remapped and read back against the file;
  the ones in `decisions.md` are history and were left alone. And: reminders mode
  (`5086546`, merged `a2af950`) is on `main` with no `PROGRESS.md` or
  `README.md` mention — proposed, not fixed here.
- wrote: `knowledge/build-and-sign.md` (flag row, gate step numbers, merged
  status, new "rebuilds from scratch, so it is idempotent" section, arm64
  measurement re-dated, verification recipe), `knowledge/testing.md` (gate steps,
  `--no-sign` in the agent recipe, the 2026-11-14 recorded result),
  `knowledge/decisions.md` (2026-11-14 entry qualifying "the gate may sign"),
  `knowledge/known-issues.md` and `knowledge/architecture.md` and
  `knowledge/vault-contract.md` (citation remap after the `PROGRESS.md` line
  insert), `charter.md` (T1 recipe, the `--no-sign` trap, renumbered citations),
  `inbox.md` (proposal merged, one new proposal, one new open question), and
  `PROGRESS.md` (the `--no-sign` command line, which shifted its own later
  citations by one).

## 2026-11-23 live
- did: caller-side T2 cleanup on `main`. Only `ce0683c` (2026-11-16, phase-4
  charter promotion) had landed since the last entry. Ran the gate on the
  current `main`: `Scripts/build.sh --no-install --no-sign` → exit 0, **10 tests
  passed**, Release built, `signing skipped (--no-sign)`, `signature unsigned
  (linker adhoc only)`, x86_64 arm64, install skipped. This is the gate the
  2026-11-16 plan said nobody had run on `ab098b6` (v1.3), so that gap is now
  closed. Widened the standing Reminders Mode proposal to cover v1.3 and carried
  the documentation questions into `inbox.md`.
- found: the 2026-11-14 entry recorded `main` at `a2af950`, but `ab098b6` (v1.3)
  had merged six minutes before those commits — a correction belongs in a new
  entry, not an edit of history. `docs/reminders-mode.md` is still untracked and
  reads "Status: draft … Not implemented" while reminders and v1.3 have shipped;
  `README.md:4` still says "Features (v0.2)" and `PROGRESS.md` still reads "Last
  updated: 2026-11-12". None of that is an agent write without Eric's go-ahead.
- wrote: `agents/mickyd/{journal,inbox}.md`. No `PROGRESS.md`, `README.md` or
  `docs/` change: the documentation work remains the standing proposal, awaiting
  Eric.
