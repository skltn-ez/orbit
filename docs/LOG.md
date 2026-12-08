# Orbit — session log

Append-only, newest first. One entry per working session.

Template:

```
## YYYY-MM-DD — <agent/model> — <branch>
- Task: …
- Changed: … (files/areas)
- Commits: <hashes>
- Checks: analyze ✅/❌ · tests N passed · build ✅/❌ · installed ✅/❌
- Notes / assumptions / left undone: …
```

## 2026-12-08 — Devin — fix/sheets-navbar

- Task: Fix bottom sheets rendering under the floating NavBar + NavBar riding the keyboard; allow clearing food macros on edit.
- Changed: lib/core/widgets/orbit_sheet.dart (new shared helper: useRootNavigator + isScrollControlled); all 4 sheets switched to it (habit_log_sheet, food_entry_sheet, weight_sheet, kcal_target_sheet); OrbitShell hides NavBar while viewInsets.bottom > 0; updateFoodEntry macro params -> Value<double?>?; repo + widget tests; version 0.5.1+8; STATUS/DECISIONS #23-24.
- Commits: 2400bed sheets/navbar fix, f4640b7 macro clear, 8d99169 tests, a6b87ee docs/version
- Checks: analyze ✅ · tests (see below) · build/install via check.ps1 -Install
- Notes / assumptions / left undone: sheets stay on branch navigators' contexts but the modal itself is pushed on the ROOT navigator, so it covers the whole shell incl. NavBar; NavBar unmounts (not just hides) while keyboard is open — drag preview resumes on close; blank macro field on edit now writes NULL (was: kept old value); other updateFoodEntry callers unaffected (only the sheet calls it).

## 2026-12-08 — Devin — phase/3-fuel

- Task: Phase 3 — Fuel tab (food calories + weight), pure-Dart engine + providers + screens.
- Changed: docs/phase3/{SPEC,CODE_TOUR}.md; lib/features/fuel/{engine,fuel_engine.dart, providers/fuel_providers.dart, ui/{fuel_screen,food_entry_sheet,weight_sheet,weight_chart,weight_screen,kcal_target_sheet,fuel_format}.dart}; settings kcal-target row; router /fuel/weight; widget-test teardown now closes DB via runAsync; version 0.5.0+7; STATUS/DECISIONS.
- Commits: c3fda21 spec, a7ae18c teardown, 71eb98f engine, 577b0c6 providers, 8bd37a6 fuel tab, 70508af weight+settings, dcc4d4c tests, <docs commit>
- Checks: analyze ✅ · tests 167 passed · build/install via check.ps1 (see below)
- Notes / assumptions / left undone: schema stays v2 (DECISIONS #20); weight near-window ±3d, on-target ±10%, avg skips unlogged days (#22); food macro fields can't be cleared on edit (repo update treats null as absent) — minor; recent-chip dedupe key = meal+name+kcal; weight card on past days shows that day's weigh-in, trend only on today.

## 2026-12-07 — Devin — chore/app-icon

- Task: Custom launcher icon for Orbit.
- Changed: android/app/src/main/res mipmap icons (legacy PNGs all densities + adaptive foreground PNGs + mipmap-anydpi-v26/ic_launcher.xml + values/colors.xml); scripts/make_icon.py generator.
- Commits: <this commit>
- Checks: release build PASS · installed on A24 via adb install -r PASS (analyze/tests unaffected — resources only)
- Notes: design = Blocks palette — ground #121214 bg, lilac #C4B5FD planet, habit-mid #8B7BD0 orbit ring, ink #F4F4F5 moon; adaptive icon + monochrome layer for Android 13+ themed icons; legacy PNGs kept for API <26.

## 2026-12-07 — Devin — phase/2b-habit-screens

- Task: Phase 2b — habit screens on top of the Phase 2 engine (Today rows, log sheet, add/edit form, detail+heatmap, manage/reorder/archive) + owner code tour.
- Changed: lib/features/habits/ui/* (5 screens/widgets); today_screen.dart rewrite; router.dart routes; habit_repository.dart (reorderHabits, sortOrder auto, clearable target/unit); habit_providers.dart (allHabits/habitLogs/todayHabitBoard + _combineLatest fix); widget tests + fake-async teardown fix; docs/phase2/{SCREENS,CODE_TOUR}.md; STATUS/DECISIONS; version 0.4.0+6.
- Commits: 497e7c7 (spec), 59d87b7 (repo+providers), b15f35e (screens), d9d134b (tests), e56e565 (docs/version)
- Checks: analyze ✅ · tests 131 passed · build ✅ · installed ✅ (see below)
- Notes / assumptions / left undone: schedule edits recalc all streaks (engine uses current mask, DECISIONS #17); count/duration sheets allow above-target values; heatmap cell taps open the same log sheet for past days; widget tests leak in-memory DB — db.close() hangs in fake-async teardown (DECISIONS #19); _combineLatest replaces asyncExpand which stalls on never-completing drift streams (DECISIONS #18).

## 2026-12-07 — Devin — fix/completion-rate-today

- Task: Owner correction — completionRate must leave a pending today out of both numbers (counts only once done).
- Changed: habit_engine.dart completionRate; SPEC.md rule 5 + API note; engine tests updated + new pending-today cases; DECISIONS.md #16.
- Commits: f648e8c (+ version bump)
- Checks: analyze ✅ · tests 120 passed · build/install via check.ps1 (see below)
- Notes: pending today was previously counted as scheduled-not-done in the denominator; now skipped entirely until done.

## 2026-12-07 — Devin — phase/2-habits

- Task: Phase 2a — habits engine (pure Dart + providers, no UI).
- Changed: docs/phase2/SPEC.md; lib/features/habits/engine/habit_engine.dart; lib/features/habits/providers/habit_providers.dart; tests (engine table-driven, providers with in-memory DB + fixed clock); AGENTS.md PS-ASCII rule; STATUS/DECISIONS updates; version 0.3.0+4.
- Commits: 2762833 (doc fixes), spec commit, engine commit, providers commit, version bump
- Checks: analyze ✅ · tests 119 passed · build ✅ · installed (see below)
- Notes / assumptions / left undone: start day = earliest of createdAt-day and first-log-day (early log = evidence of earlier existence); unscheduled days neither break nor extend streaks; logs on unscheduled days ignored; archived habits keep own stats but excluded from aggregates; heatmap null = unscheduled/future/pre-start, 0..3 thresholds in SPEC. Screens deferred to guided Phase 2b.

## 2026-12-07 — Devin — main (phase/1-data merged)

- Task: Phase 1 — data foundation.
- Changed: docs/phase1/SPEC.md; lib/core/db (schema v2, migration, seeds); lib/core/time (KathmanduDay, Clock); lib/core/money (Paisa); lib/features/{habits,fuel,wallet,profile}/data repositories; tests (migration, constraints, time, money, repos); version 0.2.0+3.
- Commits: 428d989, 15966d9, 9b6372e, 8eea682, eeb0ff9, d814662 (merge bbdeaf0)
- Checks: analyze ✅ · tests 79 passed · build ✅ · installed ✅ (adb install -r, Success)
- Notes / assumptions / left undone: Streak+ allows multiple weigh-ins/day; Orbit stores one/day (importer would store daily mean — no importer built). Category seed icons chosen by agent. PR had no CI; merged on clean state.

## 2026-12-07 — Devin — main (phase/0.1 fixes, no branch)

- Task: Phase 0.1 — fix NavBar drag-to-preview inversion + add font licence.
- Changed: lib/app/shell*.dart, lib/core/widgets/nav_bar.dart, router (preload branches, navigatorContainerBuilder), OrbitApp(router:) test override; assets/fonts/OFL.txt; README credits; NavBar + shell tests; version 0.1.1+2.
- Commits: 19711bc, 1fc9945, 5a737bc (plus 4f222fb MIT license by owner)
- Checks: analyze ✅ · tests 28 passed · build ✅ · installed ✅
- Notes / assumptions / left undone: root cause = old code used accumulated swipe delta with wrong sign instead of absolute finger position; preview needed StatefulShellBranch preload:true. Haptics depend on phone touch-vibration setting.

## 2026-12-07 — Devin — main

- Task: Phase 0 — scaffold Orbit (com.sira.orbit, android only).
- Changed: full app scaffold; theme ThemeExtensions from tokens.json; drift scaffold schemaVersion 1; core widgets (Block, OrbitCard, SegmentedSelector+SegmentPager, AddFab, NavBar); 5-tab shell with honest empty screens; Settings/About; AGENTS.md, ROADMAP, README; release signing via key.properties; version 0.1.0+1.
- Commits: bd01f8d, 42f42d1, b0e17f5, f8d268c, 5b1b01b, 4ce3471, c9edd9b, ffc0d24
- Checks: analyze ✅ · tests 22 passed · build ✅ · installed ❌ (no device attached at the time)
- Notes / assumptions / left undone: orbit.jks regenerated (old password unknown; old file kept as orbit.jks.old); release signing fails closed without key.properties; FABs show "coming later" snackbars; no fake data.
