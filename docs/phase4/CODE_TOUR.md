# Phase 4 code tour — Wallet (money in/out, budgets)

Plain-English walkthrough of the Wallet feature, same style as
`docs/phase2/CODE_TOUR.md` and `docs/phase3/CODE_TOUR.md`. Three layers
again: pure-Dart **engine** → Riverpod **providers** → **screens**.

Big picture: the Wallet tab answers "how much came in, how much went
out, and am I staying inside my budgets this month?". One schema change
was needed — **v3 adds the `category_budgets` table** so each expense
category can have its own monthly limit (`docs/phase4/SPEC.md` has the
justification; `monthly_budgets` for the overall limit already existed).

---

## Part 0 — why money is integer paisa

The golden rule of this feature: **money is never a `double`**. Not in
the database, not in the engine, not in the UI.

Why? Try this in your head (or a Dart pad):

```dart
0.1 + 0.2 == 0.3   // false! it's 0.30000000000000004
```

Binary floating point can't represent 0.1 exactly, so sums drift.
Multiply that drift across a month of transactions and your "Rs 4,532.10"
becomes "Rs 4,532.099999999" — and one paisa of rounding error is a
real bug when you're reconciling spending.

The fix: store **paisa** (1 rupee = 100 paisa) as `int`. `Rs 250.50` is
`25050`. Addition is exact integer math forever. Parsing and formatting
live in `lib/core/money/paisa.dart` — the only place strings meet
integers.

---

## Part 1 — the money helpers (`lib/core/money/paisa.dart`)

### `parsePaisa(text)` — user input → integer paisa

Accepts `"1250"`, `"1250.5"`, `"1,250.50"` (commas anywhere are
stripped). Returns `null` — never throws, never guesses — for:

- empty / non-numeric input
- negatives or a leading `+` (the Expense/Income toggle carries direction)
- more than 2 decimal places (`"10.999"`)
- zero (a Rs 0 transaction is meaningless)
- anything over **Rs 1,00,00,000** (`maxTransactionPaisa` = 10⁹ paisa)

It never touches floating point: it splits on the dot, parses the two
halves as integers, and combines `rupees * 100 + frac`.

> **Try it:** `parsePaisa('1,25,000.5')` returns what?
>
> <details><summary>Answer</summary>
> `12500050` — commas stripped → `125000.5` → 125000 rupees × 100 + 50
> paisa. That's Rs 1,25,000.50 in lakh grouping.
> </details>

### `formatPaisa(paisa)` / `Paisa.format()` — integer → display string

Renders `25050` → `"Rs 250.50"`, `25000` → `"Rs 250"` (the `.00` is
dropped for whole rupees), `-25050` → `"-Rs 250.50"`.

Grouping is **Indian/lakh style**, not western: `12500000` paisa →
`"Rs 1,25,000"`. The last three digits group normally, then the head
groups in twos — exactly how Nepali prices are written.

---

## Part 2 — the engine (`lib/features/wallet/engine/wallet_engine.dart`)

Pure Dart, no Flutter, no database, no clock — same rules as the habits
and fuel engines. You hand it `TransactionInfo` / `CategoryBudgetInfo`
snapshots and `'YYYY-MM'` / `'YYYY-MM-DD'` Kathmandu keys; it hands back
numbers. Because everything is integer paisa, **there is no rounding
anywhere in this file** — that's the point.

### The snapshots

- **`TransactionInfo`** — one transaction: `day`, positive
  `amountPaisa`, `kind` (`'expense'`/`'income'` — direction lives here,
  not in the sign), `categoryId`, optional `note`.
- **`CategoryBudgetInfo`** — one per-category budget: `categoryId` +
  `amountPaisa` limit.
- **`MonthTotals`** — `income`, `expense`, `net` (= income − expense;
  negative = the month is in the red).
- **`CategoryShare`** — one breakdown row: amount + `share` (0..1
  fraction of that kind's month total).
- **`BudgetUsage`** — `spent`, `limit`, `remaining` (negative when
  over), unclamped `ratio`, and `state`.
- **`DailySpend`** — one day's expense total for the mini chart.
- **`MonthComparison`** — this month vs last, `null` fields when last
  month had no expenses.

### Month helpers: `addMonths`, `daysInMonth`, `monthDays`, `monthLabel`

All operate on `'YYYY-MM'` text — no `DateTime.now()`, no timezones
(months are just Gregorian calendar keys). `addMonths('2026-01', -1)` →
`'2025-12'` (year rollover handled by `DateTime`'s constructor).
`monthDays('2026-02')` → 28 day keys; `monthLabel('2026-03')` →
`'March 2026'`.

### `monthTotals(entries, month)` — the summary card

Walks the list once: expenses sum into `expense`, incomes into
`income`, everything else (`net`) is derived. Transactions outside the
month are skipped by a `day.startsWith('2026-03-')` prefix check.

```dart
monthTotals(entries, '2026-03')
// salary +8000000, rent -3000000, tea -25050
// -> income 8000000, expense 3025050, net 4974950
```

### `categoryBreakdown(entries, month, kind)` — "where did it go"

Groups one kind's transactions by category, sorts descending, drops
zero rows. `share` is `amount / kindTotal` — used for the "% of
spending" hints. Pass `'expense'` or `'income'`.

### `budgetUsage(spentPaisa, limitPaisa)` — the traffic light

The three-state budget logic, thresholds straight from the spec:

| ratio (spent ÷ limit) | state | UI |
|---|---|---|
| no limit set | `none` | "Not set" / prompt |
| < 0.80 | `ok` | green bar |
| 0.80 – <1.00 | `warn` | amber-ish bar |
| ≥ 1.00 | `over` | **coral** — the only place coral appears for money |

`ratio` is deliberately **unclamped**: spending 102% of a budget shows
ratio 1.02, and `remaining` goes negative so the UI can print "Rs 50.50
over". A zero or negative limit counts as "no limit" (`none`) — a Rs 0
budget would make every rupee "over" and that's never what anyone means.

> **Try it:** budget Rs 200 (20000 paisa), spent Rs 160 → state?
>
> <details><summary>Answer</summary>
> `warn` — ratio is exactly 0.80 and the boundary is inclusive
> (`>= 0.8`). Spend Rs 159.99 → ratio 0.79995 → `ok`.
> </details>

### `dailySpendSeries(entries, month)` — the sparkline

One `DailySpend` per calendar day of the month, **including zeros** —
the chart needs a bar (or flat point) for every day or the axis lies.
Expenses only; incomes don't belong on a spend chart.

### `compareMonths(entries, month)` — "vs last month"

Compares **expense totals only** (income fluctuates too wildly to be a
spending signal). `previousExpense` is `null` when last month had zero
expense transactions — the UI hides the caption rather than claiming
"+∞% vs last month".

---

## Part 3 — the providers (`lib/features/wallet/providers/wallet_providers.dart`)

Same glue pattern as habits/fuel: adapt drift rows to engine snapshots,
watch repository streams, combine with `_combineLatest` (never
`asyncExpand` — drift watch streams never complete, DECISIONS #18).

- **`walletCategoriesProvider`** — unarchived categories (transaction
  sheet chips).
- **`allWalletCategoriesProvider`** — everything incl. archived
  (manage screen).
- **`walletMonthProvider(month)`** — the big one. Combines four watch
  streams (transactions, overall budget, per-category budgets,
  categories) into a `WalletMonth`: totals, both breakdowns, overall +
  per-category `BudgetUsage` lists sorted by spend, the daily-spend
  series, and the month comparison. The whole Wallet tab renders from
  this one provider.
- **`walletBudgetsManageProvider(month)`** — overall limit +
  category→paisa map for the budgets editor.
- **`currentMonthProvider`** — `'YYYY-MM'` from `clockProvider` →
  `KathmanduDay.monthKey`. Months are always Kathmandu Gregorian
  months; the "no future months" nav rule is just string comparison.

> **Try it:** you add a Rs 250 expense. Which providers re-emit?
>
> <details><summary>Answer</summary>
> `walletMonthProvider(currentMonth)` (totals, breakdown, daily series,
> possibly a budget usage) — and `walletBudgetsManageProvider` does
> NOT (budgets didn't change). If you opened the sheet, the categories
> providers don't re-emit either.
> </details>

---

## Part 4 — a tap flows to the DB and back

**"Add Rs 250 tea" end to end:**

1. **FAB** — the green `AddFab` on the Wallet tab opens
   `TransactionSheet` via `showOrbitSheet` (root navigator,
   keyboard-safe — same helper as every other sheet).
2. **Sheet** — Expense/Income segmented toggle (default Expense),
   amount field (numeric keyboard, digits/dots/commas only), category
   `ChoiceChip`s **filtered by kind**, optional note (≤60 chars), date
   (default today, past allowed, no future).
3. **Validate** — `parsePaisa` rejects bad amounts; a category must be
   picked. Errors show inline in coral.
4. **Save** → `walletRepositoryProvider.addTransaction(day,
   amountPaisa, kind, categoryId, note)` → drift `INSERT`; `amountPaisa`
   is already an `int` — the sheet never did float math.
5. **Drift notifies** the watch streams.
6. **`walletMonthProvider` re-emits** → the engine recomputes totals,
   breakdown, daily series; budget usages re-ratio.
7. **UI repaints** — expense total ticks up, net drops (coral if
   negative), the day's row appears under its date header, budget bars
   grow — and flip to warn/over past their thresholds.

**Edit** reuses the same sheet pre-filled (`existing:` transaction);
**delete** removes the row and shows an undo SnackBar that re-inserts
the same values (new id — nothing references transaction ids).

**Budgets:** Wallet overflow → Manage → per-category and overall limit
dialogs for the *current* month, plus "Copy last month's budgets"
(one-shot `get*` repo reads — watch streams' `.first` never emits
inside widget tests, DECISIONS #19-adjacent note in the repo).

---

## Files tour

| File | What it does |
|---|---|
| `core/money/paisa.dart` | `parsePaisa` / `formatPaisa` — the only string↔int money boundary, lakh grouping. |
| `engine/wallet_engine.dart` | All the math above — pure Dart, integer paisa only. |
| `providers/wallet_providers.dart` | Stream providers + `_combineLatest`; `WalletMonth` aggregate. |
| `data/wallet_repository.dart` | CRUD + watch streams for categories, transactions, budgets (v2 + v3 tables). |
| `ui/wallet_screen.dart` | The tab: month nav, green summary card + sparkline, budget card, day-grouped list, FAB. |
| `ui/transaction_sheet.dart` | Add/edit form: kind toggle, amount, category chips, note, date. |
| `ui/spend_chart.dart` | CustomPainter daily-spend bars for the summary card. |
| `ui/wallet_manage_screen.dart` | Categories CRUD (add/rename/icon/archive/delete-if-unused) + budgets editor. |
| `ui/wallet_icons.dart` | Seed icon-name → Lucide icon map shared by sheet chips and manage rows. |
| `ui/wallet_format.dart` | Day-group headers and small display helpers. |

## Where to look next

- Rules: `docs/phase4/SPEC.md`
- Tests: `test/features/wallet/` — engine table tests (paisa math,
  month boundaries, budget thresholds), provider tests, 11 widget tests
  covering every flow above; `test/drift/` has the v2→v3 migration test.
