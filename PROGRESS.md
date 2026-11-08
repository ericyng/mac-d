# MacD — Progress

Native macOS Markdown editor for Obsidian-style vaults. SwiftUI + MarkdownUI,
macOS 15+, Swift 6 language mode.

Last updated: 2026-11-07

## Current capabilities

**Vault**
- Open any folder as a vault; security-scoped bookmark persisted across launches.
- `--vault <path>` / `MACD_VAULT` override the bookmark for dev runs.
- Recursive `.md` discovery, folders derived from paths, symlinked roots canonicalized.
- Live FSEvents watching: external edits rescan the vault and reload the open note.
- Our own writes are briefly suppressed in the watcher to avoid rescan loops.

**Layout**
- Three-column `NavigationSplitView`: sidebar (folders/tags), note list, editor.
- Column widths and preview line width configurable in Settings.
- Sidebar folder/tag sections can be hidden; note list can show folder names or
  compact rows.

**Editing**
- Edit/Preview segmented toggle. Editor is a plain `TextEditor`; Preview renders
  through MarkdownUI (code blocks, tables, quotes, images).
- YAML frontmatter parsed into an editable Properties panel (add/remove rows).
- Auto-save with configurable debounce (default 1.5 s) plus manual ⌘S.
- Create, rename (toolbar), delete (with optional confirmation).
- Title-only search field in the note list.

**Tags**
- Frontmatter + inline `#tags`, filterable from the sidebar.
- Background indexer reads a capped 128 KB head per note, skips iCloud files
  that are not downloaded, applies results in small batches, and skips files
  whose mtime has not changed.
- Per-note tag and wikilink caches invalidated only when the note changes.

**Wikilinks**
- `[[target]]`, `[[target|alias]]`, `Folder/Note`, `#heading` anchors.
- Preview preprocessing rewrites links to `macd-note://note?target=…`, skipping
  fenced/inline code and `![[embeds]]`; `OpenURLAction` resolves them.
- Title index resolves targets (source folder first, then shallowest path).
- Missing targets are created in the source note's folder, Obsidian-style.
- Backlinks listed under the editor, indexed and cached per target.

**Settings (`⌘,`)**
- Real `Settings` scene, not a sheet. Tabs: General, Appearance, Sizes.
- General: vault path/change/reveal/close, auto-save toggle + delay,
  properties default, delete confirmation, default new-note folder, sidebar
  section toggles, folder names / compact rows, reset all.
- Appearance: System/Light/Dark, accent color (or system), preview theme
  (Basic/GitHub/DocC), editor font size + monospaced toggle, preview font size.
- Sizes: sidebar width, note list width, preview line width.
- Persisted in `UserDefaults` through `AppSettings.shared`.

**Other**
- ⌘K command palette (notes + commands), also opens Settings.
- Menu bar extra: Show MacD, New Quick Note (⇧⌘N), Quit.
- Custom app icon (`Icon/mac-d.svg` is the source of truth).

## Architecture

| File | Responsibility |
| --- | --- |
| `MacD/MacDApp.swift` | Scenes (WindowGroup, Settings, MenuBarExtra), quick-note action |
| `MacD/Models/Note.swift` | Note object, frontmatter/body parsing, tag + wikilink caches |
| `MacD/Models/VaultStore.swift` | Vault lifecycle, async scan, indexes, save/create/rename/delete, watching |
| `MacD/Models/AppSettings.swift` | Persisted preferences + appearance application |
| `MacD/Utilities/VaultScanner.swift` | Off-main-thread recursive scan, `realPath`, snapshots |
| `MacD/Utilities/VaultTagIndexer.swift` | Batched background tag indexing from file heads |
| `MacD/Utilities/VaultWatcher.swift` | FSEvents watcher with debounce |
| `MacD/Utilities/WikilinkMarkdown.swift` | Preview wikilink rewriting |
| `MacD/Views/ContentView.swift` | Root layout, split view widths, tint, palette sheet |
| `MacD/Views/SidebarView.swift` | All Notes, folders, tags, vault menu, Settings item |
| `MacD/Views/NoteListView.swift` | Filtered list, new note, delete confirmation |
| `MacD/Views/EditorView.swift` | Edit/Preview, properties, backlinks, fonts, theme, autosave |
| `MacD/Views/SettingsView.swift` | Settings tabs |
| `MacD/Views/CommandPaletteView.swift` | Notes + commands palette |
| `MacD/Views/WelcomeView.swift` | No-vault state |

## Commit history

- `d9b1b6e` — MacD 0.2: properties, tags, backlinks, command palette, menu bar, icon
- `c58af5b` — live file watching; non-blocking vault/note IO
- `a0463dd` — background tag indexing
- `4c835f4` — wikilink click-through in Preview
- `4662491` — Settings window (appearance, sizes, general preferences)

## Verified

- `xcodebuild` Debug build succeeds with no Swift warnings.
- Settings harness against an isolated `UserDefaults` suite: defaults,
  write-through persistence across instances, and full reset all pass.
- Tag indexing on a 2,000-note vault: 13 tags in ~15 ms.
- iCloud vault: 473 not-downloaded notes skipped during indexing.
- Wikilink preprocessing/store/creation tests pass, including no duplicate
  notes after rescan on symlinked vault paths.
- App launches cleanly against a scratch vault; no error/fault logs.

## Known limitations / rough edges

- Column width settings feed the split view's **ideal** width; they apply on the
  next column layout rather than animating the current pane live.
- Note list context menu "Rename…" is still a placeholder; renaming works from
  the editor toolbar only.
- Delete is a permanent `FileManager.removeItem` (no Trash, no undo).
- Search matches titles only — no body search, no sort options, no recents.
- No in-editor find/replace or syntax highlighting.
- One vault at a time; no tabs or multiple windows.
- Menu bar "Show MacD" only activates the app; if the main window was closed it
  may not reopen one (worth confirming).
- No Xcode test target yet; verification harnesses live outside the repo.
- Settings are global, not per-vault, and cannot be exported/imported.
- No attachment/embed handling beyond MarkdownUI's image support.

## Next steps (suggested order)

1. Wire the context-menu Rename (share the editor's rename flow), or move
   rename inline into the list.
2. Add a real test target to the project and move the harnesses in.
3. Search: body content, sort (name/modified), recent notes.
4. Editor: find/replace, syntax highlighting, line numbers, focus mode.
5. Safer deletion: move to Trash, undo.
6. Tabs or multiple windows with per-window state.
7. Menu bar: reopen the main window, add a global quick-capture hotkey.
8. Settings: per-vault overrides, export/import.
9. Preview: embeds/attachments, image sizing, callouts.
10. iCloud status surface (not-downloaded badges, on-demand download).

## Wishlist

Bigger ideas, not scheduled or ordered. Sketches are starting points, not
designs.

- **Multi-window vaults (one vault per window).** Each `WindowGroup` window owns
  its own `VaultStore` instance instead of the `shared` singleton: per-window
  scan tasks, watcher, selection, and security-scoped bookmark. Needs a window
  value (`WindowGroup(for: URL.self)` or a `VaultSession` model), restoring the
  right vault per window, and menu commands routed to the focused window.
- **Glass UI.** Adopt the system glass material for the sidebar, toolbars,
  palette, and settings panes (`.glassEffect` / `NSGlassEffectView` on macOS 26,
  `.ultraThinMaterial` fallback on macOS 15). Watch contrast in Light mode and
  keep the editor surface opaque for readability.
- **Mac Service / Shortcuts input.** Send text into MacD from anywhere:
  - `NSServices` entry (Services menu, right-click → Services) that creates a
    note from the selection or clipboard.
  - App Intents / Shortcuts actions: "New MacD Note" with title, body, folder,
    tags, and optional vault.
  - A `macd://new?title=…&body=…&folder=…` URL scheme alongside the existing
    `macd-note://` links, so Shortcuts, Automator, and other apps can drive it.
  - Decide the target vault when several windows/vaults are open (frontmost
    window, default vault, or prompt).
- **Live preview while editing.** Render Markdown as you type rather than
  toggling modes. Options, cheapest first: side-by-side editor + live preview
  pane (reuses the existing `Markdown` view, debounced on `note.body`); a
  split-scroll single pane; or true inline rendering with `NSTextView`
  attributes (largest effort, needs incremental diffing for large notes).
  Keep the debounce and skip re-rendering while a note is loading.
- **Hide tags.** A display-only toggle that strips tag chrome without deleting
  data: hide the sidebar Tags section (already possible), hide inline `#tags`
  in the preview/editor, and/or a per-note "hide tags" for published-looking
  views. Distinct from tag *filtering* and from editing tags.
- **Font picker.** Choose actual typefaces, not just size and monospaced:
  a family picker for editor and preview (system fonts + installed families),
  persisted by family name with a fallback when a font is missing, and a
  "Reset to system" action. Consider separate UI/list font choice later.

## Build & run

```sh
cd mac-d
xcodegen generate    # project.yml is the source of truth; commit the pbxproj
xcodebuild -project MacD.xcodeproj -scheme MacD -configuration Debug \
  -destination 'platform=macOS' build
open ~/Library/Developer/Xcode/DerivedData/MacD-*/Build/Products/Debug/MacD.app \
  --args --vault /path/to/vault
```

## Gotchas for future sessions

- `AppSettings.shared` and `VaultStore.shared` are `@MainActor`; views take them
  with `@StateObject` / `@ObservedObject`.
- `VaultStore.vaultRoot` canonicalizes with `realpath`; always build new note
  URLs from it, not from `vaultURL`.
- Any write the app performs should be preceded by `suppressWatcherBriefly()`.
- The Settings scene provides the app-menu "Settings…" item and ⌘, on its own;
  don't add a second ⌘, shortcut.
- `xcodegen generate` rewrites `MacD.xcodeproj/project.pbxproj`; that file is
  tracked and should be committed with source changes.
- The `reentrant NSTableView delegate` warning on very large vaults is
  pre-existing (reproduced on the 0.2 baseline), not a regression.
- Log stream for debugging:
  `/usr/bin/log stream --level debug --predicate 'subsystem == "com.ericng.macd"'`.
