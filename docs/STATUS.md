# Orbit — status

Update this file at the end of every session. Newest state on top.

## Current phase & branch

- Phase 6a (Insights, no AI) — **on `phase/6a-insights`, not merged yet**:
  `docs/phase6/INSIGHTS_SPEC.md`, pure-Dart `insights_engine.dart` (+27
  tests), combine-latest providers (+7), the Insights tab with Week /
  30 days cards, "What Coach sees" and a disabled Coach entry (+10).
  No schema change, no packages, no version bump.
- Phase 5 (Plan/Calendar) — **done**, merged via PR #11, tag
  `v0.7.0-phase5`: schema v4 (`plan_items` + `plan_events`), pure-Dart
  engine, providers, Day/Week screens + add/edit sheet.
- `fix/plan-next-up` — MERGED via PR #12: `MinuteTicker`/`nowTickProvider`
  keeps Plan "Next up" honest every minute; no flicker to loading.
- `feat/habit-strength` — MERGED via PR #13, version `0.7.1+12`:
  `habitStrength` 0..100 decayed score per `docs/phase2/STRENGTH.md`
  (90 scheduled days, half-life 12d, partial credit, pending today
  skipped); shown as "Strength" on the habit detail screen.
- Phase 4 fix `fix/drift-cleanup` — MERGED via PR #10, tag
  `v0.6.1-phase4`.
- Phase 4 (Wallet) — merged, tag `v0.6.0-phase4`.
- Last tag `v0.7.1`.

## Done

- Phase 0 — scaffold, theme, widgets, 5-tab shell, empty screens → `v0.1.0-phase0`
- Phase 0.1 — NavBar absolute-position drag-to-preview fix + OFL.txt → `v0.1.1-phase0`
- Phase 1 — data foundation: schema v2 (8 tables + seeded categories), KathmanduDay/Clock/Paisa, 4 repositories → `v0.2.0-phase1`
- Phase 2a — habits engine: pure-Dart streaks/completion/heatmap + providers, no UI → `v0.3.0-phase2`
- Phase 2a-fix — completionRate excludes pending today → `v0.3.1-phase2`
- Phase 2b — habit screens: Today tab habits section, log sheet, add/edit form, detail+heatmap, manage/reorder/archive → `v0.4.0-phase2b`
- Phase 3 — Fuel: kcal card w/ day nav, food entries + recent chips + undo delete, weight log + 30d chart + history screen, kcal target in Settings → `v0.5.0-phase3` (schema stays v2)
- Phase 4 — Wallet: month totals + net, category breakdown, daily-spend chart, overall + per-category budgets (warn ≥80%, over ≥100%), transaction add/edit/delete+undo, categories & budgets manager → schema v3 (`category_budgets`)
- Phase 5 — Plan: `docs/phase5/SPEC.md` (owner decisions 2026-12-08;
  day/week/next-up/exam-strip scope, schema v4, engine API, test plan) +
  pure-Dart `plan_engine.dart` (27 tests) + schema v4 plan tables with a
  v3→v4 migration + `PlanRepository` + plan providers + Day/Week screens
  and add/edit sheet + 29 repo/provider/screen tests.

## Next

Merge `phase/6a-insights`, then Phase 6b (the Coach chat) — see
`docs/ROADMAP.md`; its input format is already fixed in
`docs/phase6/INSIGHTS_SPEC.md` and shown in-app under "What Coach sees".
Backup/restore is still open. Still open in Plan: Settings → Plan manage
list (archive/restore) — the repository already exposes
`getItems(includeArchived: true)` and `unarchiveItem`.

## Known issues / open items

- No CI checks on PRs — merge on green local `scripts/check.ps1` only.
- Streak+ import not built (schema is shaped for it; importer is a later phase).
- haptics depend on the phone's touch-vibration setting.

## How to verify

```
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/check.ps1
```

Runs flutter analyze → flutter test → release APK build; `-Install` also
adb-installs the arm64-v8a APK on the first attached device.
