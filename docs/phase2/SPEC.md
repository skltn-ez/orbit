# Phase 2 — Habits engine spec

## Beginner summary

This phase adds the *brain* that answers questions about habits — it does
**not** add any screens yet. The screens come in a later guided step.

A **habit** is something you do on a schedule ("gym Mon/Wed/Fri"). Each
day you can log a **value**: for a `check` habit the value is just 1
(done) or absent (not done); for `count`/`duration` habits it is an
amount against a `target` (e.g. 8 glasses, 30 minutes).

The engine reads a habit plus its logs and answers:

- **Is today done?** — value met the target.
- **Current streak** — how many scheduled days in a row you've done,
  counting back from the most recent scheduled day.
- **Best streak** — the longest such run ever.
- **Completion rate** — done scheduled days ÷ scheduled days in a range.
- **Heatmap** — one intensity per day for the last N weeks.

**Worked example.** Habit "Stretch" runs Mon/Wed/Fri (`scheduleMask`
Mon+Wed+Fri). Logs exist for Monday and Friday of last week, nothing on
Wednesday. On **Saturday**:

- Saturday is not a scheduled day, so it neither helps nor hurts.
- The last scheduled day is Friday — it *was* done, so the streak anchor
  is Friday.
- Counting back over scheduled days only: Fri done (1), Wed scheduled but
  not done → stop.
- **Current streak = 1. Best streak = 1.**

## Files

All engine code is **pure Dart** — no Flutter, no drift/DB imports — in
`lib/features/habits/engine/`. Providers that feed it live in
`lib/features/habits/providers/` and reuse the Phase-1
`HabitRepository` watch streams; the DB schema stays at v2 (no migration).

## Engine inputs

The engine never sees drift rows. Callers adapt them:

```dart
class HabitInfo {
  final int id;
  final String kind;        // 'check' | 'count' | 'duration'
  final int? target;        // null for check
  final int scheduleMask;   // Mon=1 .. Sun=64; 127 = daily
  final int? createdAtMs;   // UTC ms
  final int? archivedAtMs;  // UTC ms; null = active
}

class HabitLogInfo {
  final String day;         // 'YYYY-MM-DD' (Kathmandu)
  final int value;
}
```

"Today" is always a Kathmandu day key derived from the injected
`clockProvider` — the engine itself only ever sees `'YYYY-MM-DD'` strings
and pure functions of them (via `core/time/kathmandu_day.dart`).

## Rules (normative)

1. **Done**: `check` → `value >= 1`; `count`/`duration` →
   `value >= target` (missing target treated as unreachable → never done).
2. **Scheduled day**: the weekday bit is set in `scheduleMask`
   (Mon=1 … Sun=64). Unscheduled days neither break nor extend a streak.
   A log on an unscheduled day does not count toward streaks or rates.
3. **Today**: if today is done it counts; if today is scheduled but not
   yet done it does **not** break the streak — the streak anchors on the
   most recent scheduled day ≤ today that is done-relevant (today if done,
   else the latest scheduled day before today).
4. **Habit lifetime**: days before the habit started are ignored. Start
   day = `min(dayKey(createdAtMs), earliest log day)` when `createdAtMs`
   exists, else earliest log day, else today (empty habit → streak 0).
5. **completionRate(from, to)**: done scheduled days ÷ scheduled days in
   the inclusive range, ignoring days after today. Today counts only if
   already done — a pending today is left out of both numbers. Returns
   `null` when the counted range holds zero scheduled days.
6. **Archived** habits still compute their own stats; they are excluded
   only from *aggregate* views (today summary).
7. All day math via `KathmanduDay` — Asia/Kathmandu, UTC+05:45, no DST.

## Public API

```dart
// lib/features/habits/engine/habit_engine.dart

/// Is [value] enough for [habit] on a given day?
bool habitDayDone(HabitInfo habit, int value);

/// Is [dayKey] ('YYYY-MM-DD') a scheduled day for [habit]?
bool isScheduledDay(HabitInfo habit, String dayKey);

/// Streaks in scheduled days. Anchor rules per §3–§4.
({int current, int best}) habitStreaks(
  HabitInfo habit,
  Map<String, int> logsByDay,   // day key -> value
  String todayDay,
);

/// Fraction 0..1 of scheduled days done in [fromDay]..[toDay] inclusive,
/// ignoring days after [todayDay]; a pending today counts in neither
/// number. Null when no scheduled days in range.
double? completionRate(
  HabitInfo habit,
  Map<String, int> logsByDay,
  String fromDay,
  String toDay,
  String todayDay,
);

/// Heatmap cells, oldest -> newest, aligned to Mon-Sun weeks.
List<HeatmapCell> habitHeatmap(
  HabitInfo habit,
  Map<String, int> logsByDay,
  String todayDay, {
  int weeks = 12,
});

class HeatmapCell {
  final String day;       // 'YYYY-MM-DD'
  final int? intensity;   // null = unscheduled or future; else 0..3
}

/// Bundle used by habitStatsProvider.
class HabitStats {
  final int currentStreak;
  final int bestStreak;
  final bool todayDone;         // today scheduled AND done
  final bool todayScheduled;
  final double? completion7d;   // fraction, null if no scheduled days
  final double? completion30d;
  final int? strength;          // 0..100, null if no day counts
}
HabitStats computeHabitStats(
  HabitInfo habit,
  Map<String, int> logsByDay,
  String todayDay,
);

/// Decayed 0..100 consistency score, last 90 scheduled days.
/// Rule + worked example: docs/phase2/STRENGTH.md.
int? habitStrength(
  HabitInfo habit,
  Map<String, int> logsByDay,
  String todayDay,
);
```

## Heatmap intensity (exact thresholds)

Cells run from the Monday of the week `weeks-1` before today's week,
through today — complete past weeks plus the current partial week.
Each cell carries its `day` key so the UI can compute the weekday column.

- `intensity == null` — unscheduled day **or** a future day (UI dims it).
- `0` — scheduled day, not done.
- `1` — done-partial: `0 < value/target < 0.5` (count/duration only).
- `2` — half-or-more: `0.5 <= value/target < 1.0` but not done.
- `3` — done: `value >= target` (check habits: `value >= 1`).

## Providers (`lib/features/habits/providers/`)

Built on `HabitRepository` watch streams + `clockProvider`:

- `habitStatsProvider(habitId)` → `StreamProvider.family<HabitStats?, int>`
  — current/best streak, todayDone, completion 7d/30d, strength (shown as
  "Strength 87" on the detail stats row, `-` when unscored). Works for
  archived habits too (their own stats stay computable).
- `habitHeatmapProvider((habitId, weeks))` → family stream of cells.
- `todayHabitsSummaryProvider` → `{scheduled, done}` counts over active
  (non-archived) habits scheduled today.

## Test plan

- Engine (table-driven, fixed day keys): every rule above — empty logs,
  single day, gaps, unscheduled-day bridging, today done vs not-done,
  best > current, count/duration below/at/above target, archived habit
  stats, mask 127 and single-day masks, range with 0 scheduled days →
  null, heatmap thresholds and week alignment.
- Timezone: NPT midnight — 23:59 vs 00:00 Kathmandu, and UTC instants
  18:15Z/18:20Z that fall on different NPT calendar days.
- Providers: in-memory drift DB + overridden `clockProvider`; insert
  logs, assert streams update; isolated DB per test, awaited teardown.
