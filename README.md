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
- Auto-save (1.5s debounce) plus manual Save (⌘S)
- Create, delete, rename notes
- Search notes
- Live file watching: external changes from Obsidian, iCloud, or another editor refresh the vault and reload the open note (FSEvents, debounced)
- Menu bar extra: Show MacD, New Quick Note (⇧⌘N), Quit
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

## Icon

Source of truth is `Icon/mac-d.svg` (regenerate with `Icon/build.sh`). The compiled
asset catalog lives at `MacD/Assets.xcassets/AppIcon.appiconset`; `project.yml` sets
`ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon`.

## Build

Open `MacD.xcodeproj` in Xcode and run the `MacD` scheme, or:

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
