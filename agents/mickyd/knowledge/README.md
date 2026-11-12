# mickyd knowledge — index

One file per topic, every claim sourced (`path:line`, commit SHA, or command
output). An unsourced claim is deleted, not kept.

Filled in phase 1. Planned files:

| file | holds |
| --- | --- |
| `architecture.md` | three-column `NavigationSplitView`, vault model, FSEvents watching, background tag/wikilink indexing, per-note caches, `macd-note://` preview links |
| `vault-contract.md` | what MacD promises an Obsidian vault: frontmatter properties, `[[wikilinks]]` incl. aliases and `#heading`, autosave debounce, never triggering an iCloud download storm |
| `build-and-sign.md` | `Scripts/build.sh` flags and defaults, XcodeGen, entitlements, the ad-hoc vs keychain identity path, `~/OpenCode/signing.md` |
| `testing.md` | what `MacDTests/` covers, what it does not, what a green gate does and does not prove |
| `decisions.md` | append-only: dated decisions with reasons and what they rule out |
| `known-issues.md` | live-preview edge cases, marker hiding, list rendering, iCloud eviction behaviour — each with a commit or issue reference |
