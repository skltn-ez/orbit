# Orbit — status

Update this file at the end of every session. Newest state on top.

## Current phase & branch

- Phase 2 (habits) — **COMPLETE**: engine + providers + all habit screens
  (Today rows, log sheet, add/edit form, detail + heatmap, manage).
  Merged via PR on `phase/2b-habit-screens`.
- Version: `0.4.0+6`, tag `v0.4.0-phase2b`.

## Done

- Phase 0 — scaffold, theme, widgets, 5-tab shell, empty screens → `v0.1.0-phase0`
- Phase 0.1 — NavBar absolute-position drag-to-preview fix + OFL.txt → `v0.1.1-phase0`
- Phase 1 — data foundation: schema v2 (8 tables + seeded categories), KathmanduDay/Clock/Paisa, 4 repositories → `v0.2.0-phase1`
- Phase 2a — habits engine: pure-Dart streaks/completion/heatmap + providers, no UI → `v0.3.0-phase2`
- Phase 2a-fix — completionRate excludes pending today → `v0.3.1-phase2`
- Phase 2b — habit screens: Today tab habits section, log sheet, add/edit form, detail+heatmap, manage/reorder/archive → `v0.4.0-phase2b`

## Next

Phase 3 — Fuel tab (owner-guided): food logging, calorie hero Block,
macro targets, daily totals. `weight_entries`/`food_entries`/`profile`
tables and `FuelRepository` already exist from Phase 1; screens are new.
Behaviour spec: `C:\dev\streak-plus\docs\plus` + `C:\dev\flightdeck\docs`
(READ-ONLY). See `docs/ROADMAP.md` Phase 3.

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
