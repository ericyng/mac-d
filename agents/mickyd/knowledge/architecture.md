# Architecture

What MacD is made of, and which file owns what. Claims are sourced; when a line
moves, fix the line number rather than dropping the source.

## Shape

- Native SwiftUI app, macOS 15+, Swift 6 language mode, bundle id
  `com.ericng.macd`, MarkdownUI from 2.4.0 — `project.yml:5,9-11,24,31`.
- Three scenes: main `WindowGroup` (`MacDApp.swift:15`), `Settings`
  (`MacDApp.swift:32`), `MenuBarExtra` (`MacDApp.swift:36`).
- Editor has three modes, not two: `.livePreview`, `.source`, `.reading` —
  `MacD/Models/AppSettings.swift:94-97`. The mode is `settings.editorMode`
  (`MacD/Views/EditorView.swift:15`) and chooses the render style
  (`EditorView.swift:71`).
- `MacD.xcodeproj` is generated from `project.yml` and is **committed**;
  `xcodegen generate` rewrites it (`PROGRESS.md:188-189`).

## What owns what

`PROGRESS.md:63-79` carries a file-to-responsibility table; the load-bearing
entries, with sizes as of 2026-11-11:

| file | responsibility | lines |
| --- | --- | --- |
| `MacD/Models/VaultStore.swift` | vault lifecycle, async scan, indexes, save/create/rename/delete, watching | 858 |
| `MacD/Views/MarkdownTextEditor.swift` | `NSTextView` editor, live-preview marker hiding, syntax highlighting, line-number ruler | 654 |
| `MacD/Models/AppSettings.swift` | `UserDefaults` preferences, appearance, `EditorMode` | 428 |
| `MacD/Views/SettingsView.swift` | settings tabs | 356 |
| `MacD/Views/EditorView.swift` | edit/preview/reading modes, properties, backlinks, autosave | 248 |
| `MacD/Views/NoteListView.swift` | filtered list, new note, delete confirmation | 206 |
| `MacD/Models/Note.swift` | note object, frontmatter/body parsing, tag + wikilink caches | 186 |
| `MacD/Utilities/WikilinkMarkdown.swift` | preview wikilink/embed/callout preprocessing | 188 |
| `MacD/Views/ContentView.swift` | root split layout, widths, palette sheet | 153 |
| `MacD/Views/SidebarView.swift` | all notes, folders, tags, vault menu | 134 |
| `MacD/MacDApp.swift` | scenes, menu commands, quick note | 125 |
| `MacD/Utilities/VaultWatcher.swift` | FSEvents watcher, debounced | 90 |
| `MacD/Utilities/VaultTagIndexer.swift` | batched background tag indexing from file heads | 79 |
| `MacD/Views/CommandPaletteView.swift` | notes + commands palette | 65 |
| `MacD/Utilities/VaultScanner.swift` | off-main recursive scan, `realPath` | 62 |
| `MacD/Views/WelcomeView.swift` | no-vault state | 27 |

Line counts: `wc -l` over `MacD/**/*.swift` on 2026-11-11.

## Concurrency

- `VaultStore` is `@MainActor` with a `shared` singleton — `VaultStore.swift:6,8`.
- Heavy work is off the main actor via `Task.detached`: scan
  (`VaultStore.swift:189`, priority `.userInitiated`), note read
  (`VaultStore.swift:367`), file write (`VaultStore.swift:439`, `.utility`),
  iCloud status check (`VaultStore.swift:842`).
- The FSEvents callback holds the store through a weak box, not a strong
  reference — `VaultStore.swift:848-856` (`WeakStoreBox`).

## Watching

- `VaultWatcher` uses `FSEventStreamCreate` with `kFSEventStreamCreateFlagFileEvents
  | kFSEventStreamCreateFlagNoDefer | kFSEventStreamCreateFlagWatchRoot` and a
  0.35 s latency — `VaultWatcher.swift:34-44`.
- The callback debounces again with `asyncAfter(deadline: .now() + 0.35)` —
  `VaultWatcher.swift:76`.
- The app suppresses its own writes for 1.0 s so autosave does not cause a
  rescan loop — `VaultStore.swift:832-834`. **Any new write path must call
  `suppressWatcherBriefly()` first** (`PROGRESS.md:185`).

## Editor internals

- `MarkdownTextEditor` is an `NSViewRepresentable` over a `MarkdownNSTextView`
  (`MarkdownTextEditor.swift:12,31,187`), with `renderStyle` defaulting to
  `.source` (`MarkdownTextEditor.swift:16`).
- The line-number ruler only shows in `.source`
  (`MarkdownTextEditor.swift:64,80`).
- Live preview works by highlighting with a style and hiding/revealing marker
  ranges — `MarkdownSyntaxHighlighter` at `MarkdownTextEditor.swift:297`,
  `hideMarker`/`revealMarker` at `MarkdownTextEditor.swift:355,364`; the active
  line keeps its source markers (`EditorView.swift`, commit `eb60352`).
- Mutation during live preview re-highlights and re-applies appearance only when
  font size, monospaced flag or style actually changed —
  `MarkdownTextEditor.swift:110-119,141,168`.

## Vault model

See `vault-contract.md` for the promises; this is the mechanism.

- `.md` discovery is recursive, skips hidden files and package descendants —
  `VaultScanner.swift:13,24,31`.
- The vault root is canonicalized with `realpath(3)` so a vault opened through a
  symlink (`/tmp`) has canonical note paths — `VaultScanner.swift:52-55`,
  `VaultStore.swift:54-56`. **Build new note URLs from `vaultRoot`, not
  `vaultURL`** (`PROGRESS.md:183-184`).
- The bookmark lives in `UserDefaults` under `vaultBookmark`, security-scoped —
  `VaultStore.swift:60-66,95,105`.
- `--vault <path>` or `MACD_VAULT` beats the bookmark and is not persisted —
  `VaultStore.swift:69-70` and `Self.cliVaultPath()`.

## Wikilinks

- Scheme is `macd-note` (`WikilinkMarkdown.swift:8`) and links are rewritten to
  `macd-note://note?target=…` before MarkdownUI renders them
  (`PROGRESS.md:40-41`).
- `preprocess` skips fenced and inline code and does **not** match `![[embed]]`
  (`WikilinkMarkdown.swift:11,20,126`).
- Embeds and callouts are converted in a second pass
  (`WikilinkMarkdown.swift:51-100`).
