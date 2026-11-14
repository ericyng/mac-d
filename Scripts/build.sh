#!/bin/bash
#
# Test, build, and install MacD.
#
#   Scripts/build.sh                     run tests, build Release, install to /Applications
#   Scripts/build.sh --debug             build Debug instead of Release
#   Scripts/build.sh --no-tests          skip the unit tests
#   Scripts/build.sh --no-install        build and verify only
#   Scripts/build.sh --no-launch         install without launching the app
#   Scripts/build.sh --no-sign           skip signing and leave the build unsigned
#   Scripts/build.sh --dest DIR          install somewhere other than /Applications
#   Scripts/build.sh --sign IDENTITY     sign with a keychain identity instead of the local/ad hoc path
#
# Environment:
#   SIGN_IDENTITY   same as --sign
#
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

APP_NAME="MacD"
DISPLAY_NAME="MacD"
BUNDLE_ID="com.ericng.macd"
ENTITLEMENTS="MacD/MacD.entitlements"
DERIVED="build/DerivedData"

CONFIG="Release"
RUN_TESTS=1
INSTALL=1
LAUNCH=1
SIGN=1
DEST="/Applications"
SIGN_IDENTITY="${SIGN_IDENTITY:-}"

usage() {
    awk 'NR > 2 { if (/^#/) { sub(/^# ?/, ""); print } else { exit } }' "${BASH_SOURCE[0]}"
    exit 0
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --debug) CONFIG="Debug" ;;
        --release) CONFIG="Release" ;;
        --no-tests) RUN_TESTS=0 ;;
        --no-install) INSTALL=0 ;;
        --no-launch) LAUNCH=0 ;;
        --no-sign) SIGN=0 ;;
        --dest) DEST="${2:?--dest needs a directory}"; shift ;;
        --sign) SIGN_IDENTITY="${2:?--sign needs an identity}"; shift ;;
        -h|--help) usage ;;
        *) echo "unknown option: $1 (try --help)" >&2; exit 2 ;;
    esac
    shift
done

if [[ -t 1 ]]; then
    BOLD=$'\033[1m'; DIM=$'\033[2m'; RED=$'\033[31m'; GREEN=$'\033[32m'; YELLOW=$'\033[33m'; RESET=$'\033[0m'
else
    BOLD=""; DIM=""; RED=""; GREEN=""; YELLOW=""; RESET=""
fi

step() { echo; echo "${BOLD}▸ $*${RESET}"; }
info() { echo "  $*"; }
warn() { echo "  ${YELLOW}!${RESET} $*"; }
fail() { echo "${RED}✗ $*${RESET}" >&2; exit 1; }

# An unsigned bundle cannot be installed usefully (arm64 will not execute it),
# so refuse the combination rather than copy a dead app into $DEST.
if [[ $SIGN -eq 0 && $INSTALL -eq 1 ]]; then
    fail "--no-sign builds an unsigned app, which cannot be installed; add --no-install"
fi

SIGN_ARGS=()
if [[ $SIGN -eq 0 ]]; then
    # Keep Xcode from ad hoc signing the product during the build: otherwise the
    # bundle would still carry a signature the script did not make.
    SIGN_ARGS=(CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO)
elif [[ -n "$SIGN_IDENTITY" ]]; then
    SIGN_ARGS=(CODE_SIGN_IDENTITY="$SIGN_IDENTITY" CODE_SIGNING_REQUIRED=YES CODE_SIGNING_ALLOWED=YES)
fi

# Local signing identity created by Scripts/create-signing-identity.sh. It is
# preferred over ad hoc because its designated requirement is stable and scoped
# to this key, so TCC grants survive rebuilds and other bundles cannot match.
LOCAL_IDENTITY="${MACD_IDENTITY_NAME:-MacD Local Signing}"
LOCAL_KEYCHAIN="$HOME/Library/Keychains/macd-signing.keychain-db"
LOCAL_PASSWORD_FILE="$HOME/Library/Application Support/MacD/signing/keychain-password"

# ---------------------------------------------------------------------------
step "Preflight"
command -v xcodebuild >/dev/null || fail "xcodebuild not found; install Xcode."
if command -v xcodegen >/dev/null; then
    info "$(xcodebuild -version | head -1)  ·  $(xcodegen --version 2>/dev/null | head -1)"
else
    warn "xcodegen not found; using the committed project (install with: brew install xcodegen)"
    info "$(xcodebuild -version | head -1)"
fi
info "configuration: $CONFIG"

# ---------------------------------------------------------------------------
step "Generating project"
if command -v xcodegen >/dev/null; then
    xcodegen generate >/dev/null
    info "MacD.xcodeproj up to date"
else
    info "skipped (xcodegen not installed)"
fi

# ---------------------------------------------------------------------------
if [[ $RUN_TESTS -eq 1 ]]; then
    step "Running tests"
    TEST_LOG="$(mktemp -t macd-test)"
    if ! xcodebuild \
        -project MacD.xcodeproj \
        -scheme "$APP_NAME" \
        -configuration Debug \
        -destination 'platform=macOS,name=My Mac' \
        -derivedDataPath "$DERIVED" \
        test >"$TEST_LOG" 2>&1; then
        tail -40 "$TEST_LOG"
        fail "tests failed (full log: $TEST_LOG)"
    fi
    SUMMARY="$(grep -E "^Test Suite 'All tests' (passed|failed)" "$TEST_LOG" | tail -1 || true)"
    PASSED="$(grep -cE "^Test Case .* passed " "$TEST_LOG" || true)"
    info "${PASSED} tests passed  ${DIM}(${SUMMARY})${RESET}"
    rm -f "$TEST_LOG"
else
    warn "tests skipped"
fi

# ---------------------------------------------------------------------------
step "Building ($CONFIG)"
BUILT_APP="$DERIVED/Build/Products/$CONFIG/$APP_NAME.app"
if [[ $SIGN -eq 0 && -e "$BUILT_APP" ]]; then
    # An incremental build reuses the product of an earlier signed run, seal and
    # embedded signature included, and xcodebuild with signing disabled will not
    # touch either. Rebuild the app from scratch so "unsigned" describes this
    # invocation rather than whatever happened to be lying in $DERIVED.
    rm -rf "$BUILT_APP"
    info "discarded the previous build (it may carry a signature)"
fi
BUILD_LOG="$(mktemp -t macd-build)"
if ! xcodebuild \
    -project MacD.xcodeproj \
    -scheme "$APP_NAME" \
    -configuration "$CONFIG" \
    -destination 'platform=macOS,name=My Mac' \
    -derivedDataPath "$DERIVED" \
    ${SIGN_ARGS[@]+"${SIGN_ARGS[@]}"} \
    build >"$BUILD_LOG" 2>&1; then
    grep -E "error:" "$BUILD_LOG" | head -20 || tail -40 "$BUILD_LOG"
    fail "build failed (full log: $BUILD_LOG)"
fi
grep -E "warning: " "$BUILD_LOG" | grep -v appintentsmetadataprocessor | head -5 || true
rm -f "$BUILD_LOG"

[[ -d "$BUILT_APP" ]] || fail "expected app not found at $BUILT_APP"
info "built $BUILT_APP"

# ---------------------------------------------------------------------------
step "Signing"
if [[ $SIGN -eq 0 ]]; then
    info "signing skipped (--no-sign)"
elif [[ -n "$SIGN_IDENTITY" ]]; then
    info "signed with $SIGN_IDENTITY"
elif [[ -f "$LOCAL_KEYCHAIN" && -f "$LOCAL_PASSWORD_FILE" ]]; then
    security unlock-keychain -p "$(cat "$LOCAL_PASSWORD_FILE")" "$LOCAL_KEYCHAIN" >/dev/null 2>&1 \
        || fail "could not unlock $LOCAL_KEYCHAIN; run Scripts/create-signing-identity.sh --force"
    codesign --force --sign "$LOCAL_IDENTITY" --keychain "$LOCAL_KEYCHAIN" \
        --identifier "$BUNDLE_ID" \
        --entitlements "$ENTITLEMENTS" \
        --options runtime \
        "$BUILT_APP" >/dev/null 2>&1 \
        || fail "signing with \"$LOCAL_IDENTITY\" failed; run Scripts/create-signing-identity.sh --force"
    info "signed with \"$LOCAL_IDENTITY\" (stable, scoped to this key)"
else
    # A plain ad hoc signature pins the exact binary, so every rebuild looks
    # like a different app to TCC and any grants are silently dropped. Re-sign
    # with a designated requirement that names the app rather than the build.
    # A leading "=" tells codesign this is a requirement string, not a file.
    REQUIREMENT="=designated => identifier \"$BUNDLE_ID\""
    codesign --force --sign - \
        --identifier "$BUNDLE_ID" \
        --requirements "$REQUIREMENT" \
        --entitlements "$ENTITLEMENTS" \
        --options runtime \
        "$BUILT_APP" >/dev/null 2>&1 || fail "ad hoc re-sign failed"
    warn "no local signing identity, using ad hoc"
    info "run Scripts/create-signing-identity.sh once for a proper identity"
    info "the ad hoc requirement is identifier-only: any bundle with this id matches it"
fi

# ---------------------------------------------------------------------------
step "Verifying bundle"
if [[ $SIGN -eq 0 ]]; then
    # --no-sign means the bundle is never codesign-sealed: a codesign-signed
    # bundle always has Contents/_CodeSignature, and `codesign --verify` rejects
    # this one. The linker still stamps the executable itself (arm64 requires
    # that), which `codesign -dv` reports as adhoc,linker-signed.
    [[ ! -e "$BUILT_APP/Contents/_CodeSignature" ]] \
        || fail "--no-sign was given but $BUILT_APP was codesign-signed"
else
    codesign --verify --deep --strict "$BUILT_APP" 2>/dev/null || fail "code signature does not verify"
fi

plist() { /usr/libexec/PlistBuddy -c "Print $1" "$BUILT_APP/Contents/Info.plist" 2>/dev/null || echo ""; }

[[ "$(plist CFBundleIdentifier)" == "$BUNDLE_ID" ]] || fail "unexpected bundle identifier: $(plist CFBundleIdentifier)"
[[ -x "$BUILT_APP/Contents/MacOS/$APP_NAME" ]] || fail "executable missing from the bundle"

VERSION="$(plist CFBundleShortVersionString)"
BUILD_NUMBER="$(plist CFBundleVersion)"
# --verbose=4 is required: plain `codesign -dv` stops printing Authority on
# recent macOS versions, which made a certificate-signed build look ad hoc.
# awk must read to the end: exiting on the match closes the pipe and, with
# `pipefail`, kills the build with SIGPIPE.
if [[ $SIGN -eq 0 ]]; then
    # codesign -dv still reports the linker's stub as adhoc; nothing here sealed
    # the bundle or gave it a designated requirement.
    SIGNATURE="unsigned (linker adhoc only)"
else
    SIGNATURE="$(codesign -dv --verbose=4 "$BUILT_APP" 2>&1 | awk -F= '/^Authority=/{a=$2} END{if (a != "") print a}')"
    [[ -n "$SIGNATURE" ]] || SIGNATURE="ad hoc"
fi
info "bundle id   $BUNDLE_ID"
info "version     $VERSION ($BUILD_NUMBER)"
info "signature   $SIGNATURE"
info "arch        $(lipo -archs "$BUILT_APP/Contents/MacOS/$APP_NAME" 2>/dev/null || echo unknown)"

# ---------------------------------------------------------------------------
if [[ $INSTALL -eq 0 ]]; then
    step "Done"
    info "install skipped"
    exit 0
fi

step "Installing to $DEST"
if [[ ! -d "$DEST" ]]; then
    mkdir -p "$DEST" || fail "could not create $DEST"
fi
[[ -w "$DEST" ]] || fail "$DEST is not writable; re-run with sudo or pass --dest DIR"

if pgrep -x "$APP_NAME" >/dev/null 2>&1; then
    info "quitting the running copy"
    osascript -e "tell application id \"$BUNDLE_ID\" to quit" >/dev/null 2>&1 || true
    sleep 1
    pkill -x "$APP_NAME" 2>/dev/null || true
    sleep 1
    if pgrep -x "$APP_NAME" >/dev/null 2>&1; then
        warn "$DISPLAY_NAME is still running; the old copy stays in place"
        fail "could not quit $APP_NAME"
    fi
fi

TARGET="$DEST/$APP_NAME.app"
rm -rf "$TARGET"
ditto "$BUILT_APP" "$TARGET" || fail "copy to $TARGET failed"
/usr/libexec/PlistBuddy -c "Print CFBundleIdentifier" "$TARGET/Contents/Info.plist" >/dev/null \
    || fail "installed bundle looks incomplete"
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/LaunchServices.framework/Versions/A/Support/lsregister
[[ -x "$LSREGISTER" ]] && "$LSREGISTER" -f "$TARGET" >/dev/null 2>&1 || true
info "installed $TARGET"

if [[ "$SIGNATURE" == "ad hoc" ]]; then
    info "ad hoc signature keeps existing TCC grants across rebuilds (identifier-only)"
    info "run Scripts/create-signing-identity.sh once for a key-scoped identity"
else
    info "signed by \"$SIGNATURE\"; grants survive rebuilds"
fi

# ---------------------------------------------------------------------------
if [[ $LAUNCH -eq 1 ]]; then
    step "Launching"
    open "$TARGET"
    info "MacD launched from $TARGET"
else
    step "Done"
    info "installed without launching"
fi
