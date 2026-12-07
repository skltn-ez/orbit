# Orbit roadmap

Orbit is a personal day tracker. Every part of your life owns a colour:
lilac `habit` (habits, coach), yellow `food` (Fuel), green `money` (Wallet),
blue `train` (training, calendar). Dark-only "Blocks" design — see
`docs/design/DESIGN-SYSTEM.md`.

Phase 0 (this scaffold) ships the shell only: navigation, theme, database
foundation and honest empty tabs. No features yet.

## Phase 1 — Data foundation

- Drift schema for all entities: habits, habit logs, foods/meals, wallet
  transactions & budgets, workouts/classes, calendar events, coach messages.
- Local-date keys in Asia/Kathmandu (`core/utils/local_clock.dart`).
- Repositories + Riverpod providers per feature (`data/` layer).
- Migration tests for every schema version (`test/drift/`).

## Phase 2 — Habits engine (owner-guided)

- Habit CRUD, daily check-off, streaks, heatmap (habit-low/mid/solid).
- Today tab becomes real: hero streak Block + today's habit rows.
- Insights tab: consistency stats. Behaviour spec: streak-plus docs
  (READ-ONLY reference — never copy code; Streak is GPL).

## Phase 3 — Fuel

- Food logging, calorie hero Block, macro targets, daily totals.
- Fuel tab + add-food FAB (`food` yellow).

## Phase 4 — Wallet

- Transactions, categories, monthly budget hero ("Budget left"),
  over-budget `alert` states.
- Wallet tab + add-transaction FAB (`money` green).

## Phase 5 — Calendar / Plan

- Events, classes, workouts on a calendar; Plan tab with
  SegmentedSelector + SegmentPager (Timeline / Schedule segments).
- Plan area colour `train` blue.

## Phase 6 — Coach

- Chat UI per design system (user bubble `habit`, coach bubble `surface`,
  composer pill). AI client behind a provider interface; honest offline
  empty state until keyed.

## Phase 7 — Widgets & polish

- Android home-screen widgets (streak, today's habits, calories, budget).
- Reduce-motion audit, haptics pass, NPR number formatting everywhere,
- empty-state copy review, release hardening.
