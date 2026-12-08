# Orbit — status

Update this file at the end of every session. Newest state on top.

## Current phase & branch

- Phase 7 polish (motion + consistency) — branch `feat/motion-polish`,
  not merged: `OrbitMotion` tokens + reduce-motion switch,
  `AnimatedNumber`/`AnimatedProgressBar`/`AppearOnMount`/`PopOnChange`,
  count-ups and sliding bars on Today/Fuel/Wallet/Insights, habit-tile
  tick pop, rows that fade in once, `orbitPage` transitions for pushed
  routes, and `docs/phase7/CONSISTENCY.md` (17-screen audit + fixes).
  No packages, no schema change, version still `0.12.1+20`.
- Final app icon — `chore/final-icon`, version `0.12.1+20`: replaced the
  PR #6 placeholder icon (scripts/make_icon.py, now removed) with the
  final Orbit icon — adaptive icon XML drawables (foreground,
  background, monochrome for Android 13 themed icons), per-density
  launcher + round PNGs, `android:roundIcon` in the manifest, and icon
  sources (SVG truth + PNGs + README) under `docs/design/icon/`.
- Wallet redesign — MERGED via PR #20, tag `v0.12.0`, version
  `0.12.0+19`: hero "Spent" block with comparison pill, "Where it went"
  donut breakdown card, budget pills/rows polish, transaction row icons
  and income pills, compact Coach wallet cards. `compareMonths` now
  receives unfiltered transactions so month-over-month comparison sees
  previous-month spend. Spec: `docs/design/DESIGN-SYSTEM.md`.
- Coach cards — MERGED via PR #19, tag `v0.11.0`,
  version `0.11.0+18`: model may emit `[[card:<id>]]` tags (7 ids, max
  2); app renders the same widgets the tabs use from local providers
  only — Wallet/Plan/Insights cards extracted verbatim, nothing new in
  the OpenRouter request. Spec: `docs/phase6/COACH_CARDS.md`.
- Coach polish — MERGED via PR #18, tag `v0.10.2`, version `0.10.2+17`:
  tiny in-app markdown renderer (bold + bullets, markers stripped),
  insight-first ~90-word system prompt, clearer coachContext wording
  (today/tomorrow, pluralised counts, no duplicate weakest), 360dp-safe
  Coach header.
- `fix/coach-network` — MERGED via PR #17, tag `v0.10.1`, version
  `0.10.1+16`: INTERNET permission in the main manifest (release builds
  could not reach OpenRouter), honest socket-error categories with a
  Details expander, `check.ps1` TAB-based adb serial parsing +
  `-SelfTest` + manifest guard.
- Phase 6b (Coach chat) — MERGED via PR #16, tag `v0.10.0-phase6b`,
  version `0.10.0+15`:
  `docs/phase6/COACH_SPEC.md`, OpenRouter key in
  `flutter_secure_storage` 11.2.0 (masked in UI, `allowBackup=false`),
  `CoachClient` over `dart:io HttpClient` with typed errors, Settings →
  Coach section (key save/mask/remove/test, model + free-models picker,
  period default), Insights → Coach chat screen (period chip, quick
  prompts, privacy notice, in-memory history capped at 10 turns).
  Schema stays v4. Next phase = Phase 7 polish.
- Phase 6a (Insights, no AI) — MERGED via `ship/phase-6a-insights`, tag
  `v0.9.0-phase6a`, version `0.9.0+14`:
  `docs/phase6/INSIGHTS_SPEC.md`, pure-Dart `insights_engine.dart`,
  combine-latest providers, the Insights tab with Week / 30 days cards,
  "What Coach sees" and a disabled Coach entry. No schema change, no
  packages.
- Backup/restore — MERGED via PR #14, tag `v0.8.0-backup`, version
  `0.8.0+13`: `docs/backup/SPEC.md`, `VACUUM INTO` export via
  `file_picker` 13.4.1 save dialog, validated restore with safety copies
  (last 3) + automatic rollback. Schema stays v4.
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
- Backup/restore — `docs/backup/SPEC.md`; export `VACUUM INTO` temp →
  file_picker save (`orbit-backup-YYYY-MM-DD-HHMM.db`, Kathmandu);
  restore validates then safety-copies (last 3 in `documents/safety/`),
  swaps `orbit.sqlite`, reopens via provider invalidation (migrations
  run), rolls back on failure → `v0.8.0-backup`.
- Last tag `v0.11.0`.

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

Phase 7 polish (motion + consistency) is on `feat/motion-polish`; still
open for Phase 7: Android home-screen widgets, a haptics pass and the
release hardening items in `docs/ROADMAP.md`. The empty-state wording
list in `docs/phase7/CONSISTENCY.md` is the cheapest remaining win.
Backup/restore is done (`v0.8.0-backup`). Still open in Plan: Settings →
Plan manage list (archive/restore) — the repository already exposes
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
