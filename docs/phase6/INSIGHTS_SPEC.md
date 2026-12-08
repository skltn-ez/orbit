# Phase 6a — Insights tab (no AI)

Behaviour references (READ-ONLY, specs only — never code):
`C:\dev\flightdeck\docs` and `C:\dev\streak-plus\docs\plus`. This file is
the Orbit spec; where they differ, this file wins. Phase 6a ships the
Insights tab with **real numbers from the four existing engines** and a
read-only preview of what a future Coach would be told. No AI, no network,
no new packages, no schema change.

---

## Beginner summary

Four tabs already record four parts of your life: habits (Today), food
(Fuel), money (Wallet) and classes/sessions/exams (Plan). The **Insights**
tab asks one question: *"how is the last week (or month) actually going,
per area?"*

It is **not** a second dashboard with new features. It is four cards, one
per area, each in that area's Blocks colour:

- lilac `habit` — habits: how many scheduled days you completed, average
  habit strength, your strongest and weakest habit;
- yellow `food` — Fuel: average calories on days you actually logged, how
  many days were near your target, weight change;
- green `money` — Wallet: what you spent, versus the previous period of
  the same length, your top expense category, and the current month's
  overall budget state;
- blue `train` — Plan: how many classes, training sessions and exams fall
  in the period, and the next exam with how many days are left.

Tapping a card jumps to the tab that owns that data. The card colours are
the whole navigation: after a week you know "green = money" without
reading.

Two rules keep it honest:

1. **Unlogged is never zero.** A day with no food logged is left out of
   the calorie average, not averaged in as 0 kcal.
2. **Today is not a miss.** Today counts only once it is done, exactly
   like habit completion (DECISIONS #16). A pending today is out of both
   the numerator and the denominator.

Under the period switch there is one button, **What Coach sees**: it shows
the exact plain-text block a future AI coach would receive. It is numbers,
habit names, category names and plan item names only — never a
transaction note, never a food name, never a habit note. That preview is
the trust contract for Phase 6: you can see exactly what would leave the
phone (and even in Phase 6 only this compact block would).

**Coach** itself is listed but visibly disabled with "Coming soon" —
Phase 6b builds the chat, this phase only prepares its input.

---

## Worked example (real numbers)

Clock: Wednesday **2026-03-11**, 00:01 NPT. All days are Asia/Kathmandu
(UTC+05:45) day keys. The period switch is on **Week**.

### The period

| Segment | Range | Days |
|---|---|---|
| Week | Mon 2026-03-09 → Wed 2026-03-11 (today) | 3 |
| 30 days | Thu 2026-02-10 → Wed 2026-03-11 (today) | 30 |

A week always starts on **Monday** and is cut at today: on Monday it is a
one-day period, on Sunday it is the full seven. The previous equal period
used for the comparison is the **whole period of the same shape** right
before the start — the previous Mon–Sun for Week, the previous 30 days for
30 days — not the truncated part of the week so far.

### What is in the app

Habits (both active, both `check`):

| Habit | Schedule | Created | Logs in the period | Notes |
|---|---|---|---|---|
| Sleep 7h | every day (mask 127) | 2026-02-01 | 9th ✓, 10th ✗, 11th not logged yet | long history before the period |
| Gym | Mon + Wed + Fri (mask 21) | 2026-03-02 | 9th ✓, 11th not logged yet | |

Fuel: target 2000 kcal/day. Food logged on the 9th (1900 kcal) and 10th
(2400 kcal); nothing yet today. Weigh-ins: 8th 72.6 kg, 9th 72.5 kg,
11th 72.2 kg.

Wallet (paisa, 1 NPR = 100 paisa). Categories: Food, Transport, Rent,
Salary.

| Day | Kind | Category | Amount |
|---|---|---|---|
| 2026-03-05 | expense | Food | 1,80,000 paisa (Rs 1,800) |
| 2026-03-06 | expense | Transport | 25,000 paisa (Rs 250) |
| 2026-03-09 | expense | Food | 65,000 paisa (Rs 650) |
| 2026-03-09 | expense | Transport | 30,000 paisa (Rs 300) |
| 2026-03-10 | expense | Food | 1,24,000 paisa (Rs 1,240) |

March overall budget: Rs 4,000 (4,00,000 paisa).

Plan:

| Entry | Rule | In the period |
|---|---|---|
| DBMS class | weekly Sun + Tue, 10:00–11:30, semester 2026-01-05 → 2026-05-29 | Tue 10th |
| Gym | weekly Mon + Wed + Fri, 18:15–19:15 | Mon 9th, Wed 11th |
| Database exam | one-off, Wed 2026-03-11, 09:00–11:00 | Wed 11th |

### The numbers the cards show

**Habits (lilac)** — scheduled days in the period, today excluded while
pending:

| Habit | Counted scheduled days | Done | Completion |
|---|---|---|---|
| Sleep 7h | 9th, 10th (11th pending) | 9th only | 50% |
| Gym | 9th (11th pending) | 9th | 100% |
| **all habits** | 3 | 2 | **67%** |

Strength (90-day half-life-12 score, 0..100): Sleep **52**, Gym **31** →
average **42** (rounded from 41.5), best = Sleep 7h, weakest = Gym.

**Fuel (yellow)** — average kcal over days that have entries:
(1900 + 2400) / 2 = **2150 kcal** on **2 logged days**. On target
(±10% of 2000 = 1800..2200 inclusive): only the 9th → **1 of 2 days**.
Weight change over the period: 72.2 − 72.5 = **−300 g (−0.3 kg)**
(latest weigh-in minus the weigh-in nearest the period start, ±3 days).

**Money (green)** — spent in the period: 65,000 + 30,000 + 1,24,000 =
**2,19,000 paisa (Rs 2,190)**. Previous equal period (2nd–8th):
1,80,000 + 25,000 = **2,05,000 paisa (Rs 2,050)** → **+Rs 140**.
Top expense category: **Food, Rs 1,890** of the Rs 2,190. March overall
budget: 4,24,000 spent of 4,00,000 → **106%, over budget** → the card
turns coral `alert`.

**Plan (blue)** — **1 class**, **2 training sessions**, **1 exam** in the
period; next exam = **Database exam, in 0 days** (today, 09:00).

### The Coach preview text for that example

```
Orbit Insights - week 2026-03-09..2026-03-11 (today 2026-03-11)
Habits: 2 active, completion 67% (2/3 scheduled), avg strength 42, best "Sleep 7h" 52, weakest "Gym" 31
Fuel: avg 2150 kcal on 2 logged days, on target 1 of 2, weight -0.3 kg
Money: spent Rs 2,190 vs Rs 2,050 previous (up Rs 140), top category "Food" Rs 1,890, March 2026 budget 106% (over)
Plan: 1 class, 2 training, 1 exam, next exam "Database exam" in 0 days
```

That is the whole payload — 5 lines, well under the 1,500 character cap.
No food names, no transaction notes, no plan locations, no habit notes.

---

## What each card shows

Common behaviour:

- Three states per card: **loading**, **empty** (this area has no data at
  all yet), **filled**. Empty states are one line saying what to do next
  ("No habits yet." + tap goes to Today), never a fake number.
- The card colour is the area colour, passed in from the screen (never
  read inside the card). Only the money card may switch to coral `alert`,
  and only when the current month is **over** budget (state `over`).
- Tapping a card navigates to the owning tab: habits → Today (`/today`),
  food → `/fuel`, money → `/wallet`, plan → `/plan`.
- Numbers use existing formatters (`formatPaisa` for money, one decimal
  kg for weight, plain digits + `%` for rates). Unlogged is never 0.

### Habits card — lilac `habit`

- Hero: **completion %** for the period, aggregate over **active**
  habits: `done / scheduled` counted per habit-day, today skipped while
  pending. Null (no scheduled day at all) → "—".
- Caption: `2 of 3 scheduled days`.
- Line: **avg strength** (mean of active habits' `habitStrength`, rounded;
  null when no habit has a strength).
- Line: **best** and **weakest** habit by strength, name + score. Ties
  break by name, then id, so the card never flickers between builds.
- Empty: no active habits → "No habits yet." (no numbers).

### Fuel card — yellow `food`

- Hero: **average kcal** on logged days in the period (null → "—").
- Caption: `on 2 logged days`.
- Line: **days on target** of **logged days** (`1800–2200` window for a
  2000 target); "No calorie target set." when the profile has none.
- Line: **weight change** over the period, `-0.3 kg` / `+0.4 kg`, and
  "No weigh-in yet." when the change cannot be computed (fewer than two
  weigh-ins, or no weigh-in inside the fuel engine's ±3 day window around
  the period start → null, never a made-up 0).
- Empty: no food and no weigh-ins in the period → "Nothing logged yet."

### Money card — green `money` (coral `alert` when over budget)

- Hero: **spent in the period** (expense only), `Rs 2,190`.
- Caption: versus the previous equal period, "Rs 140 more than last week"
  / "Rs 50 less" / "No spending in the previous week."
- Line: **top expense category** — name + amount (null when no expenses).
- Line: **current month budget state** — `over` → coral, "Rs 240 over
  budget"; `warn` → amber-ish text; `ok` → "/ 106% used"; `none` → "No
  budget set for this month." The budget state is always for the
  **current calendar month** (`YYYY-MM`), not the period, because that is
  how budgets are defined.
- Empty: no transactions at all → "No transactions yet."

### Plan card — blue `train`

- Hero: **class count** in the period.
- Line: **training sessions** in the period.
- Line: **exams** in the period.
- Line: **next exam** — name + `in 0 days` / `in 6 days`; "No upcoming
  exam." when none within 90 days.
- Empty: nothing scheduled and no exams → "Nothing planned yet."

---

## Coach context format

`coachContext(period)` returns one plain-text block, ASCII only, at most
~1,500 characters, deterministic for a given input (same data → byte-identical
string). Line order and field order are fixed:

```
Orbit Insights - <period-word> <fromDay>..<toDay> (today <todayDay>)
Habits: <n> active, completion <pct>% (<done>/<scheduled> scheduled), avg strength <n>, best "<name>" <n>, weakest "<name>" <n>
Fuel: avg <n> kcal on <n> logged days, on target <n> of <n>, weight <+/-x.y> kg
Money: spent <Rs amount> vs <Rs amount> previous (<up/down/level> <Rs amount>), top category "<name>" <Rs amount>, <Month YYYY> budget <pct>% (<state>)
Plan: <n> class, <n> training, <n> exam, next exam "<name>" in <n> days
```

Rules:

- `<period-word>` is `week` or `30 days`; amounts use `formatPaisa`
  (Indian grouping, no `.00`); weight uses one decimal kg.
- Missing section data collapses that line to a short honest form, e.g.
  `Habits: no habits yet` / `Fuel: nothing logged` / `Money: nothing
  spent` / `Plan: nothing planned`. A line is never omitted, so the coach
  always sees all four areas.
- **Only** these values may appear: numbers, day keys, the words above,
  habit names, money category names, plan item names and plan kinds.
  Transaction notes, food entry names, plan locations/notes and habit log
  notes never appear. This is enforced by a test that seeds distinctive
  note strings into the DB and asserts the context does not contain them.
- Names are always wrapped in straight double quotes; longest names are
  not truncated (the 1,500 cap is far above the worst realistic case: 4
  lines with one name each).
- No emoji, no smart quotes (PowerShell/PS 5.1 and log-diff friendliness).

---

## Engine API (pure Dart, no Flutter, no drift)

`lib/features/insights/engine/insights_engine.dart`

```dart
enum InsightsPeriod { week, thirtyDays }

class InsightsRange {           // fromDay..toDay inclusive, toDay == today
  final InsightsPeriod period;
  final String fromDay, toDay, today;
  int get dayCount;             // toDay - fromDay + 1
}

InsightsRange insightsRange(InsightsPeriod period, String today);

class HabitsInsight {
  final int activeHabits;
  final int? completionPct;     // 0..100, null when nothing scheduled
  final int scheduledDays, doneDays;
  final int? averageStrength;
  final String? bestHabitName;  final int? bestHabitStrength;
  final String? weakestHabitName; final int? weakestHabitStrength;
}

class FuelInsight {
  final int? averageKcal;       // rounded; null when nothing logged
  final int loggedDays;
  final int? onTargetDays;      // null when no kcal target
  final int? weightChangeGrams; // null when not computable
}

class WalletInsight {
  final int spentPaisa;
  final int? previousSpentPaisa; // null when the previous period had none
  final String? topCategoryName;  final int? topCategoryPaisa;
  final int monthBudgetPaisa;    // 0 when unset
  final BudgetUsage monthUsage;  // state none when unset
}

class PlanInsight {
  final int classCount, trainingCount, examCount;
  final String? nextExamName;    final int? nextExamDaysAhead;
}

class InsightsSnapshot { ... the four above + the range }

InsightsSnapshot computeInsights(InsightsInput input, InsightsPeriod period);
String coachContext(InsightsSnapshot snapshot);
```

The engine **reuses** the existing math and never re-implements it:

| Need | Reused from |
|---|---|
| week start, day math | `habit_engine` `mondayOfWeek`, `addDays` |
| habit scheduled/done counts, completion | `habit_engine` `habitCompletionCounts` (the loop `completionRate` already used, now shared), `isScheduledDay`, `habitDayDone`, `habitStrength`, `habitStartDay` |
| kcal average, on-target days, weight change | `fuel_engine` `averageKcal`, `onTargetDays`, `weightChangeGrams`, `latestWeight` |
| month totals, budget thresholds, month comparison | `wallet_engine` `monthTotals`, `budgetUsage`, `compareMonths`, `addMonths` |
| occurrences, kinds, next exam | `plan_engine` `occurrencesForDay`, `planItemActiveOn`, `PlanKind` |

Deliberate small additions (no behaviour change to the existing engines):

- `habit_engine.habitCompletionCounts(...)` — the scheduled/done counters
  that `completionRate` already computed; `completionRate` now calls it.
- `habit_engine.habitStartDay(...)` — the existing private `_startDay`
  rule (DECISIONS #14), exported so the insights engine can clamp its
  window per habit without duplicating the rule.
- `habit_engine.habitCompletionCounts(...)` — exported; `completionRate`
  is now a thin wrapper over it, so both callers share one loop.

Weight edge worth knowing: `weightChangeGrams` compares the latest
weigh-in with the one nearest `today - daysAgo` within ±3 days. When the
week is only a few days old the latest weigh-in can be that "nearest"
one, in which case the reported change is a real 0 (this is the same
behaviour as the Fuel weight card). Fewer than two weigh-ins always
gives null.

Wallet note: `wallet_engine` is month-keyed, so period sums/top category
are plain range filters over `TransactionInfo` in the insights engine
(no ratios, no thresholds are re-derived — thresholds stay in
`budgetUsage`).

---

## Providers

`lib/features/insights/providers/insights_providers.dart`

- `insightsPeriodProvider` — `StateProvider<InsightsPeriod>` (UI owns the
  segment).
- `insightsTodayProvider` — today's day key from `nowTickProvider` (plan
  pattern: `nowTickProvider.value ?? clockProvider()`), so the tab rolls
  over midnight without a restart.
- Inputs combined with the existing **combine-latest** pattern, never
  `asyncExpand` (DECISIONS #18). The insights provider subscribes to:
  habits (+ logs for the whole period), food + weight + profile, wallet
  transactions + categories + monthly budget (current month), plan items
  + events. It emits once every input has a value.
- `insightsProvider` — `StreamProvider<InsightsSnapshot>`, rebuilt when
  the period, today, or any of those rows change.
- `coachContextProvider` — `Provider<String>` derived from the snapshot.

---

## Test plan (Phase 6a)

Engine (`test/features/insights/insights_engine_test.dart`, table-driven):

1. `insightsRange`: week on Monday = 1 day, mid-week = Mon..today, Sunday
   = 7 days; 30 days = today-29..today; period crossing a month boundary;
   period crossing the **NPT week boundary** (Sun 23:59 NPT vs Mon 00:01
   NPT give different weeks).
2. Empty app (no habits/food/weights/transactions/plan): every field is a
   sensible null/0, `coachContext` is 5 short lines, no crash.
3. One area only: habits-only, fuel-only, wallet-only, plan-only — other
   sections collapse to their honest short lines.
4. The worked example above, field by field (habits 67% / 2 of 3, strength
   52 / 31 / avg 42, kcal 2150 on 2 days, on target 1, weight −300 g,
   spent 2,19,000 vs 2,05,000, top Food 1,89,000, budget over, 1 class /
   2 training / 1 exam, next exam in 0 days).
5. Pending-today rule: a habit due today and not logged is out of both
   counts; logging it changes the percentage only after it is done.
6. Archived habits are excluded from aggregates and from best/weakest.
7. Unlogged days are never zero: one logged day in the period gives that
   day's kcal as the average.
8. `coachContext` never contains notes: seed a habit log note, a food
   name, a transaction note and a plan note with distinctive markers and
   assert none appear; assert `length <= 1500`; assert determinism by
   calling twice.
9. Weight change null-safe: none/one weigh-in → null; weigh-in outside
   the ±3 day window → null.

Providers (`test/features/insights/insights_providers_test.dart`,
in-memory DB + fixed clock):

1. Empty DB → snapshot with nulls, no crash.
2. Seeded rows in all four areas → expected numbers match the engine.
3. Period switch: week vs 30 days differ (an older row counts only in
   30 days).
4. `coachContextProvider` text has no notes (same seeded markers).
5. Archived habit / archived plan item excluded.

Widget (`test/features/insights/insights_screens_test.dart`, in-memory DB,
`tester.runAsync(db.close)`, unmount before teardown, no `pumpAndSettle`
while the minute tick runs, no sleeps):

1. Empty app: four cards with their empty lines, no numbers.
2. Seeded data: the four cards show the expected numbers and colours.
3. Period switch: tapping "30 days" changes the numbers; "Week" returns.
4. Tap a card → the shell navigates to that tab (router test with the
   real `buildOrbitRouter`).
5. "What Coach sees" opens a read-only, selectable screen with the exact
   `coachContext` text and none of the seeded note strings.
6. "Coach" entry is disabled and says "Coming soon".
