# Orbit — status

Update this file at the end of every session. Newest state on top.

## Current phase & branch

- Redesign (spec `docs/redesign/REDESIGN-SPEC.md`, mockups `docs/design/redesign/`) — phases
  0-5 **done**. v0.19.0: Orbit Dev app id, attribution guard, schema v8, Mono theme, Today.
  v0.20.0: Plan, Fuel, Wallet, Insights restyles, all sheets, habit sheet and detail.
  v0.21.0 (`0.21.0+29`): Settings hub, Appearance, Preferences (Haptics, Only today's, Show
  paused, View switcher, Shrink nav, Updates, Week starts, Tick effect, Completed last; Day
  starts dropped), sheet size tokens (`OrbitSizes`), Coach screen restyle; v0.21.1 update-check
  hotfix. v0.22.0 (`0.22.0+31`): Coach cards with parameters (habit what-if, weight trend 30/90,
  budget projection). v0.23.0 (`0.23.0+32`): Notes; update notifications (JobScheduler,
  release feed) and in-app install; native Focus alarm groundwork. v0.24.0 (`0.24.0+33`): Focus
  (engine, setup/running screens, stats, Today button, done-by-focus habits, focus coach card), Next
  up looks ahead 7 days, Week starts dropped (always Monday), original tick pop restored behind the
  Tick effect flag, Fuel protein grams only. Redesign plan complete. Task files and owner questions live in `C:\dev\orbit-tasks\`.

- Habit pause — **done**, shipped as v0.18.0 (`0.18.0+26`) via
  `ship/habit-pause` (merges `feat/habit-pause`): schema v7 adds nullable
  `paused_from`/`paused_until` day keys on `habits` (additive migration
  only). A paused day behaves like an unscheduled day — streaks survive
  travel/illness trips, completion rates/strength/heatmap skip the
  window, and Today shows paused habits under a collapsed muted
  "Paused (n)" group with no check action. Pause/resume lives on the
  habit detail screen ("Pause habit…" sheet with from/until pickers,
  open-ended bounds, resume now). Logs on paused days are kept but earn
  nothing. DECISIONS #36. Review fixes on the way out: regenerated the
  v7 schema verification file (wrong codegen artifact), fuller v6
  migration + v6-backup-restore tests, engine edge-case tests (strength,
  steps habits, future/end-today pauses, non-daily schedules), widget
  tests for the Paused section and pause sheet, lucide icon in the
  sheet. Next: Sira uses Orbit daily for 3-4 days, no new features.

- Update-available banner — **done**, shipped as v0.17.0
  (`0.17.0+25`) via `ship/update-banner` (merges
  `feat/update-banner`): Orbit checks GitHub Releases of
  skltn-ez/orbit (max once per 12 hours, on start and on resume; off in
  Settings → About) and shows a card above the Today hero when a newer
  version exists. `kAppVersion` is guarded by `check.ps1` against the
  pubspec version. "Update" opens the arm64 APK (or the release page)
  through the `orbit/open_url` channel, which allows only Orbit GitHub
  URLs in Dart and Kotlin. No schema change, no new packages. Spec
  DECISIONS #35. Review fixes on the way out: "Check now" now waits for
  an in-flight check instead of reporting stale state, and the banner
  buttons were compacted so the card fits 320 px at 1.3x text.
  Next: Sira uses Orbit daily for 3-4 days, no new features.
- Appearance (colour themes) — **done**, shipped as v0.16.0
  (`0.16.0+24`) via `ship/appearance` (merges `feat/appearance`):
  schema v6 `app_settings`, five presets + custom colours, contrast
  checks, Settings → Appearance. Review fixes on the way out:
  `OrbitPalette` value equality (unchanged themes no longer re-emit or
  re-animate), status/navigation bar icon brightness follows a light
  custom ground, Appearance card motion goes through `OrbitMotion`,
  320 px / 1.3x layout test for the screen and both sheets.
  Next: Sira uses Orbit daily for 3-4 days, no new features.
- Today revamp (Blocks) — **done**, shipped as v0.15.0 (`0.15.0+23`)
  via `ship/today-revamp` (merges `feat/today-revamp`): lilac hero with
  the best current streak and a 7-day strip, Fuel/Wallet glance blocks,
  a Next up card, done/pending/steps habit rows, a to-dos card with an
  add row, and the Create new button as the 58 px FAB. New `radius-row`
  (22 px) token; `dayKeyProvider` rollover at midnight NPT + on resume;
  `planNowUpProvider` keeps a running block on Today AND on the Plan
  tab's Next up card. Review fixes on the way out: grouped kcal numbers
  (`formatGroupedInt`), pending today never reads as a missed strip day.
  Next: Sira uses Orbit daily for 3-4 days, no new features.
- Phase 8 (to-dos + habit steps) — **done**, shipped as v0.14.0
  (`0.14.0+22`) via `ship/phase-8-todos-steps` (which also ships
  `feat/today-create-menu`): schema v5 (`todos`, `habit_steps`,
  `habit_step_logs`, one additive migration), To-dos section on Today
  with quick-add, overdue-first ordering, Done (n) collapse and Undo
  delete, a sixth Create new item, Steps kind in the habit editor
  (2..10 rows) with the 2/4 tile and checklist sheet, and partial-credit
  scoring for steps habits (DECISIONS #32, #33). Review fixes on the way
  out: steps checklist archived without stomping `habits.target`, tile
  taps held until the steps set emits, Insights/Coach aggregates score
  steps habits with partial credit too, just-ticked to-dos keep their
  pop, closed Create menu can't block content taps. Next: Sira uses
  Orbit daily for 3-4 days, no new features.
- Phase 7 (motion + consistency) — **done**, shipped as v0.13.0
  (`0.13.0+21`) via `ship/phase-7-motion`: `OrbitMotion` tokens +
  reduce-motion switch, `AnimatedNumber`/`AnimatedProgressBar`/
  `AppearOnMount`/`PopOnChange`, count-ups and sliding bars on
  Today/Fuel/Wallet/Insights, habit-tick pop + haptic (tile tap and
  log-sheet save), rows that fade in once, `orbitPage` transitions for
  pushed routes, and `docs/phase7/CONSISTENCY.md` (17-screen audit +
  fixes). Next: 3-4 days of real use, no new features.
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
- Next tag `v0.29.0` (shared page headers, buttons and confirm sheets on every screen; first release
  signed with the new key, so it needs one uninstall and restore, DECISIONS #39). Previous: `v0.28.2`.

## Done

- Phase 8 — to-dos + habit steps + Today Create new menu, see **Current
  phase** above (v0.14.0).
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

Sira uses Orbit daily for 3-4 days — no new features. A v4 backup must
restore into v5 — already covered by `test/drift` and `backup_test.dart`,
worth one manual try.
The empty-state wording list in `docs/phase7/CONSISTENCY.md` is still
open for the owner.
Backup/restore is done (`v0.8.0-backup`). Still open in Plan: Settings →
Plan manage list (archive/restore) — the repository already exposes
`getItems(includeArchived: true)` and `unarchiveItem`.

## Known issues / open items

- Steps habits count partial days as credit, so a day with 2 of 4 steps
  is not a streak day (DECISIONS #33). Editing a checklist re-scores past
  days, which can move stats the user already saw.
- PRs run analyze and tests on GitHub (`checks`). Signed releases can be built there too once the
  owner has run `scripts/setup-release-secrets.ps1` (`docs/RELEASING.md`).
- Streak+ import not built (schema is shaped for it; importer is a later phase).
- haptics depend on the phone's touch-vibration setting.

## How to verify

```
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/check.ps1
```

Runs flutter analyze → flutter test → release APK build; `-Install` also
adb-installs the arm64-v8a APK on the first attached device.
