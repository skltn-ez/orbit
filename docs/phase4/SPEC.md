# Phase 4 — Wallet (money in/out, categories, budgets) spec

Behaviour references (READ-ONLY): `C:\dev\streak-plus\docs\plus`
(`phase-3.md` = the Wallet phase spec there), `C:\dev\flightdeck\docs`.
This file is the Orbit spec; where they differ, this file wins.

## Beginner summary

The **Wallet** tab answers one question: *"how much money came in, how
much went out, and am I inside my budget this month?"*

You log transactions as small entries — an amount in rupees, whether it
is money **out** (expense) or **in** (income), a category, and an
optional note. Orbit adds them up for the month you are looking at and
shows a green summary card, a budget card, and the transactions grouped
by day.

Worked example (March, budget Rs 20,000):

- Salary in: **+Rs 85,000** · Expenses: tea Rs 250, bus Rs 120,
  groceries Rs 4,500, rent Rs 15,000 → **spent Rs 19,870**
- Summary card: income Rs 85,000 · expense Rs 19,870 · **net +Rs 65,130**
- Budget card: spent 19,870 / 20,000 = **99% — warn state** (80–99%).
- If you then log another Rs 500 expense: spent 20,370 → **102% — over
  state in coral**, "Rs 370 over".

## Schema: v2 → v3, ONE additive migration

v2 already has `money_categories` (with `archivedAt` — category archive
needs no new column), `transactions` (`amountPaisa` int > 0, `kind`,
`categoryId` FK **restrict**, `note`, `day`), and `monthly_budgets`
(`month` 'YYYY-MM' PK, `amountPaisa` — the OVERALL budget).

**Missing:** a per-category monthly budget. The goal asks for "monthly
budget per expense category and/or overall" — there is nowhere to store
a per-category limit in v2. Justified additive migration:

- NEW TABLE `category_budgets`: `month` TEXT 'YYYY-MM',
  `categoryId` INT REFERENCES money_categories(id) ON DELETE RESTRICT,
  `amountPaisa` INT CHECK >= 0, PRIMARY KEY (month, categoryId).
- Nothing dropped, renamed or retyped; existing rows untouched.

Migration test must prove real v2 data (habits, habit logs, food,
weight, transactions, monthly budget) survives v2 → v3 intact.

## Money rules (hard)

- Money is **integer paisa** everywhere — engine, providers, UI parsing.
  NEVER double/float for money. `0.1 + 0.2 != 0.3` in floats; paisa
  integers cannot drift.
- `parsePaisa(text)` accepts "1250", "1250.5", "1,250.50" → paisa.
  Rejects: empty, non-numeric, negatives, zero, more than 2 decimals,
  and anything over **Rs 1,00,00,000** (10^9 paisa).
- `formatPaisa(paisa)` → Indian/lakh grouping: `Rs 1,25,000.50`.
  `.00` is dropped for whole rupees (`Rs 1,250`). Sign goes before "Rs"
  (`-Rs 370`). ONE formatter for the whole app.
- Transaction `amountPaisa` stays > 0 (DB CHECK); `kind` carries the
  sign. Net = income − expense, computed in paisa.

## Months

Gregorian calendar months in Asia/Kathmandu via `KathmanduDay` /
`clockProvider`. Never `DateTime.now()`. Month keys are 'YYYY-MM';
transactions carry 'YYYY-MM-DD' day keys — a transaction belongs to the
month of its day key. The viewed month can be any past month; **no
future months** (next arrow disabled on the current month).

## Engine (`lib/features/wallet/engine/wallet_engine.dart`)

Pure Dart — no Flutter, no drift, no clock. Inputs are plain snapshots;
providers adapt drift rows. `month` is always passed in.

- `monthTotals(entries, month)` → `{income, expense, net}` in paisa.
  Only transactions whose day key starts with `month` count.
- `categoryBreakdown(entries, month, kind)` → per-category spend sorted
  desc with `amountPaisa` and `share` (fraction of that kind's total;
  0 when total is 0). Income categories get the same treatment with
  `kind: 'income'`.
- `budgetUsage(spentPaisa, limitPaisa)` → `{spent, limit, remaining,
  ratio, state}` where state is `none` (no limit), `ok` (< 80%),
  `warn` (80% ≤ r < 100%), `over` (≥ 100%). `ratio` = spent/limit,
  unclamped (1.02 stays 1.02 — never clamped to 1.0). Limit 0 or null →
  `none`. Remaining can go negative.
- `dailySpendSeries(entries, month)` → one paisa value per day of the
  month (expense only), ascending, length = days in month — for the
  mini chart.
- `compareMonths(current, previous)` → `{currentTotal, previousTotal,
  deltaPaisa, deltaRatio}`; `previousTotal` null when the previous month
  has no transactions → the UI shows "no data" instead of a fake %.
- Month helpers: `addMonths('YYYY-MM', n)`, `daysInMonth('YYYY-MM')`,
  `monthDays('YYYY-MM')` → ordered day keys, `monthLabel('YYYY-MM')` →
  "March 2026".

## Providers (`lib/features/wallet/providers/`)

Same `_combineLatest` pattern as habits/fuel — drift watch streams never
complete, so NEVER `asyncExpand`. Needed:

- `walletCategoriesProvider` — unarchived categories (for chips).
- `walletMonthProvider(month)` — transactions in month + month totals +
  budget usage (overall + per-category) + daily series + prev-month
  comparison, all computed via the engine.
- `allTransactionsProvider` — raw list (edit/delete flows re-read).
- `walletBudgetsProvider(month)` — overall budget + per-category budgets
  for the manage screen.
- `allCategoriesProvider` — incl. archived (manage screen).

## Screens

### Wallet tab (`lib/features/wallet/ui/wallet_screen.dart`)

- Header: "Wallet" + month label + ‹ › arrows (next disabled on current
  month) + "This month" jump when viewing a past month.
- Green summary OrbitCard: **income**, **expense**, **net** (net negative
  → coral). Small daily-spend CustomPainter chart (like WeightChart but
  money, green; flat zero line when empty).
- Budget card: overall budget progress bar with Rs spent/limit +
  remaining or "Rs X over"; warn (80–99%) and over (≥100%, coral) states.
  Then top expense categories WITH budgets: name, spent/limit, progress
  bar, warn/over. If no budget set anywhere → prompt + "Set budget".
- Transactions grouped by day (newest first): category icon + name,
  note, `+Rs …` green for income / `−Rs …` for expense. Tap → edit sheet.
  Delete → confirm-free undo snackbar (re-insert, like food).
- FAB (green) → add sheet. Empty states: no transactions this month,
  no transactions ever.

### Add/Edit sheet (`transaction_sheet.dart`)

- Expense/Income segmented toggle (default Expense).
- Amount field (numeric keyboard, decimal allowed) — parsed via
  `parsePaisa`; error text on invalid.
- Category chips filtered by the chosen kind (unarchived only).
- Note field optional, max 60 chars.
- Date: defaults today; past allowed via a simple day-stepper or date
  picker — must NOT allow future days. Keep it simple: ‹ date › steppers
  bounded [some sane past, today] + "Today" jump, same pattern as Fuel.
- All via `showOrbitSheet` (keyboard-safe, above NavBar — DECISIONS #23).

### Categories & budgets screen (`wallet_manage_screen.dart`)

Reached from a Wallet overflow (⋮) menu → "Manage categories & budgets".

- Categories grouped by kind (Expense / Income). Per category: icon,
  name, archive/unarchive. Add category (name + kind + icon from the
  existing Lucide seed set). Rename inline or via small dialog.
- Delete: only when UNUSED — try delete; FK restrict throws → show
  "Can't delete — it has transactions. Archive it instead?" and offer
  Archive (schema supports `archivedAt`).
- Budgets section for the CURRENT month: overall budget field + per
  expense-category budget fields (only categories that have spending or
  are chosen). "Copy last month's budgets" button.

## Widget test plan

In-memory drift DB + overridden clock, awaited teardown via
`tester.runAsync(db.close)`:

- Add expense → appears in list, expense total updates.
- Add income → income total, net = income − expense.
- Net negative → coral "over"/negative styling present.
- Edit transaction (amount/note/category).
- Delete → undo snackbar restores.
- Month nav: prev shows past month, next disabled on current month.
- Budget: 79% ok, 80% warn, 100%+ over states; no budget → prompt.
- Per-category budget warn/over.
- Amount parsing: "1,250.50" → 125050 paisa; reject "0", "-5",
  "1.234", "200000000" (> Rs 1 crore).
- Category add/rename; delete-used-category blocked with archive offer.
- Sheets: Save hittable above NavBar; keyboard open → NavBar hidden,
  Save still hittable (extend `sheets_navbar_test.dart` or wallet test).
- Engine table tests: paisa math, month boundaries (NPT midnight,
  UTC instant on a different NPT day), empty month, income-only,
  budget 0/missing, prev-month null.

## Finish line

`check.ps1 -Install` green → version `0.6.0+9` → LOG/STATUS/DECISIONS →
secrets grep → PR "Phase 4: Wallet" → merge → tag `v0.6.0-phase4` →
prerelease with APKs.
