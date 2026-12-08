# Habit strength

## Beginner summary

A streak only tells you one thing: did I keep going? It is all-or-nothing —
miss one day and it drops to 0.

**Strength** answers a friendlier question: *how strong is this habit right
now?* It is a single number from 0 to 100 that looks at the last 90 days,
gives every day a value (done = 1, missed = 0, half a target = 0.5) and then
weights recent days more heavily than old ones. A day that is 12 days old
counts exactly half as much as today; a day 24 days old counts a quarter.

So a habit you are doing consistently scores high and stays high through one
bad day, and a habit you dropped months ago slowly fades. `null` (shown as
"-") means there is nothing to score yet.

## Exact rule

Inputs: the habit (`kind`, `target`, `scheduleMask`, `createdAtMs`), its logs
keyed by day, and `todayDay` (a `'YYYY-MM-DD'` Kathmandu day key).

1. **Window.** Only scheduled days from
   `max(habit start day, today - 89 days)` up to and including today.
   - Habit start day is the engine's usual one: earliest of
     `dayKey(createdAtMs)` and the earliest log day.
   - Unscheduled days are skipped entirely (no weight, no penalty).
   - Days after today never exist; days before the start day are ignored.
2. **Today.** Today counts only if it is already done — a scheduled but
   pending today is left out of the window completely (same rule as
   `completionRate`), so it neither helps nor hurts.
3. **Value `x` for each counted day.**
   - `check` habit done (`value >= 1`) → `1`, otherwise `0`.
   - `count` / `duration` → `min(value / target, 1)` — partial credit, so
     4 of 8 glasses is `0.5`; no log or no target → `0`.
4. **Weight `w` for each counted day.**
   `w = 0.5 ^ (ageInDays / 12)`, where `ageInDays` is the number of calendar
   days between that day and today (today = 0).
   - today `1.0`, 12 days ago `0.5`, 24 days ago `0.25`, 36 days ago `0.125`.
5. **Score.** `strength = round(100 * sum(w * x) / sum(w))`.
   No counted days at all (brand-new habit, or nothing scheduled in the
   window) → `null`.

Archived habits still compute their own strength; they are only excluded from
*aggregate* views (the Today summary), exactly like every other habit stat.

## Worked example (real numbers)

Habit **"Water"**: `count`, target 8 glasses, scheduled every day, started
15 days ago. Logs for the last 15 days (age = days before today):

| age | log | x | w = 0.5^(age/12) |
| --- | --- | --- | --- |
| 0 (today) | 8 | 1 | 1.0000 |
| 1 | 4 | 0.5 | 0.9439 |
| 2 | 8 | 1 | 0.8909 |
| 3 | none | 0 | 0.8409 |
| 4 | 8 | 1 | 0.7937 |
| 5 | 8 | 1 | 0.7492 |
| 6 | 8 | 1 | 0.7071 |
| 7 | 8 | 1 | 0.6674 |
| 8 | 8 | 1 | 0.6300 |
| 9 | 8 | 1 | 0.5946 |
| 10 | 8 | 1 | 0.5612 |
| 11 | 8 | 1 | 0.5297 |
| 12 | 8 | 1 | 0.5000 |
| 13 | 8 | 1 | 0.4719 |
| 14 | 8 | 1 | 0.4454 |

- `sum(w) = 10.3260`
- `sum(w * x) = 10.3260 - (1 - 1) - (1 - 0.5)·0.9439 - (1 - 0)·0.8409
  = 9.0131`
- `strength = round(100 · 9.0131 / 10.3260) = round(87.3) = 87`

Read it as: "Water is at 87 of 100" — very strong, but the partial day
yesterday and the missed day three days ago keep it off 100. If today were
still pending it would be skipped and the score would come from the 14 days
before it.

## Boundaries

- **30 done + 1 miss** (one missed day yesterday, 30 counted days) → 94:
  a single recent miss cannot wipe out a month of consistency, unlike a
  streak that resets to 0.
- **A miss 60 days ago** barely moves the number (that day's weight is about
  3% of the newest day's), which is the point of the decay.
- **Window edge**: a day 90 days old is outside the window and cannot be
  counted; only `today - 89 ... today` (90 days) is ever scored.
