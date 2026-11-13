# Build and sign

`Scripts/build.sh` is the gate. It has defaults that are wrong for an agent, so
read this before running it.

## Defaults, and the flag that turns each off

| default | where | turn it off with |
| --- | --- | --- |
| `CONFIG=Release` | `Scripts/build.sh:27` | `--debug` (`:41`) |
| `RUN_TESTS=1` | `Scripts/build.sh:28` | `--no-tests` (`:43`) |
| `INSTALL=1` | `Scripts/build.sh:29` | `--no-install` (`:44`) |
| `LAUNCH=1` | `Scripts/build.sh:30` | `--no-launch` (`:45`) |
| `DEST="/Applications"` | `Scripts/build.sh:31` | `--dest DIR` (`:46`) |
| no explicit identity | `Scripts/build.sh:32` | `--sign IDENTITY` (`:47`), or `SIGN_IDENTITY=` env |
| signing on | `Scripts/build.sh:141-169` | `--no-sign` (`:48,155` on branch `agents/mickyd-2026-11-12`, awaiting merge) |

Without flags, `Scripts/build.sh` **tests, builds Release, signs, installs to
/Applications and launches** (`Scripts/build.sh:5`, `README.md:75`). For an agent
run, use `--no-install`; that exits before install and launch at
`Scripts/build.sh:194-198`.

## What the gate actually does

1. Preflight: requires `xcodebuild`; `xcodegen` is optional but warned about —
   `Scripts/build.sh:79-85`.
2. `xcodegen generate` when available — `Scripts/build.sh:90-91`. **This rewrites
   the committed `MacD.xcodeproj/project.pbxproj`** (`README.md:90`,
   `PROGRESS.md:239-240`), so a clean run can still dirty the tree. Say so; do
   not revert it silently.
3. Tests in Debug with `-derivedDataPath build/DerivedData` —
   `Scripts/build.sh:98-117`. It greps the log for the "All tests" line and
   counts `Test Case … passed`, so the printed count is real.
4. Build the chosen configuration — `Scripts/build.sh:118-138`.
5. Sign — `Scripts/build.sh:141-169`.
6. Verify the bundle — `Scripts/build.sh:172-191`.
7. Install — `Scripts/build.sh:200-232`; quits a running copy first, `ditto` to
   `$DEST/MacD.app`, then `lsregister` (`:206-224`).
8. Launch unless `--no-launch` — `Scripts/build.sh:235-242`.

`build/` is gitignored (`.gitignore:5-6`), so build output never belongs in a commit.

## Signing, in preference order

1. **Explicit identity**: `--sign IDENTITY` or `SIGN_IDENTITY` env →
   `CODE_SIGN_IDENTITY` etc. — `Scripts/build.sh:66-68,142-143`.
2. **Local keychain identity**, `MacD Local Signing` (overridable with
   `MACD_IDENTITY_NAME`) in `~/Library/Keychains/macd-signing.keychain-db`, with
   its password at `~/Library/Application Support/MacD/signing/keychain-password`
   — `Scripts/build.sh:70-75,144-153`.
3. **Ad hoc fallback** with a designated requirement of
   `identifier "com.ericng.macd"` — `Scripts/build.sh:154-169`. This is
   identifier-only: any bundle with that id matches the requirement (the script
   says so at `:168`).

**Signing is unconditional on `main`.** The committed script has no `--no-sign`
flag (checked 2026-11-12), so `--no-install` still runs the signing step. Which
path it takes depends on machine state, not flags:

- On this Mac both identity files are **absent** (checked 2026-11-11 and again
  2026-11-12), so the gate falls back to ad hoc and touches no keychain.
- On a machine where both exist, the gate runs `security unlock-keychain` and
  signs with `MacD Local Signing` (`Scripts/build.sh:144-153`). That is the gate's
  documented step and is allowed for an agent run: it creates nothing, replaces
  nothing, and changes no TCC state.

A `--no-sign` flag exists on branch `agents/mickyd-2026-11-12` (commit
`2c5ff17`, awaiting Eric): it skips the signing step, builds with
`CODE_SIGNING_ALLOWED=NO` so Xcode does not ad hoc sign in its place, refuses to
combine with install, asserts the bundle was never sealed, and reports
`signing skipped (--no-sign)`. Until it is merged, `main` has no flag — do not
improvise one.

## What "unsigned" means on arm64

`--no-sign` cannot make the Mach-O signature-free: the linker stamps every arm64
binary with a minimal ad hoc stub, so `codesign -dv --verbose=4` still exits 0
and prints `Signature=adhoc` with `flags=0x20002(adhoc,linker-signed)`
(measured 2026-11-12 on `agents/mickyd-2026-11-12`).

What the flag guarantees is that no codesign seal exists:

- `Contents/_CodeSignature` is absent — a codesign-signed bundle always has it.
- `codesign --verify --deep --strict` fails: *code object is not signed at all*.
- `Sealed Resources=none` and `Internal requirements=none`, so there is no
  designated requirement for a TCC grant to attach to.

That also means the built app cannot be launched on arm64, which is why
`build.sh` refuses `--no-sign` together with install.

Why the local identity matters: a plain ad hoc signature pins the exact binary,
so every rebuild looks like a new app to TCC and grants are dropped; the local
identity's designated requirement stays tied to bundle id + key, so TCC grants
survive rebuilds — `Scripts/build.sh:70-73,155-158`, `README.md:79-85`.

**An agent never creates or uses a signing identity.** That is the human path:

```
Scripts/create-signing-identity.sh          # first time, 10-year self-signed cert
```

- Identity name `MacD Local Signing`, keychain `~/Library/Keychains/macd-signing.keychain-db`,
  password file in Application Support (mode 600); private key never leaves the
  keychain — `Scripts/create-signing-identity.sh:20-25,29-32,89-91`.
- Certificate is 3650 days / 10 years — `Scripts/create-signing-identity.sh:78,106`.
- Keychain auto-locks after 21600 s — `Scripts/create-signing-identity.sh:90`.
- Full runbook: `~/OpenCode/signing.md` (16 KB, updated 2026-11-09).

## Verifying a built bundle without installing

```bash
Scripts/build.sh --no-install
codesign --verify --deep --strict build/DerivedData/Build/Products/Release/MacD.app
codesign -dv --verbose=4 build/DerivedData/Build/Products/Release/MacD.app
plutil -p build/DerivedData/Build/Products/Release/MacD.app/Contents/Info.plist
```

For a signature-free check, `Scripts/build.sh --no-install --no-sign` (branch
`agents/mickyd-2026-11-12`, awaiting merge) builds without signing, and
`codesign --verify` then fails by design — see "What unsigned means on arm64".

The app lands at `$DERIVED/Build/Products/$CONFIG/MacD.app`
(`Scripts/build.sh:136`), i.e. under `build/DerivedData/`, **not**
`build/MacD.app` — that path does not exist (`ls -d build/MacD.app` → *No such
file or directory*, 2026-11-11).

- `--verbose=4` is required: plain `codesign -dv` stops printing `Authority` on
  recent macOS, which made a certificate-signed build look ad hoc —
  `Scripts/build.sh:182-186`.
- The verify step also checks bundle id, executable presence, version, signature
  and arch — `Scripts/build.sh:173-191`.

## Entitlements

`MacD/MacD.entitlements` is an **empty dict** as of 2026-11-11 — no sandbox, no
TCC-specific entitlement. The hardened runtime is set by build setting
(`ENABLE_HARDENED_RUNTIME: YES`, `project.yml:32`) and by the `--options runtime`
flag at signing (`Scripts/build.sh:150,164`). Security-scoped bookmarks therefore
work without a sandbox entitlement; see `vault-contract.md`.

## Entitlement trap for future sessions

Because the app is unsandboxed, "security-scoped bookmark" is doing less work than
it would in a sandboxed app — `startAccessingSecurityScopedResource` is called
(`VaultStore.swift:168`) but access would often work regardless. Do not infer
from a passing dev run that bookmark handling is correct for a sandboxed
distribution.

## Building in Xcode instead

```
xcodegen generate
xcodebuild -project MacD.xcodeproj -scheme MacD -configuration Debug \
  -destination 'platform=macOS' build
```

— `README.md:87-92`, `PROGRESS.md:207-226`.
