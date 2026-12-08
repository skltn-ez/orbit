# Phase 3 — Fuel (food calories + weight) spec

Behaviour references (READ-ONLY): `C:\dev\streak-plus\docs\plus`,
`C:\dev\flightdeck\docs`. This file is the Orbit spec; where they differ,
this file wins.

## Beginner summary

The **Fuel** tab answers two questions every day: *"how many calories have
I eaten, and how many do I have left?"* and *"what does my weight look
like over time?"*

You log food as small entries — a name, which meal it was, and how many
calories. Orbit adds up the entries for the selected day and compares
them to your daily target (a number you set once in Settings). You can
also log your weight once a day; Orbit keeps a little chart and tells you
whether you're going up or down versus a week or a month ago.

Worked example: your target is **2,000 kcal**. You log "Poha — breakfast
— 350 kcal" and "Dal bhat — lunch — 650 kcal". The card shows
**1,000 eaten / 2,000 target**, **1,000 left**, and the bar is half full.
If you then log a 1,200 kcal snack the card shows **2,200 eaten** and
**200 over** in coral — going over is allowed, it's just highlighted.

## Schema: stays v2 — NO migration

Everything Phase 3 needs already exists from Phase 1:

- `food_entries`: `day`, `meal` ('breakfast'|'lunch'|'snack'|'dinner'),
  `name`, `kcal`, optional `proteinG`/`carbsG`/`fatG`, `createdAt`.
- `weight_entries`: `day` UNIQUE, `weightGrams` (integer grams).
- `profile` (single row id=1): `kcalTarget`, `proteinTargetG`.

No new columns, no new tables, no migration. DECISIONS will record this.

## Engine (`lib/features/fuel/engine/fuel_engine.dart`)

Pure Dart — no Flutter, no drift, no clock. Inputs are plain snapshots;
providers adapt drift rows. All day math on `'YYYY-MM-DD'` Kathmandu day
keys. `today` is always passed in by the caller.

```dart
class FoodEntryInfo {
  final String day;        // 'YYYY-MM-DD'
  final String meal;       // breakfast|lunch|snack|dinner
  final String name;
  final int kcal;          // 1..5000 enforced at the UI/repo boundary
  final double? proteinG, carbsG, fatG;
}

class WeightEntryInfo { final String day; final int weightGrams; }

class KcalDayStats {       // per-day rollup for the card
  final int eaten;         // sum of kcal
  final int? target;       // null = no target set
  final int? remaining;    // target - eaten; negative = over; null if no target
}
```

### Functions

- `kcalForDay(List<FoodEntryInfo> entries, String day)` → `KcalDayStats`
  (eaten = sum; remaining = target − eaten when target set).
- `averageKcal(List<FoodEntryInfo> entries, String fromDay, String toDay,
  String todayDay)` → `double?` — mean kcal over days in range that HAVE
  entries and are ≤ today. Days with no entries do NOT count as zero.
  Range with zero logged days → `null`.
- `onTargetDays(List<FoodEntryInfo> entries, int targetKcal,
  String fromDay, String toDay, String todayDay)` → `int` — count of days
  ≤ today with entries whose kcal is within **±10%** of target
  (`|kcal − target| ≤ target * 0.10`, inclusive both ends). Documented
  threshold; the card's week strip uses it.
- `latestWeight(List<WeightEntryInfo> entries)` → `WeightEntryInfo?`.
- `weightOnOrBefore(List<WeightEntryInfo> entries, String day)` →
  `WeightEntryInfo?` — most recent weigh-in on/before `day`.
- `weightChangeGrams(List<WeightEntryInfo> entries, String todayDay,
  int daysAgo)` → `int?` — latest weigh-in minus the weigh-in nearest to
  `todayDay − daysAgo` **within ±3 days** of that reference day (the
  "near" window; nearest wins, earlier day wins ties). `null` when either
  side is missing. Sign: positive = gained.
- `weightSeries(List<WeightEntryInfo> entries, String fromDay,
  String toDay)` → `List<WeightPoint>` sorted by day — every weigh-in in
  range (one per day by UNIQUE constraint).
- `movingAverageGrams(List<WeightPoint> series, {int window = 7})` →
  `List<double?>` aligned to `series` — trailing mean of up to `window`
  points ending at each index; `null` before the first point.
- `minMaxGrams(List<WeightPoint> series)` → `(int? min, int? max)` —
  `null`s when the series is empty.

## Providers (`lib/features/fuel/providers/fuel_providers.dart`)

Built on `FuelRepository`/`ProfileRepository` watch streams +
`clockProvider`. Combine streams with the `_combineLatest` pattern from
`habit_providers.dart` — never `asyncExpand` on drift watch streams
(DECISIONS #18). Export a small local copy or move the helper to a shared
spot; do not change habit providers' behaviour.

- `profileProvider` → `StreamProvider<ProfileData?>`.
- `fuelDayProvider(String day)` → `StreamProvider.family<FuelDay, String>`
  where `FuelDay { List<FoodEntry> entries (newest first), int eatenKcal,
  int? kcalTarget, int? proteinTargetG, WeightEntry? weight }` — combines
  `watchFoodEntries(day:)`, `watchProfile()`, and today's weight lookup.
- `fuelWeekStatsProvider` → combines all food entries (bounded: last 40
  days is enough for the 7-day avg + on-target strip) + profile + clock →
  `{ averageKcal7d, onTargetDays7d, onTargetDays30d }` style bundle. Keep
  it simple: compute for trailing 7 and 30 day windows.
- `weightDashboardProvider` → all weight entries → `{ latest,
  change7dGrams, change30dGrams, series30d (day+grams), ma30d,
  min30dGrams, max30dGrams }`.
- `recentFoodsProvider` → last **8 distinct** entries for quick re-add.
  Distinct key = `(meal, name, kcal)`; most recent first (DECISIONS).

All "today" via `KathmanduDay.dayKey(clock())`.

## Screens

### Fuel tab (`features/fuel/ui/fuel_screen.dart`)

Replaces `EmptyTabScaffold`. Yellow `food` is the area colour; `alert`
coral ONLY for the "over target" state.

- **Day header**: selected day label ("Today", "Yesterday", or the date),
  ‹ prev / next › arrows; next is disabled on today (no future days);
  a "Today" chip jumps back when viewing a past day.
- **Kcal card** (`OrbitCard`, food-yellow accents): big "Eaten / Target"
  numbers, "X left" or "X over" (over → coral text), thin progress bar
  (cap fill at 100%, over shows full + coral). Tap card body → nothing;
  a small "Set target"/"Edit target" text button opens the target sheet.
  No target → card shows prompt text + button instead of numbers.
- **Entries list**: that day's food entries, newest first — name, meal
  chip, kcal; optional macro caption when present ("P 12g · C 40g · F 8g").
  Each row: tap → edit sheet; trailing popup/edit → delete with **undo
  snackbar** (re-inserts the same row).
- **Add food**: `AddFab` (food colour) → bottom sheet: name (required,
  ≤40), meal selector (4 chips), kcal (required int 1..5000), optional
  protein/carbs/fat grams. "Recent" row of up to 8 chips above the form —
  tap fills the fields for one-tap save.
- **Weight card** (`OrbitCard`): today's weight in kg (1 decimal, e.g.
  "72.4 kg") or "Log weight" button; change vs 7d/30d captions
  ("−0.4 kg vs 7d ago"); small 30-day CustomPainter line chart of daily
  weights + 7-day moving average. Tap card → weight history screen.
- **Empty states**: no entries → "No food logged for this day."; no
  weight ever → weight card still shows "Log weight".

### Weight history (`features/fuel/ui/weight_screen.dart`)

Route `/fuel/weight`. 30 / 90 / All toggle (segmented), bigger
CustomPainter chart (same painter, more room), min/max caption, list of
all weigh-ins newest first with edit (same sheet as log) and delete
(with undo snackbar).

### Kcal target

Editable from **Settings** (new "Daily calorie target" row → number
sheet, integer 1..5000, empty clears) and from the kcal card's
"Set/Edit target" button. Both write `profileRepository.saveProfile` —
**must preserve existing profile fields** (saveProfile replaces the row;
read current profile first and pass every field through).

## Validation rules (enforced in sheets + repository boundary)

- Food: name required ≤40 chars; meal one of the 4; kcal integer 1..5000;
  macros optional ≥0.
- Weight: kg input accepts "72.4" → 72400 g; range 20.0–300.0 kg; one
  weigh-in per day — saving again **replaces** that day's row.
- Kcal target: integer 1..5000 or empty = no target.

## Tests

- Engine: table-driven — kcal sums, remaining negative, 7d avg skipping
  empty days + null case, ±10% on-target boundary (exactly 10% counts),
  latest/onOrBefore, weightChange ±3-day window (nearest, tie→earlier,
  missing→null), moving average alignment, min/max empty, NPT midnight
  cases (23:59 vs 00:00 Kathmandu; 18:15Z–18:20Z UTC straddles).
- Providers: in-memory DB + fixed clock; insert entries, assert stream
  updates (use the unmount+pumpAndSettle teardown pattern).
- Widget tests: add/edit/delete food incl. undo; recent chip re-add;
  over-target display; no-target prompt; day nav (no future, Today jump);
  weight log + same-day replace; weight validation rejects 15 kg / 400 kg;
  chart renders with 0 / 1 / many points; settings target change updates
  the card.
- Task 1 first: try `tester.runAsync(() => db.close)` teardown; keep the
  leak workaround only if it truly cannot work (DECISIONS).

## Out of scope (later phases)

No barcode, no food database, no AI/coach, no "day complete" marking, no
water tracking, no macro targets UI beyond display, no Streak+ import.
