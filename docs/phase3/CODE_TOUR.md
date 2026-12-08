# Phase 3 code tour — Fuel (calories + weight)

Plain-English walkthrough of the Fuel feature, same style as
`docs/phase2/CODE_TOUR.md`. Three layers again: pure-Dart **engine** →
Riverpod **providers** → **screens**.

Big picture: the Fuel tab answers "how many calories have I eaten, and
how many are left?" plus "how is my weight trending?". Everything is
built on tables that already existed since Phase 1 — **no schema change
was needed** (`food_entries`, `weight_entries`, `profile`).

---

## Part 1 — the engine (`lib/features/fuel/engine/fuel_engine.dart`)

Pure Dart, no Flutter, no database, no clock — same rules as the habits
engine. You hand it lists of `FoodEntryInfo` / `WeightEntryInfo` snapshots
and `'YYYY-MM-DD'` Kathmandu day keys, and it hands back numbers.

### The snapshots

- **`FoodEntryInfo`** — one logged item: `day`, `meal`, `name`, `kcal`,
  optional macro grams.
- **`WeightEntryInfo`** — one weigh-in: `day`, `weightGrams` (integer
  grams — "72.4 kg" is stored as `72400`, no float drift).
- **`KcalDayStats`** — the card's numbers: `eaten`, `target`,
  `remaining` (negative = over).
- **`WeightPoint`** — one dot on the chart: `day` + grams.

### Day-key helpers: `addDays`, `dayRange`

Same idea as the habits engine — calendar math on text dates, immune to
timezones. `addDays('2026-03-31', 1)` → `'2026-04-01'`;
`dayRange` yields every day from A to B inclusive.

> **Try it:** what does `addDays('2026-03-11', -7)` return?
>
> <details><summary>Answer</summary>
> `'2026-03-04'` — one week earlier (Wednesday to Wednesday).
> </details>

### `kcalForDay(entries, day, targetKcal:)` — the card's math

Sums kcal for one day and computes what's left.

```dart
kcalForDay(entries, '2026-03-11', targetKcal: 2000)
// eaten = 350 (Poha) + 650 (Dal bhat) = 1000
// remaining = 2000 - 1000 = 1000
```

If you log a 1,200 kcal snack too: eaten 2,200, remaining **−200** — the
minus sign is how the UI knows to show "200 over" in coral.

No target set → `target` and `remaining` are `null`, and the card shows
the "Set target" prompt instead of numbers.

### `averageKcal(entries, from, to, today)` — "typical day"

Mean kcal over days **that have entries** in the range. Crucial rule:
unlogged days do NOT count as zero — if you only logged Monday and
Wednesday, the average is over 2 days, not 7.

Example: Mon 1500, Wed 2000, nothing else → `(1500+2000)/2 = 1750`.
No logged days at all → `null` (the UI hides the caption rather than
showing "0 kcal average"). Days after `today` are ignored.

### `onTargetDays(entries, target, from, to, today)` — consistency count

Counts days whose total kcal lands within **±10%** of the target,
inclusive. For target 2000 that's the window **1800–2200**.

Example: Mon exactly 1800 → counts; Wed 2201 → doesn't; a day with two
entries 1000 + 1000 sums to 2000 first, then counts as one on-target day.

### `latestWeight` / `weightOnOrBefore` — finding weigh-ins

`latestWeight` = the weigh-in with the biggest day key. `weightOnOrBefore`
= most recent one at or before a given day (for "what did I weigh last
week?").

### `weightChangeGrams(entries, today, daysAgo)` — the trend captions

Answers "how much did I gain/lose vs N days ago?" in grams.

The tricky part is *which* weigh-in counts as "N days ago": people don't
weigh in exactly on schedule, so the engine looks for the weigh-in
**nearest to `today − daysAgo` within ±3 days** (`weightNearWindowDays`).
Nearest wins; an exact tie goes to the earlier day. Either side missing
→ `null` and the caption is hidden.

Example: today Wed 11 Mar, entries on 5 Mar (71.0 kg) and 11 Mar
(70.2 kg). For `daysAgo: 7` the reference is Mon 4 Mar; the 5 Mar entry
is 1 day away → inside the window → change = 70200 − 71000 = **−800 g**
→ the card shows "−0.8 kg vs 7d ago".

### `weightSeries` / `movingAverageGrams` / `minMaxGrams` — the chart

- `weightSeries` filters weigh-ins to a day range, sorted ascending —
  the dots on the chart.
- `movingAverageGrams(series, window: 7)` returns a same-length list:
  at each index, the mean of up to 7 points ending there. Early points
  average fewer (the first point's "average" is just itself) — the line
  starts immediately instead of waiting a week.
- `minMaxGrams` → the "Low / High" caption; both `null` on an empty
  series.

### `parseWeightKg` / `formatWeightKg` — the kg boundary

Users type "72.4"; the database stores `72400`. `parseWeightKg` accepts
decimals and commas, rejects non-numbers and anything outside
**20.0–300.0 kg**, returning grams or `null`. `formatWeightKg` renders
`72400` → `"72.4"`. Both live in the engine so they're unit-tested like
everything else.

> **Try it:** `parseWeightKg('72.45')` returns what?
>
> <details><summary>Answer</summary>
> `72450` — 72.45 kg × 1000, rounded. Still inside 20–300 so it's valid.
> </details>

---

## Part 2 — the providers (`lib/features/fuel/providers/fuel_providers.dart`)

Same glue pattern as habits: adapt drift rows to engine snapshots, watch
the repository streams, combine with `_combineLatest` (never
`asyncExpand` — drift streams never complete, DECISIONS #18).

- **`profileProvider`** — the single profile row (targets live here).
- **`fuelDayProvider(day)`** — combines that day's food entries + profile
  + all weigh-ins → `FuelDay { entries (newest first), eatenKcal,
  kcalTarget, proteinTargetG, weight }`. This is what the whole Fuel tab
  renders from for the selected day.
- **`fuelWeekStatsProvider`** — all food entries + profile → 7-day
  average and on-target counts for the 7d/30d captions.
- **`weightDashboardProvider`** — all weigh-ins → latest, ±7d/±30d
  changes, 30-day series + min/max for the card's mini chart.
- **`allWeightEntriesProvider`** — raw list for the history screen.
- **`recentFoodsProvider`** — last **8 distinct** entries, deduped by
  `(meal, name, kcal)`, newest first — the "Recent" chips in the add
  sheet. Logging "Dal bhat 650" ten times still yields one chip.

Every "today" comes from `clockProvider` → `KathmanduDay.dayKey` — never
`DateTime.now()`.

> **Try it:** you tap "Log food" and save 350 kcal. Which providers
> re-emit?
>
> <details><summary>Answer</summary>
> `fuelDayProvider(selectedDay)` (entries + eatenKcal),
> `fuelWeekStatsProvider` (averages), and `recentFoodsProvider` (the new
> entry may become a chip). Weight providers don't — no weigh-in changed.
> </details>

---

## Part 3 — a tap flows to the DB and back

**"Add 450 kcal" end to end:**

1. **FAB** — the yellow `AddFab` opens `FoodEntrySheet` (bottom sheet).
2. **Sheet** — name, meal chip, kcal, optional macros; validates
   (name ≤40, kcal 1–5000). "Recent" chips prefill the form from
   `recentFoodsProvider`.
3. **Save** → `fuelRepositoryProvider.addFoodEntry(day, meal, name,
   kcal, …)` → drift `INSERT` into `food_entries`.
4. **Drift notifies** every watch stream touching that table.
5. **Providers re-emit** → `fuelDayProvider` recomputes `eatenKcal`,
   `fuelWeekStatsProvider` recomputes averages, `recentFoodsProvider`
   updates chips.
6. **UI repaints** — the kcal card's big number ticks up, "X left"
   shrinks, the progress bar grows; over target turns the remainder
   coral. No widget did any math — the engine did it all.

**Weigh-in flow** is identical: `WeightSheet` → `upsertWeightEntry`
(insert-or-replace on the UNIQUE day → saving twice *replaces*) →
`weightDashboardProvider` re-emits → card weight, "vs 7d/30d" captions
and the CustomPainter chart all update.

**Delete with undo:** the trash icon deletes immediately, then a SnackBar
"Undo" re-inserts the same values as a new row — simple and honest (the
row gets a new id, which nothing cares about).

---

## Files tour

| File | What it does |
|---|---|
| `engine/fuel_engine.dart` | All the math above — pure Dart. |
| `providers/fuel_providers.dart` | Stream providers + `_combineLatest`. |
| `ui/fuel_screen.dart` | The tab: day nav, kcal card, entry list, weight card. |
| `ui/food_entry_sheet.dart` | Add/edit food form + Recent chips + validation. |
| `ui/weight_sheet.dart` | Log/edit weigh-in (kg in, grams stored). |
| `ui/weight_chart.dart` | CustomPainter line chart (dots + moving average). |
| `ui/weight_screen.dart` | History: 30/90/All toggle, chart, list, undo delete. |
| `ui/kcal_target_sheet.dart` | Set/clear the daily target (preserves profile). |
| `ui/fuel_format.dart` | "Today" / "Yesterday" / "Wed, 11 Mar" labels. |
| `settings/ui/settings_screen.dart` | Gained the calorie-target row. |

## Where to look next

- Rules: `docs/phase3/SPEC.md`
- Tests: `test/features/fuel/` — engine table tests, provider stream
  tests, widget tests for every flow above.
