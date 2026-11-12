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

## 2026-11-11 — `mac-d` has no remote, and the agent does not add one

Why: `git -C ~/OpenCode/mac-d remote` is empty on 2026-11-11. The repo is local by
choice; a remote changes who can see the vault-contract knowledge and the signing
notes.

Rules out: `git push`, `git remote add`, and any "publish for backup" proposal.
If a remote is ever wanted, Eric adds it and the charter changes.
