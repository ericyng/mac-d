# MacD

A native macOS app for reading and editing Markdown files in an Obsidian-style vault.

## Features (v0.2)

- Open any folder as a vault (security-scoped bookmark persisted across launches)
- Recursive discovery of `.md` files, grouped by folder
- Three-column layout: folders, note list, editor
- Edit / Preview toggle, with rich Markdown rendering via [MarkdownUI](https://github.com/gonzalezreal/MarkdownUI) (code blocks, tables, quotes)
- Obsidian YAML frontmatter parsed into an editable **Properties** panel (add/remove key-value pairs)
- Tags from frontmatter and inline `#tags`, filterable from the sidebar; the full tag list is indexed in the background at startup without opening notes
- `[[wikilink]]` click-through in Preview (titles, paths, aliases, and `#heading` anchors); missing targets are created in the current note's folder
- `[[wikilink]]` backlinks shown under the editor
- `⌘K` command palette for jumping to notes and running commands
- Settings window (`⌘,`) with appearance, sizes, and general preferences
- Auto-save (configurable debounce, 1.5s by default) plus manual Save (⌘S)
- Create, delete, rename notes
- Search notes
- Live file watching: external changes from Obsidian, iCloud, or another editor refresh the vault and reload the open note (FSEvents, debounced)
- Menu bar extra: Show MacD, New Quick Note (⇧⌘N), Quit
- Sparkle 2 update checks (Developer ID distribution; see [`docs/updates.md`](docs/updates.md))
- Custom app icon (see `Icon/`)

## Performance

Vault work stays off the main thread so the UI never blocks:

- Vault scans run on a background task; results are merged into existing `Note`
  objects so loaded content and selection survive a rescan.
- Note content is read asynchronously when selected (a spinner shows in the
  editor while a large or iCloud-hosted file loads).
- Tags are indexed in the background from a capped head (128 KB) of each file
  and applied in small batches, so the sidebar is populated at startup without
  opening every note. Unchanged files are skipped on later rescans.
- iCloud files that are not downloaded yet are skipped during indexing, so
  opening a vault never triggers a download storm.
- Tags and `[[wikilink]]` targets are cached per note and invalidated only when
  the note changes.
- The backlink graph is indexed and results are cached per target, so rendering
  the editor is O(1) in vault size instead of re-scanning every note.
- Preview rewrites `[[wikilinks]]` into internal links (skipping code blocks and
  embeds); title links resolve through a title index instead of scanning the
  vault, and missing targets are created on demand.
- Folder/tag filtering is precomputed on change instead of recomputed in view
  bodies.
- Writes we make ourselves are suppressed briefly in the watcher so autosave
  doesn't trigger a rescan loop.

## Settings

Open with `⌘,`, the sidebar `⋯` menu, or the command palette. Preferences are
stored in `UserDefaults` and apply immediately.

- **General** — vault location (change / reveal / close), auto-save toggle and
  delay, properties panel default, delete confirmation, default folder for new
  notes, sidebar folder/tag sections, folder names and compact rows in the note
  list, and reset-all.
- **Appearance** — System / Light / Dark, accent color (or follow the system
  accent), Markdown preview theme (Basic / GitHub / DocC), editor font size and
  monospaced toggle, preview font size.
- **Sizes** — sidebar width, note list width, and preview line width.

## Icon

Source of truth is `Icon/mac-d.svg` (regenerate with `Icon/build.sh`). The compiled
asset catalog lives at `MacD/Assets.xcassets/AppIcon.appiconset`; `project.yml` sets
`ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon`.

## Build

Open `MacD.xcodeproj` in Xcode and run the `MacD` scheme, or build/test/install with the script:

```
Scripts/build.sh --debug --no-install   # quick local build + tests
Scripts/build.sh                        # test, build Release, sign, install to /Applications, launch
Scripts/build.sh --no-tests --no-launch # build + sign + install without running tests or launching
Scripts/build.sh --no-install --no-sign # test + build + verify without signing (the app will not launch)
```

The script signs with a stable local identity when one exists, so rebuilds keep any TCC grants and the designated requirement stays tied to the bundle id and key (not the build cdhash). `--no-sign` skips signing entirely: the bundle is never sealed, has no designated requirement and cannot be launched, so it is for verification runs only, and the script refuses to combine it with install. To create the identity once on this machine:

```
Scripts/create-signing-identity.sh
```

Without that identity the script falls back to an ad hoc, identifier-only signature (grants survive rebuilds, but are broader than a key-scoped identity). See `../signing.md` for the full runbook.

You can also build directly:

```
xcodegen generate
xcodebuild -project MacD.xcodeproj -scheme MacD -configuration Debug -destination 'platform=macOS' build
```

## Dev: open a vault without the picker

```
MACD_VAULT=/path/to/vault /path/to/MacD.app/Contents/MacOS/MacD
# or
/path/to/MacD.app/Contents/MacOS/MacD --vault /path/to/vault
```

`--vault` / `MACD_VAULT` takes precedence over the saved bookmark, so dev runs
always open the vault you asked for.
