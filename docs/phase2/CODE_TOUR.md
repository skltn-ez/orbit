# Phase 2 code tour — the habits engine and screens

Plain-English walkthrough of the code that powers habits in Orbit. Read top
to bottom; each section says what a piece does, shows a tiny example with
real numbers, and ends with a "try it" question (answer hidden below it —
cover the line and guess first).

Big picture: three layers.

1. **Engine** (`lib/features/habits/engine/habit_engine.dart`) — pure math.
   No database, no Flutter widgets, no clock. You feed it a habit, its
   logs, and "today"; it gives back streaks, percentages and heatmap cells.
2. **Providers** (`lib/features/habits/providers/habit_providers.dart`) —
   Riverpod streams that watch the database and re-run the engine whenever
   a habit or log changes.
3. **Screens** (`lib/features/habits/ui/`) — widgets that read those
   providers and write logs back through the repository.

---

## Part 1 — the small helpers at the top of habit_engine.dart

Before any streak math, the engine needs three tiny utilities to do calendar
arithmetic on `'YYYY-MM-DD'` day keys. Using day keys (plain text dates)
instead of `DateTime` objects means the phone's own timezone can never
skew a result — every day is already "Kathmandu time" by the time it
reaches the engine.

### `_dateOf(dayKey)` and `_keyOf(date)`

`_dateOf` turns `'2026-03-11'` into a `DateTime`; `_keyOf` turns a
`DateTime` back into `'2026-03-11'`. They are private (the leading `_`),
so only this file uses them. The engine only ever adds/subtracts whole
days, so time-of-day and timezones inside `DateTime` never matter here.

Example: `_keyOf(DateTime(2026, 3, 11))` → `'2026-03-11'`.

### `addDays(dayKey, n)`

Adds `n` calendar days to a day key; `n` can be negative.

```dart
addDays('2026-03-11', -1)  // '2026-03-10'
addDays('2026-03-31', 1)   // '2026-04-01'  (month rolls over)
addDays('2024-02-28', 1)   // '2024-02-29'  (leap year works)
```

### `weekdayOf(dayKey)` and `mondayOfWeek(dayKey)`

`weekdayOf` returns Mon=1 … Sun=7 — the same numbering Flutter's
`DateTime.weekday` uses.

`mondayOfWeek` walks backwards to the Monday of that week:

```dart
mondayOfWeek('2026-03-11')  // Wednesday -> '2026-03-09' (the Monday)
```

> **Try it:** what is `weekdayOf('2026-03-11')`?
>
> <details><summary>Answer</summary>
> 3 — March 11 2026 is a Wednesday, and Wednesday is the 3rd day of the
> Dart week convention (Mon=1, Tue=2, Wed=3).
> </details>

---

## Part 2 — the data snapshots: `HabitInfo`, `HabitLogInfo`, `HeatmapCell`

The engine never sees the database's `Habit`/`HabitLog` rows directly.
Instead the providers convert each row into a tiny plain-Dart snapshot:

- **`HabitInfo`** — id, `kind` (`'check'` / `'count'` / `'duration'`),
  `target` (the goal amount, null for check habits), `scheduleMask`,
  `createdAtMs`, `archivedAtMs`.
- **`HabitLogInfo`** — one day (`'YYYY-MM-DD'`) and one integer `value`
  (check-offs count as 1, counts/durations store the real amount).
- **`HeatmapCell`** — a day key plus `intensity` (0–3, or `null` for
  "don't draw this").

Keeping the engine on plain snapshots is what makes it testable with no
Flutter and no database — the tests just build `HabitInfo` objects by
hand.

---

## Part 3 — `habitDayDone(habit, value)` — "did this day count?"

The simplest rule in the file: is a logged value enough to count the day
as done?

```dart
bool habitDayDone(HabitInfo habit, int value) {
  if (habit.kind == 'check') return value >= 1;
  final target = habit.target;
  if (target == null) return false;
  return value >= target;
}
```

- A **check** habit is done at value ≥ 1 (one tap = done).
- A **count**/**duration** habit is done when value ≥ `target`.
- If a count/duration habit somehow has no target, it can never be done.

Example: a duration habit "Read" with target 30 — value 30 → true,
value 29 → false, value 45 → true (above target still counts).

---

## Part 4 — `isScheduledDay(habit, dayKey)` — the bitmask

Each habit stores its weekly schedule as one integer where each bit is a
day:

| Bit value | Day    |
|-----------|--------|
| 1         | Mon    |
| 2         | Tue    |
| 4         | Wed    |
| 8         | Thu    |
| 16        | Fri    |
| 32        | Sat    |
| 64        | Sun    |

```dart
bool isScheduledDay(HabitInfo habit, String dayKey) {
  final bit = 1 << (weekdayOf(dayKey) - 1);
  return (habit.scheduleMask & bit) != 0;
}
```

`weekdayOf` gives Mon=1…Sun=7, so `weekdayOf - 1` is 0…6 and
`1 << n` picks that day's bit. `&` is Dart's bitwise AND: the result is
non-zero only when that bit is set in the mask.

Worked example — **Mon/Wed/Fri = 1 + 4 + 16 = 21**. For a Friday
(`weekdayOf` = 5, bit = `1 << 4` = 16): `21 & 16 = 16 ≠ 0` → scheduled.
For a Tuesday (bit 2): `21 & 2 = 0` → not scheduled. "Every day" is
`1+2+4+8+16+32+64 = 127`.

> **Try it:** a habit has mask 6 (Tue+Wed). Is Thursday scheduled?
>
> <details><summary>Answer</summary>
> Thursday is weekday 4 → bit `1 << 3` = 8. `6 & 8 = 0` → not scheduled.
> </details>

---

## Part 5 — `_startDay` — where counting begins

Streaks must not count days before the habit existed. `_startDay` picks
the **earliest** of two dates:

1. the day the habit was created (`createdAtMs` converted to a Kathmandu
   day key), and
2. the earliest log day found in the logs.

"Earliest" matters: a log on a day *before* `createdAt` (possible after a
Streak+ import, or a clock fix) is still evidence the habit was alive, so
we honour it.

Returns `null` when there is no creation time and no logs — a brand-new
habit has no start, and every stats function returns zeros/`null`s.

---

## Part 6 — `_countsDone` — the shared "this day counts" gate

Every streak/rate/heatmap decision funnels through this private helper.
A day only counts as done when ALL of these hold:

- it is not in the future (`day <= today`),
- it is on/after the start day,
- it is a scheduled day,
- it has a log, and
- the log meets the target (`habitDayDone`).

This single gate is why unscheduled-day logs never inflate streaks
(SPEC rule 2).

---

## Part 7 — `habitStreaks(habit, logs, todayDay)` — current & best

Returns `(current, best)` — both measured in **scheduled days**, not
calendar days.

**Best streak** is a forward scan from `startDay` to `today`: walk every
day, skip unscheduled days entirely, and for each scheduled day either
extend the current run (done) or reset it to 0. The largest run seen is
`best`.

Example: Mon/Wed/Fri habit, logs on Mon+Fri, today Saturday.
Scheduled days scanned: Mon(done, run=1), Wed(not done, run=0),
Fri(done, run=1) → `best = 1`.

**Current streak** uses an *anchor*:

- If today is scheduled **and** done → anchor = today (today counts).
- Otherwise → anchor = the most recent scheduled day *before* today
  (today pending does not break the streak — SPEC rule 3).

Then it walks **backwards** from the anchor: for each scheduled day it
requires done, stops at the first scheduled-but-not-done day, and skips
unscheduled days silently.

Same example, today Saturday not scheduled: most recent scheduled day
before today is Friday — done → count back: Fri done (1), Wed not done →
stop. `current = 1`.

> **Try it:** Mon/Wed/Fri habit logged Mon, Wed, Fri; today is Saturday.
> What are current and best?
>
> <details><summary>Answer</summary>
> current = 3 (Fri→Wed→Mon all done, counting back), best = 3 (same run
> was the longest in the scan).
> </details>

---

## Part 8 — `completionRate(habit, logs, from, to, today)`

"Of the scheduled days in this range, what fraction were done?" Returns
a fraction 0..1, or `null` when the range contains zero scheduled days
(the UI shows `-` instead of dividing by zero).

Rules baked in:

- days after `today` are ignored (`break`),
- days before `startDay` are skipped,
- unscheduled days are skipped,
- **a pending today is excluded from BOTH numerator and denominator**
  (SPEC rule 5, fixed in v0.3.1) — today only counts once it's done.

Example: last 7 days contain 3 scheduled days; 2 are done, today is
scheduled but not yet done → scheduled=2, done=2 → returns `1.0`, not
`0.67`. If today were done too → `3/3 = 1.0` as well; if only one of the
two past days was done → `1/2 = 0.5`.

---

## Part 9 — `habitHeatmap(habit, logs, today, weeks: 12)`

Builds the flat list of cells for the detail screen's 12-week grid.

- Starts at the Monday of the week `weeks-1` weeks ago, ends at today —
  so it always covers complete past weeks plus the current partial week.
- Each cell gets an intensity:
  - `null` → unscheduled, future, or before the habit started (UI dims it),
  - `0` → scheduled but no/insufficient log,
  - `1` → count/duration below 50% of target,
  - `2` → count/duration at 50–99% of target,
  - `3` → done (check logged, or value ≥ target).

Example: duration habit target 30; a day logged 10 → `10/30 = 0.33` →
intensity 1; logged 20 → `0.67` → intensity 2; logged 30 → intensity 3.

> **Try it:** check habit, no log today, today is scheduled. What
> intensity does today's cell get?
>
> <details><summary>Answer</summary>
> 0 — scheduled, not in the future, on/after start, but no log → the
> "scheduled but not done" case.
> </details>

---

## Part 10 — `computeHabitStats` — the bundle

One call that runs the pieces above and returns a `HabitStats`:

- `currentStreak`, `bestStreak` — from `habitStreaks`,
- `todayDone` — today scheduled AND logged AND target met,
- `todayScheduled` — today is on the schedule at all,
- `completion7d` / `completion30d` — `completionRate` over the last
  7 / 30 days (each may be `null`).

The detail screen shows all of these; the Today tile only needs
`todayDone` plus today's log value.

---

## Part 11 — the providers: turning DB rows into engine inputs

`habit_providers.dart` is the glue. Three ideas:

### `_toInfo(habit)` and `_logsByDay(logs)`

Convert drift rows into `HabitInfo` / `Map<day, value>` — the exact shapes
the engine wants.

### `_combineLatest(streamA, streamB, combine)`

The stats need TWO live inputs at once: the habit list (to find the habit)
and that habit's logs. Drift streams never "finish" — they emit forever —
so the obvious tool, `Stream.asyncExpand`, does NOT work here: it waits
for the outer stream to complete before reading the inner one, which never
happens. `_combineLatest` instead subscribes to both streams and emits
`combine(a, b)` whenever either one produces a new value, once both have
emitted once.

### The providers themselves

- **`allHabitsProvider`** — every habit including archived (Manage and
  detail screens need archived rows too).
- **`habitLogsProvider(habitId)`** — all logs for one habit.
- **`habitStatsProvider(habitId)`** — `_combineLatest(habits, logs)` →
  `computeHabitStats(...)`; `null` if the habit doesn't exist. Archived
  habits still get stats (SPEC rule 7).
- **`habitHeatmapProvider((habitId, weeks))`** — same combine →
  `habitHeatmap(..., weeks: weeks)`.
- **`todayHabitBoardProvider`** — `_combineLatest(habits, today's logs)` →
  a `TodayHabitBoard` with active habits split into `scheduled` /
  `unscheduled` plus today's logs keyed by habit id.
- **`todayHabitsSummaryProvider`** — same combine →
  `TodayHabitsSummary(scheduled: Y, done: X)` — the "X of Y done" header.

Every provider reads `clockProvider` once and derives `today` via
`KathmanduDay.dayKey(clock())` — never `DateTime.now()` — so tests can
freeze time by overriding the clock.

> **Try it:** you archive a habit. Which providers update, and which
> don't?
>
> <details><summary>Answer</summary>
> `allHabitsProvider`, `todayHabitBoardProvider` and
> `todayHabitsSummaryProvider` all re-emit (archived habits leave the
> Today lists). `habitStatsProvider`/`habitHeatmapProvider` re-emit too
> but still return stats — archived habits keep their history computable.
> </details>

---

## Part 12 — a tap on Today, end to end

What actually happens when you tap a check habit's circle on the Today
tab:

1. **Widget** — `HabitTile` sees the tap, calls
   `habitRepositoryProvider.upsertHabitLog(habitId, day: today, value: 1)`
   (or `deleteHabitLog` if it was already done — tap toggles).
   For count/duration the tile instead opens `HabitLogSheet`, a bottom
   sheet with a number field; Save calls the same repository methods.
2. **Repository** — writes/deletes the row in the drift `habit_logs`
   table (one row per habit+day, enforced by a UNIQUE constraint).
3. **Drift** — the table change notifies every watch stream on
   `habit_logs`.
4. **Providers** — `todayHabitBoardProvider` and
   `todayHabitsSummaryProvider` re-emit: the tile flips to done and the
   header's "X of Y" ticks up. `habitStatsProvider` re-emits too, so the
   streak flame updates — all without the widget doing any math.
5. **Haptic** — a light `HapticFeedback.lightImpact()` fires on the
   completing tap only.

The detail screen works the same way in reverse: tapping a past heatmap
cell opens the same `HabitLogSheet` for THAT day (not today), the write
flows through the same repository, and the stats/heatmap streams repaint
the grid live.

---

## Where to look next

- Rules and edge cases: `docs/phase2/SPEC.md`
- Screen-by-screen spec: `docs/phase2/SCREENS.md`
- Engine tests (every rule, table-driven):
  `test/features/habits/habit_engine_test.dart`
- Widget tests (add/toggle/archive/detail flows):
  `test/features/habits/habit_screens_test.dart`
