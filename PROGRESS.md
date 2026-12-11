# MacD — Progress

Native macOS Markdown editor for Obsidian-style vaults. SwiftUI + MarkdownUI,
macOS 15+, Swift 6 language mode.

Last updated: 2026-11-12

## Current capabilities

**Vault**
- Open any folder as a vault; security-scoped bookmark persisted across launches.
- `--vault <path>` / `MACD_VAULT` override the bookmark for dev runs.
- Recursive `.md` discovery, folders derived from paths, symlinked roots canonicalized.
- Live FSEvents watching: external edits rescan the vault and reload the open note.
- Our own writes are briefly suppressed in the watcher to avoid rescan loops.
- Folder context menu: rename, move, reveal in Finder, move a folder to Trash.
- iCloud download badges in the note list, plus on-demand "Download from iCloud".

**Layout**
- Three-column `NavigationSplitView`: sidebar (folders/tags), note list, editor.
- Note tabs above the editor with per-window open-tab state and close buttons.
- Focus mode hides the sidebar, tab bar, properties panel and backlinks.
- Column widths and preview line width configurable in Settings.
- Sidebar folder/tag sections can be hidden; note list can show folder names or
  compact rows.

**Editing**
- Three modes: Live Preview, Source, Reading. Live Preview renders Markdown as
  you type and reveals the source on the active line; Source is plain text;
  Reading is MarkdownUI's rendered view.
- Editor is an `NSTextView` with find bar (⌘F), line numbers, Markdown syntax
  highlighting, task-checkbox toggles and undo.
- YAML frontmatter parsed into an editable Properties panel (add/remove rows).
- Auto-save with configurable debounce (default 1.5 s) plus manual ⌘S.
- Create, rename (toolbar or note-list context menu), delete to Trash with an
  eight-second undo.
- Search matches titles and the bodies of loaded notes; sort by name, modified
  or recent.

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
- Preview also converts `![[image.png]]` embeds to Markdown images (relative
  path, optional width) and `> [!note]` callouts to bold labels, outside code.

**Settings (`⌘,`)**
- Real `Settings` scene, not a sheet. Tabs: General, Appearance, Sizes.
- General: vault path/change/reveal/close, auto-save toggle + delay,
  properties default, delete confirmation, default new-note folder, sidebar
  section toggles, folder names / compact rows, reset all.
- Appearance: System/Light/Dark, accent color (or system), preview theme
  (Basic/GitHub/DocC), editor font size + monospaced toggle, preview font size.
- Sizes: sidebar width, note list width, preview line width.
- Per-vault overrides for properties default, delete confirmation and default
  new-note folder; JSON export/import of all settings.
- Persisted in `UserDefaults` through `AppSettings.shared`.

**Other**
- ⌘K command palette (notes + commands), also opens Settings.
- Menu bar extra: Show MacD (reopens a closed main window), New Quick Note
  (⇧⌘N), Quit. A global quick-capture hotkey (⌃⌥⌘N) works when MacD is not
  focused, after granting Accessibility/Input Monitoring.
- Custom app icon (`Icon/mac-d.svg` is the source of truth).

**Updates (Sparkle, proposed on branch `agents/mickyd-2026-12-10-sparkle`)**
- Sparkle 2 package added (`https://github.com/sparkle-project/Sparkle`).
- `MacD/Utilities/UpdaterController.swift` wraps `SPUStandardUpdaterController`; updater starts on launch
  (disabled during XCTest runs). "Check for Updates..." is in the app menu (`CommandGroup(after: .appInfo)`).
- `project.yml` sets `SUFeedURL` to `appcast.xml` on `main` and a placeholder `SUPublicEDKey`.
- Release/setup steps: `docs/updates.md`. A starter `appcast.xml` is included.

## Architecture

| File | Responsibility |
| --- | --- |
| `MacD/MacDApp.swift` | Scenes (WindowGroup, Settings, MenuBarExtra), menu commands, quick-note action and global hotkey |
| `MacD/Models/Note.swift` | Note object, frontmatter/body parsing, tag + wikilink caches, iCloud state |
| `MacD/Models/VaultStore.swift` | Vault lifecycle, async scan, indexes, save/create/rename/delete, Trash + undo, folder moves, watching |
| `MacD/Models/AppSettings.swift` | Persisted preferences, per-vault overrides, export/import, appearance application |
| `MacD/Utilities/VaultScanner.swift` | Off-main-thread recursive scan, `realPath`, snapshots |
| `MacD/Utilities/VaultTagIndexer.swift` | Batched background tag indexing from file heads |
| `MacD/Utilities/VaultWatcher.swift` | FSEvents watcher with debounce |
| `MacD/Utilities/WikilinkMarkdown.swift` | Preview wikilink, embed and callout rewriting |
| `MacD/Views/ContentView.swift` | Root layout, split view widths, note tabs, tint, palette sheet |
| `MacD/Views/SidebarView.swift` | All Notes, folders, tags, vault and folder menus, Settings item |
| `MacD/Views/NoteListView.swift` | Filtered list, search/sort, iCloud badges, new note, delete confirmation, rename |
| `MacD/Views/EditorView.swift` | Mode picker, properties, backlinks, focus mode, fonts, theme, autosave |
| `MacD/Views/MarkdownTextEditor.swift` | `NSTextView` editor: live preview, find bar, line-number ruler, syntax highlighting |
| `MacD/Views/SettingsView.swift` | Settings tabs, per-vault overrides, export/import |
| `MacD/Views/CommandPaletteView.swift` | Notes + commands palette |
| `MacD/Views/WelcomeView.swift` | No-vault state |
| `MacDTests/MacDTests.swift` | Unit tests for parsing/tags/wikilinks and instrumented perf measurements |

## Commit history

- `d9b1b6e` — MacD 0.2: properties, tags, backlinks, command palette, menu bar, icon
- `c58af5b` — live file watching; non-blocking vault/note IO
- `a0463dd` — background tag indexing
- `4c835f4` — wikilink click-through in Preview
- `4662491` — Settings window (appearance, sizes, general preferences)
- `7e78cb7` — context-menu Rename in the note list
- `3e9f3cf` — MacDTests target and initial unit tests
- `0080c5a` — search by loaded content, sort and recent modes
- `4d55e19` — NSTextView editor: find bar, line numbers, highlighting, focus mode
- `c333693` — delete to Trash with temporary undo
- `0607a46` — note tabs with per-window open-tab state
- `3062ff7` — menu bar reopens the main window; global quick-capture hotkey
- `005cf48` — settings export/import and per-vault overrides
- `f00b110` — embeds and callouts in preview preprocessing
- `4947806` — iCloud download badges and on-demand download
- `f771e1a` — faster editor load and typing responsiveness
- `c1382d8` — load/editor perf instrumentation and perf tests
- `72f0e3d` — local signing scripts and `Scripts/build.sh`
- `6d1c196` — live preview editor mode
- `883c75a`, `9929f9b`, `ab10e17`, `710ff85`, `eb60352` — live preview refinements
  (cursor-aware markers, task toggles, list rendering, marker-hiding layout)
- `96f2301` — folder context menu actions in the sidebar

## Verified

- `Scripts/build.sh --no-install` on 2026-11-12: 10 tests passed, Release build
  for arm64 and x86_64, ad hoc signature verifies. No local signing identity
  exists on this Mac.
- `MacDTests` covers frontmatter parsing (including an unterminated `---` block),
  tag merging, wikilink targets, and preview wikilink preprocessing — plus four
  instrumented perf tests that print timings (`MacDTests/MacDTests.swift:21-130`).
- Earlier one-off checks from 2026-11-07, from external harnesses that are not in
  this repo: settings persistence against an isolated `UserDefaults` suite; tag
  indexing on a 2,000-note vault (13 tags, ~15 ms); 473 not-downloaded iCloud
  notes skipped during indexing; app launch against a scratch vault with no
  error/fault logs. Treat these as history, not as a current gate.

## Known limitations / rough edges

- Column width settings feed the split view's **ideal** width; they apply on the
  next column layout rather than animating the current pane live.
- Body search only covers notes that are already loaded; unopened notes match by
  title (tags still come from the background index). The recent list is
  in-memory and per-window.
- Live Preview is block-level, not per-character WYSIWYG: lists and text render,
  while source markers reappear on the active line. The renderer has had several
  fixes in one file and no visual tests, so check it by eye.
- One vault at a time: every window shares `VaultStore.shared` (vault, notes and
  selection); only view state such as open tabs is per-window.
- Per-vault overrides cover three settings only (properties default, delete
  confirmation, new-note folder); appearance, fonts and sizes stay global.
- Image embeds become relative Markdown image paths rather than URLs resolved
  against the vault root; there is no attachment copying or management. Non-image
  embeds become links to notes.
- The global quick-capture hotkey needs Accessibility/Input Monitoring permission
  when MacD is not focused; there is no first-run prompt for it.
- No persistent undo/version history: Trash undo lasts eight seconds.

## Next steps (suggested order)

1. Search: index body text for unopened notes so body search is not limited to
   loaded notes.
2. Tests: grow the suite beyond parsing into vault IO, Trash/undo, folder moves
   and iCloud skipping.
3. Editor: apply column-width settings live; add a real font picker.
4. Preview: resolve vault-relative image paths and handle attachments beyond
   Markdown links.
5. Settings: extend per-vault overrides to appearance, fonts and sizes.
6. Menu bar: first-run permission prompt for global quick capture, and a chosen
   capture folder.
7. iCloud: show download progress and retry, not just a status badge.
8. Deletion: persistent undo or version history beyond the eight-second window.
9. Multi-window vaults, one vault per window (see Wishlist), once the singleton
   is gone.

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
Scripts/build.sh --debug --no-install   # tests + Debug build, no install, no launch
Scripts/build.sh                        # tests, Release, sign, install to /Applications, launch
Scripts/build.sh --no-tests --no-install  # build + sign only
Scripts/build.sh --no-install --no-sign # tests + Release, unsigned (verification runs only)
```

`Scripts/build.sh` regenerates the project with `xcodegen`, runs the tests,
builds, signs, verifies the bundle and — unless `--no-install` — installs and
launches. The built app is `build/DerivedData/Build/Products/<Config>/MacD.app`.

You can also build directly:

```sh
xcodegen generate    # project.yml is the source of truth; commit the pbxproj
xcodebuild -project MacD.xcodeproj -scheme MacD -configuration Debug \
  -destination 'platform=macOS' build
open build/DerivedData/Build/Products/Debug/MacD.app \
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
- `MacDTests` is a hosted bundle: `TEST_HOST` starts the app binary for the
  duration of the tests (`project.yml:47-48`). That is the test host, not a
  normal app launch.
- Live Preview has no visual or snapshot tests. A green gate does not prove it
  renders correctly; check it by eye.
- The four `testInstrument*` tests print timings and assert only non-empty
  output, so they cannot catch a performance regression.
- The `reentrant NSTableView delegate` warning on very large vaults is
  pre-existing (reproduced on the 0.2 baseline), not a regression.
- Log stream for debugging:
  `/usr/bin/log stream --level debug --predicate 'subsystem == "com.ericng.macd"'`.
