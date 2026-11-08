# MacD

A native macOS app for reading and editing Markdown files in an Obsidian-style vault.

## Features (v0.2)

- Open any folder as a vault (security-scoped bookmark persisted across launches)
- Recursive discovery of `.md` files, grouped by folder
- Three-column layout: folders, note list, editor
- Edit / Preview toggle, with rich Markdown rendering via [MarkdownUI](https://github.com/gonzalezreal/MarkdownUI) (code blocks, tables, quotes)
- Obsidian YAML frontmatter parsed into an editable **Properties** panel (add/remove key-value pairs)
- Tags from frontmatter and inline `#tags`, filterable from the sidebar
- `[[wikilink]]` backlinks shown under the editor
- `⌘K` command palette for jumping to notes and running commands
- Auto-save (1.5s debounce) plus manual Save (⌘S)
- Create, delete, rename notes
- Search notes
- Menu bar extra: Show MacD, New Quick Note (⇧⌘N), Quit
- Custom app icon (see `Icon/`)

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
