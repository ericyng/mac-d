# MacD updates (Sparkle)

MacD uses [Sparkle 2](https://sparkle-project.org/) for updates outside the Mac App Store.
The feed is `appcast.xml` in this repo. Releases are signed with a Sparkle EdDSA key and
with an Apple Developer ID certificate (notarized).

## One-time setup

1. **Developer ID (Apple Developer account).**
   - Create a `Developer ID Application` certificate in Xcode or the Apple Developer site.
   - You will sign, notarize, and staple every release build.

2. **Sparkle EdDSA key.**
   - Build once so SPM fetches Sparkle, then run Sparkle's `generate_keys` tool
     (from the Sparkle package's `bin/` or from the SPM artifacts folder).
   - The private key is stored in your Keychain. Back it up (`generate_keys -x`).
   - Copy the public key into `project.yml` as `INFOPLIST_KEY_SUPublicEDKey`
     (replace `REPLACE_WITH_SPARKLE_EDDSA_PUBLIC_KEY`), then regenerate the project.
   - Never commit the private key.

3. **Feed URL.**
   - `project.yml` sets `INFOPLIST_KEY_SUFeedURL` to
     `https://raw.githubusercontent.com/ericyng/mac-d/main/appcast.xml`.
   - Change it only if you move the feed.

## Release checklist

1. Bump `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in `project.yml`.
2. Regenerate and build: `xcodegen generate && Scripts/build.sh --no-install --no-sign` (or your signed release flow).
3. Archive, sign with Developer ID, notarize, and staple:
   - `xcrun notarytool submit ... --wait`
   - `xcrun stapler staple MacD.app`
4. Package the stapled app: `ditto -c -k --keepParent MacD.app MacD-<version>.zip`.
5. Generate/update the appcast (signs the archive with your EdDSA key):
   - `generate_appcast <folder-containing-zip>`
   - This writes/updates `appcast.xml` with the version, URL, length, and EdDSA signature.
6. Publish the zip as a GitHub Release asset and commit/push the updated `appcast.xml`.
7. Test: run an older installed build and use **MacD > Check for Updates...**.

## Notes

- Sparkle compares `MARKETING_VERSION` (CFBundleShortVersionString). Always increase it.
- `CURRENT_PROJECT_VERSION` (CFBundleVersion) must also increase.
- The updater is disabled during XCTest runs (`XCTestConfigurationFilePath` guard).
- The app is not sandboxed. If sandboxing is added later, add Sparkle's installer XPC entitlements.
