# MacD — Reminders Mode Roadmap

Companion to `docs/reminders-mode.md` (v1 spec). Tracks brainstormed features
and milestone plans. v1 (MVP) shipped on branch `feature/reminders-mode`.

## v1 (shipped)

- WindowGroup "reminders", menu bar + ⌥⌘R entry
- Due now / Upcoming / (optional) Completed sections
- Done, Snooze (1h), enable toggle, open note, new reminder
- Front-matter `reminders:` list store (Option A), parse/serialize round trip
- Per-vault settings: reminders file, new-reminder folder, show-completed, keep-on-top
- File watching refresh, auto-create `Reminders.md`

## v1.1 (next milestone)

Goal: make it a daily-driver. Scope:
1. **Quick-add** — global hotkey + menu bar entry that creates a reminder from
   a single text field, with smart defaults (schedule inferred from keywords).
2. **Today view** — combined due + upcoming-today list, optimized for morning
   triage; default view on open.
3. **Undo** — ⌘Z for last Done / Snooze / delete / toggle.
4. **Menu bar badge** — due count on the menu bar icon.
5. **Notifications (v2 from spec)** — local notifications at due time with Done /
   Snooze actions, quiet hours, daily digest.

## v1.2 (candidate)

- Inline editing of title/recurrence in the row
- Swipe gestures (right = Done, left = Snooze) with haptics
- Natural-language recurrence input ("every weekday at 9am")
- Lists/tags grouping + filter chips
- All-day reminders (`time: null`)
- Multiple times per day

## v1.3 (candidate)

- Calendar month view with due counts
- Pinning / favorites
- Color labels / icons
- Progress & streaks
- Skip / complete-for-previous + catch-up policy toggle
- End-after-N (count-based) recurrence

## Later / maybe

- Tag-driven reminders (notes tagged `#reminder` auto-appear)
- `@due(...)` tokens in any note surfaced here
- Drag a note onto the window to convert to reminder
- Templates for new reminders
- Apple Reminders import/export
- Calendar sync (read-only)
- Shortcuts / App Intents + `macd://` URL scheme
- Desktop widget (due count)
- Conflict handling / 3-way merge on concurrent edits
- Archive section for completed one-offs
- Export to PDF

## Open questions

- Should reminders live in one file (current) or optionally per-folder? Keep
  one file per vault for v1.x; revisit if users want lists as folders.
- Notification permission timing: prompt on first reminder with `notify: true`
  (not at launch) — decided.
- Late completion advances from `now` (decided).
