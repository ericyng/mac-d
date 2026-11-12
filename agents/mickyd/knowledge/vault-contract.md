# Vault contract

What MacD promises an Obsidian vault, and where the promise is implemented. The
vault is shared with other apps, so these are compatibility rules, not
preferences.

## Opening

- Any folder can be a vault; the choice persists across launches as a
  security-scoped bookmark in `UserDefaults` (`vaultBookmark`) —
  `VaultStore.swift:60-66,95,105`.
- A stale bookmark is re-made rather than dropped (`bookmarkDataIsStale` path,
  `VaultStore.swift:92-106`).
- `--vault <path>` / `MACD_VAULT` override the bookmark and are not persisted, so
  a dev run cannot silently become the saved vault —
  `VaultStore.swift:69-70`, `README.md:94-103`.
- The root is canonicalized with `realpath(3)`; note URLs must be built from the
  canonical root (`VaultStore.swift:54-56`, `PROGRESS.md:183-184`).

## Files MacD owns

- Only `.md` files are discovered; discovery is recursive and hides dotfiles and
  package descendants — `VaultScanner.swift:13,24,31`.
- MacD writes `.md` files and nothing else in the vault. There is no sidecar
  index on disk: tags, wikilink targets and backlinks are in-memory caches
  (`PROGRESS.md:36,44`).

## Frontmatter

- YAML frontmatter is delimited by `---`; parsing yields ordered key/value
  entries plus the body — `MacDTests.swift:21-37`.
- **An unterminated block is not frontmatter**: with no closing `---`, the whole
  file is body and frontmatter is empty — `MacDTests.swift:39-44`. This is
  deliberate; it stops a note that opens with a horizontal rule from losing its
  text.
- The Properties panel edits frontmatter rows in place (add/remove) —
  `README.md:11`, `PROGRESS.md:26`.

## Tags

- Tags come from frontmatter `tags` **and** inline `#tags`; the result is
  deduplicated and sorted — `MacDTests.swift:46-50` (asserts
  `["four/five","one","three","two"]` from `one, two` + `#three #four/five`).
- Nested tags with `/` are kept as written (`four/five`) — same test.

## Wikilinks

- Supported forms: `[[target]]`, `[[target|alias]]`, `Folder/Note`, and
  `#heading` anchors — `PROGRESS.md:39`, `MacDTests.swift:52-58`.
- A bare `[[#heading]]` is not a note target and must not resolve to the empty
  name — `MacDTests.swift:52-58`.
- Resolution order: source folder first, then shallowest path; title index rather
  than a vault scan (`PROGRESS.md:42`).
- Missing targets are created in the source note's folder, Obsidian-style
  (`PROGRESS.md:43`).
- `[[…]]` inside fenced or inline code is left alone — `MacDTests.swift:60-66`,
  `MacDTests.swift:68-78`.
- Backlinks are shown under the editor and cached per target
  (`PROGRESS.md:44`).

## Autosave and external edits

- Autosave debounce defaults to 1.5 s and is configurable —
  `AppSettings.swift:279,310`, `README.md:17`.
- Manual save is ⌘S (`README.md:17`).
- External changes (Obsidian, iCloud, another editor) rescan and reload the open
  note only when it has no unsaved edits — `VaultStore.swift:835-846`
  (`reloadSelectedIfChangedOnDisk` guards on `!note.isDirty`).
- MacD's own writes are suppressed in the watcher for 1.0 s
  (`VaultStore.swift:832-834`).

## iCloud

- Files that are not downloaded are **skipped** during tag indexing, so opening a
  vault never starts a download storm — `VaultTagIndexer.swift:5-6,53-60`,
  `README.md:35-36`. Recorded measurement: 473 not-downloaded notes skipped
  (`PROGRESS.md:95`).
- Download is on demand — iCloud status badges and a manual download action,
  commit `4947806` (2026-11-09).
- A note that is still loading shows a spinner in the editor rather than blocking
  (`README.md:30-31`).

## Deletion

- Deletions move to Trash with a temporary undo; they are no longer permanent —
  commit `c333693` (2026-11-09). `PROGRESS.md:106` still says the opposite; see
  `known-issues.md`.
