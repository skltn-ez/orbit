# Orbit — status

Update this file at the end of every session. Newest state on top.

## Current phase & branch

- Phase 1 (data foundation) — **DONE**, merged to `main`.
- Working branch: none — next work starts on `phase/2-habits` (or similar).
- Version: `0.2.0+3`, tag `v0.2.0-phase1`.

## Done

- Phase 0 — scaffold, theme, widgets, 5-tab shell, empty screens → `v0.1.0-phase0`
- Phase 0.1 — NavBar absolute-position drag-to-preview fix + OFL.txt → `v0.1.1-phase0`
- Phase 1 — data foundation: schema v2 (8 tables + seeded categories), KathmanduDay/Clock/Paisa, 4 repositories → `v0.2.0-phase1`

## Next

Phase 2 — habits engine. Split into two steps:

- (a) Engine — streak/completion/heatmap logic + providers + tests
  (**this phase**, pure Dart, no UI).
- (b) Today/habit screens — separate later step, guided walkthrough.

Behaviour spec lives in `C:\dev\streak-plus\docs\plus` and
`C:\dev\flightdeck\docs` (READ-ONLY). First task: `docs/phase2/SPEC.md`.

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
