# Build and sign

`Scripts/build.sh` is the gate. It has defaults that are wrong for an agent, so
read this before running it.

## Defaults, and the flag that turns each off

| default | where | turn it off with |
| --- | --- | --- |
| `CONFIG=Release` | `Scripts/build.sh:28` | `--debug` (`:43`) |
| `RUN_TESTS=1` | `Scripts/build.sh:29` | `--no-tests` (`:45`) |
| `INSTALL=1` | `Scripts/build.sh:30` | `--no-install` (`:46`) |
| `LAUNCH=1` | `Scripts/build.sh:31` | `--no-launch` (`:47`) |
| `DEST="/Applications"` | `Scripts/build.sh:33` | `--dest DIR` (`:49`) |
| no explicit identity | `Scripts/build.sh:34` | `--sign IDENTITY` (`:50`), or `SIGN_IDENTITY=` env (`:15`) |
| signing on | `Scripts/build.sh:32` | `--no-sign` (`:48`) |

Without flags, `Scripts/build.sh` **tests, builds Release, signs, installs to
/Applications and launches** (`Scripts/build.sh:5`, `README.md:75`). For an agent
run, use `--no-install --no-sign`. `--no-install` exits before install and launch
(`Scripts/build.sh:232-236`); `--no-sign` skips the signing step entirely
(`Scripts/build.sh:48,163-164`), so the run cannot unlock a keychain. The two
belong together: the script refuses `--no-sign` with install, because an
unsigned app cannot launch on arm64 (`Scripts/build.sh:68-72`).

## What the gate actually does

1. Preflight: requires `xcodebuild`; `xcodegen` is optional but warned about —
   `Scripts/build.sh:91-99`.
2. `xcodegen generate` when available — `Scripts/build.sh:102-108`. **This
   rewrites the committed `MacD.xcodeproj/project.pbxproj`**
   (`PROGRESS.md:240-241`), so a clean run can still dirty the tree. Say so; do
   not revert it silently.
3. Tests in Debug with `-derivedDataPath build/DerivedData` —
   `Scripts/build.sh:111-130`. It greps the log for the "All tests" line and
   counts `Test Case … passed`, so the printed count is real.
4. Build the chosen configuration — `Scripts/build.sh:133-159`. Under `--no-sign`
   it first deletes any existing product so the build cannot reuse a previously
   signed one — `Scripts/build.sh:135-142`.
5. Sign — `Scripts/build.sh:162-192`; `--no-sign` prints `signing skipped
   (--no-sign)` and does nothing else (`:163-164`).
6. Verify the bundle — `Scripts/build.sh:195-229`. With `--no-sign` the check is
   inverted: the seal must be **absent** (`:196-202`); otherwise `codesign
   --verify --deep --strict` must pass (`:204`).
7. Install — `Scripts/build.sh:238-263`; quits a running copy first, `ditto` to
   `$DEST/MacD.app`, then `lsregister` (`:244-262`).
8. Launch unless `--no-launch` — `Scripts/build.sh:273-280`.

`build/` is gitignored (`.gitignore:5-6`), so build output never belongs in a commit.

## Signing, in preference order

1. **Explicit identity**: `--sign IDENTITY` or `SIGN_IDENTITY` env →
   `CODE_SIGN_IDENTITY` etc. — `Scripts/build.sh:50,80,165-166`.
2. **Local keychain identity**, `MacD Local Signing` (overridable with
   `MACD_IDENTITY_NAME`) in `~/Library/Keychains/macd-signing.keychain-db`, with
   its password at `~/Library/Application Support/MacD/signing/keychain-password`
   — `Scripts/build.sh:86-88,167-176`.
3. **Ad hoc fallback** with a designated requirement of
   `identifier "com.ericng.macd"` — `Scripts/build.sh:177-191`. This is
   identifier-only: any bundle with that id matches the requirement (the script
   says so at `:191`).

**Signing is on by default, and `--no-sign` turns it off.** `SIGN=1` at
`Scripts/build.sh:32`, cleared by the flag at `:48`. Without the flag,
`--no-install` still runs the signing step; which path it takes depends on
machine state, not arguments:

- On this Mac both identity files are **absent** (checked 2026-11-11,
  2026-11-12 and again 2026-11-14), so the gate falls back to ad hoc and touches
  no keychain.
- On a machine where both exist, the gate runs `security unlock-keychain` and
  signs with `MacD Local Signing` (`Scripts/build.sh:167-176`). That is the gate's
  documented step and is allowed for an agent run: it creates nothing, replaces
  nothing, and changes no TCC state.

`--no-sign` (merged to `main` as `def6bb6`, 2026-11-12) skips that step
(`Scripts/build.sh:163-164`), builds with `CODE_SIGNING_ALLOWED=NO` so Xcode does
not ad hoc sign in its place (`:75-78`), refuses to combine with install
(`:68-72`), and asserts the bundle was never sealed (`:196-202`). Prefer
`--no-install --no-sign` for verification runs: it is signature-free by
construction rather than by which files happen to exist.

### `--no-sign` rebuilds from scratch, so it is idempotent

An incremental build reuses whatever product is in `$DERIVED`, and `xcodebuild`
with signing disabled will not remove a seal left by an earlier signed run. So
the flag deletes `$BUILT_APP` before building — `Scripts/build.sh:135-142`,
printed as `discarded the previous build (it may carry a signature)` — which
makes "unsigned" a property of this invocation rather than of the tree's
history.

Measured 2026-11-14 on `main` at `a2af950`: two consecutive
`Scripts/build.sh --no-install --no-sign` runs, both exit 0, both `10 tests
passed`, both `signature   unsigned (linker adhoc only)`; the second reported
`discarded the previous build`, and `Contents/_CodeSignature` was absent after
each. The first green run of the flag, on 2026-11-12, was an artefact of run
order: that tree had not been built signed yet.

## What "unsigned" means on arm64

`--no-sign` cannot make the Mach-O signature-free: the linker stamps every arm64
binary with a minimal ad hoc stub, so `codesign -dv --verbose=4` still exits 0
and prints `Signature=adhoc` with `flags=0x20002(adhoc,linker-signed)`
(measured 2026-11-14 on `main` at `a2af950`).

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
survive rebuilds — `Scripts/build.sh:83-88,177-191`, `README.md:80-86`.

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
Scripts/build.sh --no-install --no-sign        # agent run: tests + Release build, unsealed
codesign --verify --deep --strict build/DerivedData/Build/Products/Release/MacD.app   # fails by design
ls build/DerivedData/Build/Products/Release/MacD.app/Contents/_CodeSignature          # must not exist
codesign -dv --verbose=4 build/DerivedData/Build/Products/Release/MacD.app
plutil -p build/DerivedData/Build/Products/Release/MacD.app/Contents/Info.plist
```

`codesign --verify` failing (*code object is not signed at all*) is the expected
result of a `--no-sign` run, not a gate failure — the gate's own check is the
absent seal (`Scripts/build.sh:196-202`). See "What unsigned means on arm64".
When the local identity exists and the point of the run is that identity, use
`Scripts/build.sh --no-install` instead.

The app lands at `$DERIVED/Build/Products/$CONFIG/MacD.app`
(`Scripts/build.sh:134`), i.e. under `build/DerivedData/`, **not**
`build/MacD.app` — that path does not exist (`ls -d build/MacD.app` → *No such
file or directory*, 2026-11-11).

- `--verbose=4` is required: plain `codesign -dv` stops printing `Authority` on
  recent macOS, which made a certificate-signed build look ad hoc —
  `Scripts/build.sh:214-216`.
- The verify step also checks bundle id, executable presence, version, signature
  and arch — `Scripts/build.sh:195-229`.

## Entitlements

`MacD/MacD.entitlements` is an **empty dict** as of 2026-11-11 — no sandbox, no
TCC-specific entitlement. The hardened runtime is set by build setting
(`ENABLE_HARDENED_RUNTIME: YES`, `project.yml:32`) and by the `--options runtime`
flag at signing (`Scripts/build.sh:173,187`). Security-scoped bookmarks therefore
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

— `README.md:88-93`, `PROGRESS.md:207-228`.
