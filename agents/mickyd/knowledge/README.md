# mickyd knowledge — index

One file per topic, every claim sourced (`path:line`, commit SHA, or command
output). An unsourced claim is deleted, not kept.

Filled in phase 1 (2026-11-11). Files:

| file | holds |
| --- | --- |
| `architecture.md` | scenes, three editor modes, concurrency, FSEvents watching, editor internals, vault model, wikilink scheme |
| `vault-contract.md` | frontmatter, tags, wikilinks, autosave, external edits, iCloud skipping, Trash deletion |
| `build-and-sign.md` | `Scripts/build.sh` defaults and flags, what the gate does, the three signing paths, entitlements, verifying a bundle |
| `testing.md` | what `MacDTests/` asserts, what is only measured, what a green gate proves and does not |
| `decisions.md` | append-only: dated decisions with reasons and what they rule out |
| `known-issues.md` | stale `PROGRESS.md` claims (24 commits behind), live-preview fragility, gate dirtying the tree, warnings, perf tests |

Every claim carries a `path:line`, commit SHA or command. If a citation is wrong,
fix it — do not soften the claim.
