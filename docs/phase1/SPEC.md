# Phase 1 — Data foundation spec

## Plain-English summary (for beginners)

A database is just a set of **tables**. Each table is like a spreadsheet:
every **row** is one "thing" (a habit, a meal, a transaction) and every
**column** is one fact about it (its name, the day it happened, how much it
cost). Orbit keeps all of a user's data in one SQLite database inside the
app — nothing leaves the phone.

Phase 1 creates the tables. It stores data and lets the app *watch* tables
for changes; it does **not** calculate streaks, totals or statistics yet —
that is Phase 2+.

Conventions used everywhere:

- **Days** are stored as text `'YYYY-MM-DD'` (e.g. `2026-12-07`) in
  Asia/Kathmandu local time — never as a timestamp, so "what day was this"
  never shifts with time zones.
- **Moments in time** (createdAt, updatedAt) are integers: UTC
  milliseconds since 1970.
- **Money** is integer **paisa** (1 NPR = 100 paisa). `Rs 1,234.50` is
  stored as `123450`. Never floating point — floats lose cents.
- Every schema change bumps `schemaVersion` and ships a migration plus a
  migration test (`test/drift/`).

Streak+ (the app Orbit takes inspiration from) tracks the same kinds of
things — profile, weigh-ins, meals, transactions, plans — so its data
*could* be imported later. No importer is built in this phase; the schema
below is shaped to make that possible (e.g. Streak+'s multiple weigh-ins
per day map to our one-row-per-day `weight_entries` via the daily
representative/mean, documented as an assumption).

## Tables

### `app_meta` (kept from Phase 0)

Key/value store for app-level metadata (schema markers, first-run flags).
Unchanged.

### `habits`

One row per habit the user tracks ("drink water", "gym").

- `id` INTEGER PK, auto-increment.
- `name` TEXT NOT NULL.
- `icon` TEXT — Lucide icon name (e.g. `dumbbell`), nullable.
- `kind` TEXT CHECK IN ('check','count','duration') — how progress is
  measured: once-a-day tick, a counted amount, or minutes.
- `target` INTEGER NULL — goal amount for count/duration; NULL for check.
- `unit` TEXT NULL — e.g. `glasses`, `min`.
- `scheduleMask` INTEGER NOT NULL DEFAULT 127 — bitmask Mon=1 … Sun=64;
  127 = every day.
- `sortOrder` INTEGER NOT NULL DEFAULT 0 — manual ordering.
- `createdAt` INTEGER — UTC ms.
- `archivedAt` INTEGER NULL — soft delete; archived habits keep their logs.

### `habit_logs`

One row per habit per day — "did it / how much".

- `id` INTEGER PK.
- `habitId` INTEGER NOT NULL → `habits.id` ON DELETE CASCADE (deleting a
  habit deletes its logs).
- `day` TEXT NOT NULL — 'YYYY-MM-DD'.
- `value` INTEGER NOT NULL — amount done; `1` for check habits.
- `note` TEXT NULL.
- `createdAt` INTEGER.
- UNIQUE(`habitId`, `day`) — at most one log per habit per day.
- Index on (`habitId`, `day`) and on (`day`).

### `profile`

Exactly one row (enforced by fixed `id = 1`) — the user's body/goals.

- `id` INTEGER PK CHECK (id = 1).
- `name` TEXT NULL.
- `heightCm` REAL NULL.
- `birthYear` INTEGER NULL.
- `kcalTarget` INTEGER NULL — daily calorie goal.
- `proteinTargetG` INTEGER NULL — daily protein goal in grams.
- `updatedAt` INTEGER.

### `weight_entries`

One weigh-in per day (Streak+ allows several; import would store the daily
mean — see assumptions).

- `id` INTEGER PK.
- `day` TEXT NOT NULL, UNIQUE(`day`).
- `weightGrams` INTEGER NOT NULL — grams avoid float drift.

### `food_entries`

One logged food/meal item.

- `id` INTEGER PK.
- `day` TEXT NOT NULL.
- `meal` TEXT CHECK IN ('breakfast','lunch','snack','dinner').
- `name` TEXT NOT NULL — display name snapshot.
- `kcal` INTEGER NOT NULL.
- `proteinG`, `carbsG`, `fatG` REAL NULL — estimates, grams.
- `createdAt` INTEGER.
- Index on (`day`).

### `money_categories`

Spending/income buckets for the Wallet tab.

- `id` INTEGER PK.
- `name` TEXT NOT NULL.
- `icon` TEXT NULL — Lucide icon name.
- `kind` TEXT CHECK IN ('expense','income').
- `sortOrder` INTEGER NOT NULL DEFAULT 0.
- `archivedAt` INTEGER NULL.
- **Seeded in the migration**: expenses Food, Transport, Bills, Shopping,
  Health, Education, Other; income Salary/Tuition, Other.

### `transactions`

One money movement.

- `id` INTEGER PK.
- `day` TEXT NOT NULL.
- `amountPaisa` INTEGER NOT NULL CHECK (> 0) — always positive; `kind`
  carries the direction.
- `kind` TEXT CHECK IN ('expense','income').
- `categoryId` INTEGER NOT NULL → `money_categories.id`
  ON DELETE RESTRICT (can't delete a category that has transactions).
- `note` TEXT NULL.
- `createdAt` INTEGER.
- Index on (`day`).

### `monthly_budgets`

One budget per calendar month.

- `month` TEXT PK — 'YYYY-MM' in Kathmandu time.
- `amountPaisa` INTEGER NOT NULL CHECK (>= 0).

## ER diagram

```mermaid
erDiagram
    habits ||--o{ habit_logs : "has"
    money_categories ||--o{ transactions : "categorizes"
    habits {
        int id PK
        text name
        text icon
        text kind
        int target
        text unit
        int scheduleMask
        int sortOrder
        int createdAt
        int archivedAt
    }
    habit_logs {
        int id PK
        int habitId FK
        text day
        int value
        text note
        int createdAt
    }
    profile {
        int id PK
        text name
        real heightCm
        int birthYear
        int kcalTarget
        int proteinTargetG
        int updatedAt
    }
    weight_entries {
        int id PK
        text day UK
        int weightGrams
    }
    food_entries {
        int id PK
        text day
        text meal
        text name
        int kcal
        real proteinG
        real carbsG
        real fatG
        int createdAt
    }
    money_categories {
        int id PK
        text name
        text icon
        text kind
        int sortOrder
        int archivedAt
    }
    transactions {
        int id PK
        text day
        int amountPaisa
        text kind
        int categoryId FK
        text note
        int createdAt
    }
    monthly_budgets {
        text month PK
        int amountPaisa
    }
```
