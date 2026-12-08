# Phase 2b — habit screens spec

UI on top of the Phase-2 engine. No schema change (stays v2), no engine
rule changes — widgets only *read* `habitStatsProvider`,
`habitHeatmapProvider`, `todayHabitsSummaryProvider` and the new
`todayHabitBoardProvider`. All "today" comes from `clockProvider` +
`KathmanduDay`.

Design: Blocks system — dark ground, lilac `habit` owns habits, `alert`
coral only for destructive actions, Plus Jakarta Sans, existing tokens
only (`OrbitColors/Text/Space/Radius`, `Block`, `OrbitCard`, `AddFab`).

## Screens & states

### Today tab — habits section (`features/today/ui/today_screen.dart`)

Replaces the Phase-0 empty scaffold; keeps title row + settings gear.

- **Header block** (lilac `Block`): label "Habits done", number
  "X of Y", progress = done/scheduled, driven by
  `todayHabitsSummaryProvider`. Hidden when there are no active habits.
- **"Manage"** text button next to the header → `/habits/manage`.
- **Scheduled today**: active habits whose `scheduleMask` includes today,
  in `sortOrder` order (from `todayHabitBoardProvider`). Each row
  (`HabitTile` in an `OrbitCard`):
  - name (`row-title`), streak (`flame` icon + current streak number,
    `muted` when 0), and value/target caption for count/duration
    ("3 / 8 glasses", "45 / 30 min" — real value even above target).
  - `check`: tap toggles — writes log value 1 or deletes today's log.
  - `count`: tap = +1 on today's value; long-press opens the log sheet
    to set an exact value.
  - `duration`: tap opens the log sheet for minutes.
  - Light haptic when a habit becomes done.
  - Tapping the name opens `/habit/:id` (detail).
- **"Not scheduled today"**: collapsed section (tap to expand) listing
  other active habits; rows log exactly like scheduled ones (logs on
  unscheduled days are allowed but don't affect streaks — SPEC rule 2).
- **Empty state** (zero active habits): one friendly line +
  "Add your first habit" button → `/habit/new`.

### Log sheet (`features/habits/ui/habit_log_sheet.dart`)

Bottom sheet used by Today rows, count long-press, duration tap, and
heatmap cell taps. Shows habit name + day. Contents by kind:

- `check`: "Mark done" / "Clear" buttons.
- `count`/`duration`: numeric field (minutes for duration, unit label
  for count) + Save / Clear / Cancel. Clear deletes the day's log.
- Save writes via `upsertHabitLog`; Clear via `deleteHabitLog`.

### Add/Edit habit (`features/habits/ui/habit_form_screen.dart`)

Route `/habit/new` and `/habit/:id/edit`. Fields:

- Name: required, trimmed, max 40 chars.
- Kind: three chips — Check / Count / Duration.
- Target + unit: required for count/duration, integer > 0; unit optional
  free text (e.g. "glasses", "min").
- Schedule: 7 day chips Mon..Sun (at least one required) + quick
  presets "Every day" (127) and "Weekdays" (Mon–Fri = 31).
- Save disabled until valid. Edit mode prefills; shows helper line
  "Past streaks are recalculated with the new schedule." when the mask
  differs; Archive button (confirm dialog, coral) → archive + pop.

### Habit detail (`features/habits/ui/habit_detail_screen.dart`)

Route `/habit/:id`. Consumer of `habitStatsProvider` +
`habitHeatmapProvider((habitId, weeks: 12))`:

- Stats row: current streak, best streak, strength (`0..100`, lilac,
  `null` → "-"), completion 7d/30d as whole percents (`null` → "-").
  Strength rule: `docs/phase2/STRENGTH.md`.
- Heatmap: Mon–Sun rows × week columns, lilac intensity 0–3 per SPEC;
  null cells dimmed (`hairline`). Cells tappable when the day is not in
  the future and not before the habit's start — opens the same log
  sheet; edits update stats live.
- Overflow menu (top right): Edit → `/habit/:id/edit`, Archive (confirm).

### Manage habits (`features/habits/ui/manage_habits_screen.dart`)

Route `/habits/manage`. Active habits in a `ReorderableListView`
(drag handle) — reorder persists `sortOrder` via a new
`HabitRepository.reorderHabits` (batch sortOrder = index). "Archived"
section at the bottom lists archived habits with an Unarchive button.

## Router additions (I own `lib/app/router.dart`)

Pushed on top like `/settings`: `/habit/new`, `/habits/manage`,
`/habit/:id`, `/habit/:id/edit`. `/habit/new` and `/habits/manage`
declared before `/habit/:id` so they aren't swallowed by the param.

## Widget test plan

In-memory drift DB + overridden `clockProvider`, `OrbitApp(router:
buildOrbitRouter())` harness:

- empty state shows "Add your first habit"; add habit via form → row
  appears on Today.
- check toggle updates "X of Y" and streak flame.
- count +1 tap and exact-value sheet; duration sheet; above-target
  value text ("45 / 30 min").
- unscheduled habit lands in collapsed section, expandable, still logs.
- archive removes from Today + summary; unarchive restores (via Manage).
- edit schedule changes mask; helper text visible in edit mode.
- detail screen shows stats + heatmap; tapping a past cell opens sheet
  and updates stats.
- form validation: empty name, missing target, no days → Save disabled.
- manage screen reorder persists order.
