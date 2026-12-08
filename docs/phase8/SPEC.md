# Phase 8 — To-dos + habit steps (schema v5)

Behaviour references (READ-ONLY, specs only — never code):
`C:\dev\streak-plus\docs\plus` (`phase-2.md`, `REPORT-calendar.md`) and
`C:\dev\flightdeck\docs` (`PLAN.md`). This file is the Orbit spec; where
they differ, this file wins.

Phase 8 adds two things to the day tracker, in ONE additive schema
migration (v4 → v5, no existing column touched):

- **(A) To-dos** — one-line tasks with an optional due day, on Today.
- **(B) Habit steps** — a habit can be a small checklist ("2 of 4
  steps"), scored with partial credit.

Owner decisions are recorded in `docs/DECISIONS.md` (#32, #33).

---

## Beginner summary

**To-dos.** Today already answers "did I do my habits?". It could not
answer "what do I still have to do?". A to-do is one line of text — *"pay
the electricity bill"* — with an optional due date. Tap it when it is
done; it disappears from the list and folds into a "Done (3)" row you can
peek at. There are no reminders, no repeats and no notes: those belong to
a different app.

**Habit steps.** Some habits are really a checklist. "Morning routine"
is *water, stretch, teeth, meds* — four small things that together make
one habit. Until now the only options were done/not done, a number
("8 glasses") or a duration. A **steps** habit is a checklist: each day
you tick the steps you did, and Orbit shows "2/4". Two of four is worth
half a day in your statistics, but the streak only counts a day you
finished all of them — the same way a 4-of-8 glasses day does not make a
streak.

Both live on the Today tab, under the habits, behind the same "Create
new" pill.

---

## Part A — To-dos

### Where

A **"To-dos"** section on the Today tab, directly **under** the habits
list (after the "Not scheduled today" section).

### Data (schema v5)

`todos`:

| column | type | notes |
| --- | --- | --- |
| `id` | INTEGER PK autoincrement | |
| `title` | TEXT | `CHECK (length(title) BETWEEN 1 AND 120)` |
| `due_day` | TEXT NULL | `'YYYY-MM-DD'` Kathmandu day, or null |
| `done_at` | INTEGER NULL | UTC ms when ticked; null = open |
| `created_at` | INTEGER | UTC ms |
| `sort_order` | INTEGER | default 0, reserved for manual ordering |

Instants are INTEGER UTC milliseconds everywhere in Orbit, so `done_at`
follows `habits.created_at` rather than drift's `dateTime()` (which would
store seconds). Days are Kathmandu day keys (never timestamps).

### Adding

Quick-add at the top of the section: a single-line text field (1..120
characters, trimmed; the Save button is disabled until non-empty) plus an
optional **due-date chip** ("No date" → pick a day → "Mar 12" with a
clear button). Enter or the add button saves and keeps the field focused
so several to-dos can be typed in a row.

A fuller **add/edit sheet** (`TodoSheet` via `showOrbitSheet`) holds the
same fields and, in edit mode, **Delete**. It is also what the 6th
"Create new" item opens.

### Ordering

Open to-dos sort by:

1. **Overdue first** (`due_day < today`) — they carry a small coral
   **"Overdue"** chip. Coral (`alert`) is used for this and nothing else
   in the section.
2. then by due day ascending,
3. then the ones with no due day, oldest `created_at` first.

Done to-dos are not in the open list at all.

### Ticking, done, undo

- Tap the row's circle = **done** (`done_at = now`). Row pop + light
  haptic (`PopOnChange` + `HapticFeedback.lightImpact`). Tapping a done
  row again un-ticks it.
- Done to-dos collapse into an expandable **"Done (n)"** row. `n` counts
  the to-dos finished in the **last 7 days** (today inclusive:
  `done_at >= startOfDay(today - 6)`); expanding lists them with their
  done date, newest first. Older done rows stay in the database but are
  never shown.
- **Long-press = edit sheet** (title, due day, delete). Delete removes
  the row and shows an **Undo** snackbar that restores it, same id.
- Deleting a to-do is permanent otherwise; there is no archive.

### Out of scope (deliberate)

No repeats, no reminders/notifications, no notes, no priorities, no
subtasks, no categories. **To-dos are never sent to the Coach** — they
are absent from `coachContext` and from "What Coach sees". Don't add
them to any prompt or card.

---

## Part B — Habit steps

### What a steps habit is, under the hood

- `habits.kind` stays **`'count'`** (the CHECK constraint is not touched;
  changing it would need a full table rebuild).
- `habits.target` = **number of active steps** (2..10).
- The steps themselves live in `habit_steps`, one row per step.
- Per day, `habit_logs.value` = **number of steps checked that day**, so
  every existing engine rule (done = `value >= target`, heatmap, strength,
  today summary) keeps working unchanged.

Nothing in the engine needs to know "steps" except the completion rule
below — the repository keeps `habit_logs.value` in sync with the step
checkmarks.

### Data (schema v5)

`habit_steps`: `id`, `habit_id` (FK `habits.id`, cascade delete),
`title` (`CHECK (length(title) BETWEEN 1 AND 60)`), `sort_order`,
`archived_at` NULL (soft delete).

`habit_step_logs`: `id`, `step_id` (FK `habit_steps.id`, cascade),
`habit_id` (FK `habits.id`, cascade), `day` TEXT, `created_at`, with
`UNIQUE(step_id, day)`.

Foreign keys match how habits behave today: `deleteHabit` is a hard delete
that cascades `habit_logs` (and now steps + step logs); `archiveHabit` is
a soft delete that touches nothing else.

### Editor

The habit editor's kind selector gets a 4th option, **"Steps"**, next to
Check / Count / Duration. Choosing it replaces the target/unit fields
with a step list editor:

- 2..10 steps, each a text field (1..60 chars, trimmed).
- Add step, remove step, reorder (up/down arrows — no drag needed).
- Save is disabled with fewer than 2 or more than 10 named steps.
- Editing an existing steps habit loads its current steps; changing the
  kind away from Steps or deleting a habit keeps the rows (archive on the
  step, never a hard delete of history).

### Logging a day

Tapping a steps habit's Today tile opens a small sheet with one checkbox
per step for that day (a horizontal progress bar at the top). Ticking a
step writes a `habit_step_logs` row **and** rewrites `habit_logs.value`
to the new checked count **in one transaction** in the repository — a
half-written day must never be visible.

- Pop + light haptic fire **only when the last step makes the day done**,
  exactly like a count habit reaching its target.
- Un-ticking the last step removes the day's `habit_logs` row (no log =
  nothing logged), so a 0/4 day is not "logged as zero".

### Scoring (DECISION, Sira 2026-12-09)

> **Partial days count in the statistics; the streak needs a full day.**
> For **steps habits only**, completion %, strength and the heatmap use
> `min(value / target, 1)` as the day's credit: 2 of 4 = 0.5, and two
> half days are worth one full day. The **streak** counts only days with
> `value >= target`, and a pending today never breaks it. Plain
> check/count/duration habits keep their current behaviour exactly.

- Heatmap intensity is unchanged in shape: 0 = nothing, 1 = < 50%,
  2 = ≥ 50% but not done, 3 = done (a steps habit rides the existing
  count-habit rule).
- Strength is the same weighted sum; the credit for a steps day is
  `min(value/target, 1)`.
- Pending today stays out of completion and strength windows (existing
  rule, DECISIONS #16).
- **Known quirk, accepted:** editing the step list later changes
  `target`, and because scoring always uses the *current* target, past
  days are re-scored against the new count. This is the same behaviour
  the schedule editor already has (DECISIONS #17) and is not treated as a
  bug.

### Out of scope (deliberate)

Step titles are **never sent to the Coach** — habit name + numbers only,
as today. No per-step streaks, no per-step targets, no step notes.

---

## Schema v5 summary

Purely additive: three new tables (`todos`, `habit_steps`,
`habit_step_logs`), `schemaVersion` 5, one `onUpgrade` step. No existing
column, constraint or row changes. Migration test: a v4 database with
rows in **every** existing table migrates to v5 with all rows intact and
the new tables empty. Backups: a v5 backup round-trips (new tables
included) and a v4 backup still restores and then migrates to v5; restore
validation requires the v5 tables **only** when the file claims
`user_version >= 5`.

## Test plan

- `test/drift/app_database/migration_test.dart`: v4 → v5 data integrity
  (every table seeded), plus the generated schema matrix (v1..v5).
- `test/features/backup/backup_test.dart`: v5 round trip including the new
  tables; v4 backup restores and migrates; a file claiming v5 without the
  new tables is rejected.
- `tests/features/habits/habit_engine_test.dart` additions:
  table-driven steps credit (0, 1/4, 2/4, 4/4, two half days, pending
  today, NPT midnight boundary). Existing engine tests stay unchanged.
- `test/features/todos/*`: repository ordering/undo + the Today section
  widget tests.
- `test/features/habits/*`: steps repository transaction, steps sheet and
  the "2/4" tile.

## Non-goals for this phase

No coach integration, no notifications, no reminders, no widgets, no
version bump (release tooling does that), no new packages.
