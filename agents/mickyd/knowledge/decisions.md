# Decisions

Append-only. Each entry: date, the decision, why, and what it rules out. Never
edit an older entry — add a new one.

## 2026-11-11 — the agent's gate is `build.sh --no-install`, never a bare `build.sh`

Why: the default installs to `/Applications` and launches the app
(`Scripts/build.sh:29-31`). An agent run must not replace the copy Eric is using
or start a second one. `--no-install` exits before both
(`Scripts/build.sh:194-198`).

Rules out: running `build.sh` with no flags, and any use of `--dest` as a
workaround (it still installs, just elsewhere).

## 2026-11-11 — the agent never touches a signing identity

Why: `Scripts/create-signing-identity.sh` writes a 10-year self-signed cert into a
dedicated keychain (`Scripts/create-signing-identity.sh:78,89-91,106`). That is a
human decision about this machine's trust state, not a build step. `build.sh`
already falls back to ad hoc (`Scripts/build.sh:154-169`), so a verification run
needs no identity at all.

Rules out: `--sign`, `SIGN_IDENTITY=`, `security unlock-keychain`, and
`create-signing-identity.sh` from an agent run.

## 2026-11-11 — the gate may sign, but nothing may create an identity

Qualifies the earlier 2026-11-11 entry: that entry says a verification run "needs
no identity at all". The stronger statement is: it needs no identity *supplied by
the agent*, and on a machine with the local identity the script will use it unless
told otherwise.

Why: `--no-install` still runs the signing step and there is no `--no-sign` flag
(`Scripts/build.sh:141-169`). On this Mac both identity files are absent, so the
gate falls back to ad hoc and touches no keychain; on a machine where they exist
the script unlocks `macd-signing.keychain-db` and signs with `MacD Local Signing`
(`Scripts/build.sh:144-153`). That is the gate's documented behaviour, it creates
and replaces nothing, and it changes no TCC state — so an agent run may let it
happen.

Rules out: `--sign`, `SIGN_IDENTITY=`, `create-signing-identity.sh`, manual
`security lock-keychain`/`unlock-keychain`, and `tccutil`. Also rules out adding
a home-made `--no-sign` to the script: that is a proposal
(`agents/mickyd/inbox.md`), not an improvisation.

## 2026-11-11 — the hosted test run is not an "app launch"

Why: `MacDTests` is hosted, so `xcodebuild test` starts
`MacD.app/Contents/MacOS/MacD` (`project.yml:47-48`). The prohibition on launching
the app exists to keep a second copy out of Eric's session; a test-host process
that exits when the suite ends is not that.

Rules out: reading the prohibition so strictly that the gate becomes impossible
to run — which would make T1 verification meaningless.

## 2026-11-11 — `mac-d` has no remote, and the agent does not add one

Why: `git -C ~/OpenCode/mac-d remote` is empty on 2026-11-11. The repo is local by
choice; a remote changes who can see the vault-contract knowledge and the signing
notes.

Rules out: `git push`, `git remote add`, and any "publish for backup" proposal.
If a remote is ever wanted, Eric adds it and the charter changes.

## 2026-11-14 — `--no-sign` is merged, so agent verification runs use it

Qualifies the 2026-11-11 entry "the gate may sign, but nothing may create an
identity". Its last line ruled out adding a home-made `--no-sign`; that flag is
now committed code on `main` (`def6bb6`, 2026-11-12, `Scripts/build.sh:48`), and
the proposal in `inbox.md` is closed as merged.

Why: `--no-install` alone still signs, and on a machine that holds the local
identity that means unlocking a keychain for a run whose only question is "does
it still build and test". `--no-sign` skips the step (`Scripts/build.sh:163-164`),
keeps Xcode from ad hoc signing in its place (`:75-78`), and asserts the seal is
absent (`:196-202`), so the property is enforced rather than hoped for.

Rules out: writing a local flag or patching the script to dodge signing (now
unnecessary), and reading a `codesign --verify` failure under `--no-sign` as a
gate failure — it is the expected result. Unchanged: creating, importing or
replacing an identity, `--sign`, and running `security` by hand stay prohibited,
and the gate's own signing step is still allowed when the run is about the
signed product.

Citations in older entries above point at `Scripts/build.sh` as it was on
2026-11-11; the script has been renumbered since (the current numbers are in
`build-and-sign.md`). Those entries are history and are not rewritten.
