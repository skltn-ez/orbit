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

## 2026-12-22 — Claude — claude/project-thread-szt4nm (update-test fixtures)

- Task: fix 16 update tests that failed on main after the 0.29.0 bump and stopped the release.
- Changed: the update tests used 0.29.0 as their "newer version". They now use 99.0.0 and 99.1.0, so a version bump no longer needs fixture edits. No app code.
- Commits: this branch.
- Checks: the 51 tests in the affected files pass locally on Flutter 3.41.9; the full suite runs in `checks` on the PR · installed — (no app change)
- Notes / assumptions / left undone: v0.29.0 was not published by the failed run.

## 2026-12-22 — Claude — claude/project-thread-szt4nm (ship v0.29.0)

- Task: ship v0.29.0 — the shared UI components merged since v0.28.2, first release signed with the new key.
- Changed: pubspec 0.29.0+46, kAppVersion 0.29.0, STATUS, LOG.
- Commits: this branch.
- Checks: `checks` runs on the PR; the `release` workflow runs analyze and tests again before it signs · installed — (owner installs from the release)
- Notes / assumptions / left undone: the owner restored a real backup in Orbit Dev and reports the data came across. v0.28.2 cannot update to this version: last backup, uninstall, install, restore (docs/RELEASING.md).

## 2026-12-22 — Claude — claude/project-thread-szt4nm (certificate switch)

- Task: make the release workflow accept the new signing key the owner created today.
- Changed: `ORBIT_CERT_SHA256` in `release.yml`, DECISIONS #39. No app code, no version bump.
- Commits: this branch.
- Checks: `checks` and `test-build` run on the PR · installed — (no app change)
- Notes / assumptions / left undone: next is a `publish=false` run, then the restore test in Orbit Dev. Publish nothing before that passes.

## 2026-12-22 — Claude — claude/project-thread-szt4nm (new signing key)

- Task: prepare a new signing key and a way to prove a restore before anything is uninstalled (DECISIONS #39).
- Changed: `scripts/new-signing-key.ps1`, `.github/workflows/dev-apk.yml`, `scripts/release/check_dev_apk.sh`, FileProvider authority follows the app id, `release.yml` test build, RELEASING, DECISIONS. No Dart code, no version bump.
- Commits: this branch.
- Checks: key script run in PowerShell 7 with a stand-in for gh; analyze, tests and both APK builds run on the PR · installed — (no device here)
- Notes / assumptions / left undone: `ORBIT_CERT_SHA256` still holds the old certificate until the owner has created the key.

## 2026-12-22 — Claude — claude/project-thread-szt4nm

- Task: build signed Orbit releases on GitHub so the phone can update from them.
- Changed: `.github/workflows/release.yml`, `scripts/release/`, `scripts/setup-release-secrets.ps1`, `docs/RELEASING.md`, DECISIONS #38, AGENTS, STATUS. No app code, no version bump.
- Commits: this branch.
- Checks: release scripts tested against the v0.28.2 APK and a throwaway key; analyze and tests run by `checks` on the PR · installed — (no app change)
- Notes / assumptions / left undone: signing needs the owner to run the setup script once; after that do a `publish=false` run before the first real release.

## 2026-12-13 — Orchestrator — ship/v0.28.2

- Task: ship v0.28.2 — auto backup folder writes and safe pruning
- Changed: pubspec 0.28.2+45, kAppVersion 0.28.2, update-test fixtures, STATUS, LOG.
- Commits: this ship commit (ship.sh).
- Checks: analyze ✅ · tests 1374 passed, 1 skipped · build ✅ (scripts/check.ps1) · installed — (GitHub prerelease only)
- Notes / assumptions / left undone: none.

## 2026-12-13 — Orchestrator — ship/v0.28.1

- Task: ship v0.28.1 — categories and budgets polish
- Changed: pubspec 0.28.1+44, kAppVersion 0.28.1, update-test fixtures, STATUS, LOG.
- Commits: this ship commit (ship.sh).
- Checks: analyze ✅ · tests 1374 passed, 1 skipped · build ✅ (scripts/check.ps1) · installed — (GitHub prerelease only)
- Notes / assumptions / left undone: none.

## 2026-12-13 — Orchestrator — ship/v0.28.0

- Task: ship v0.28.0 — automatic daily backups to a chosen folder
- Changed: pubspec 0.28.0+43, kAppVersion 0.28.0, update-test fixtures, STATUS, LOG.
- Commits: this ship commit (ship.sh).
- Checks: analyze ✅ · tests 1366 passed, 1 skipped · build ✅ (scripts/check.ps1) · installed — (GitHub prerelease only)
- Notes / assumptions / left undone: none.

## 2026-12-12 — Orchestrator — ship/v0.27.6

- Task: ship v0.27.6 — calendar imports all-day events and non-weekly repeats, full-day strip
- Changed: pubspec 0.27.6+42, kAppVersion 0.27.6, update-test fixtures, STATUS, LOG.
- Commits: this ship commit (ship.sh).
- Checks: analyze ✅ · tests 1346 passed, 1 skipped · build ✅ (scripts/check.ps1) · installed — (GitHub prerelease only)
- Notes / assumptions / left undone: none.

## 2026-12-12 — Orchestrator — ship/v0.27.5

- Task: ship v0.27.5 — calendar sync reads Google event durations, in-sync count
- Changed: pubspec 0.27.5+41, kAppVersion 0.27.5, update-test fixtures, STATUS, LOG.
- Commits: this ship commit (ship.sh).
- Checks: analyze ✅ · tests 1334 passed, 1 skipped · build ✅ (scripts/check.ps1) · installed — (GitHub prerelease only)
- Notes / assumptions / left undone: none.

## 2026-12-12 — Orchestrator — ship/v0.27.4

- Task: ship v0.27.4 — haptics on Focus, Plan, Notes editor and steppers
- Changed: pubspec 0.27.4+40, kAppVersion 0.27.4, update-test fixtures, STATUS, LOG.
- Commits: this ship commit (ship.sh).
- Checks: analyze ✅ · tests 1334 passed, 1 skipped · build ✅ (scripts/check.ps1) · installed — (GitHub prerelease only)
- Notes / assumptions / left undone: none.

## 2026-12-12 — Orchestrator — ship/v0.27.3

- Task: ship v0.27.3 — calendar sync: weekly plans visible, skip reasons, direction setting
- Changed: pubspec 0.27.3+39, kAppVersion 0.27.3, update-test fixtures, STATUS, LOG.
- Commits: this ship commit (ship.sh).
- Checks: analyze ✅ · tests 1325 passed, 1 skipped · build ✅ (scripts/check.ps1) · installed — (GitHub prerelease only)
- Notes / assumptions / left undone: none.

## 2026-12-12 — Orchestrator — ship/v0.27.2

- Task: ship v0.27.2 — wallet sheet matches the mockup, compact date list, archived category in edit
- Changed: pubspec 0.27.2+38, kAppVersion 0.27.2, update-test fixtures, STATUS, LOG.
- Commits: this ship commit (ship.sh).
- Checks: analyze ✅ · tests 1315 passed, 1 skipped · build ✅ (scripts/check.ps1) · installed — (GitHub prerelease only)
- Notes / assumptions / left undone: none.

## 2026-12-12 — Orchestrator — ship/v0.27.1

- Task: ship v0.27.1 — wallet sheet fixes: keypad after note, date overlay, header
- Changed: pubspec 0.27.1+37, kAppVersion 0.27.1, update-test fixtures, STATUS, LOG.
- Commits: this ship commit (ship.sh).
- Checks: analyze ✅ · tests 1309 passed, 1 skipped · build ✅ (scripts/check.ps1) · installed — (GitHub prerelease only)
- Notes / assumptions / left undone: none.

## 2026-12-12 — Orchestrator — ship/v0.27.0

- Task: ship v0.27.0 — two-way Google calendar sync, slider logging for count and duration habits, add transaction sheet polish
- Changed: pubspec 0.27.0+36, kAppVersion 0.27.0, update-test fixtures, STATUS, LOG.
- Commits: this ship commit (ship.sh).
- Checks: analyze ✅ · tests 1302 passed, 1 skipped · build ✅ (scripts/check.ps1) · installed — (GitHub prerelease only)
- Notes / assumptions / left undone: none.

## 2026-12-12 — Devin — feat/calendar-sync

- Task: merge origin/main into feat/calendar-sync; resolve
  plan_manage_screen.dart keeping both Calendar sync and Kind emoji
  sections; verify sync not broken by #80/#81; report at
  C:\dev\orbit-tasks\45-report.md.
- Changed: merge commit 8dcd81f (plan_manage_screen.dart import +
  section union only).
- Commits: 8dcd81f.
- Checks: analyze ✅ · tests 1290 passed, 1 skipped · build ✅
  (flutter build apk --debug) · installed — (task says no adb).
- Notes: plan sheet fixed height (#81) and emoji kinds (#80) are
  sheet/provider-side; sync engine/service/tests untouched and green.

## 2026-12-12 — Orchestrator — ship/v0.26.0

- Task: ship v0.26.0 — Today collapse and nav on all tabs, Today quote, Wallet calculator, emoji icons, plan sheet height, habit card spacing
- Changed: pubspec 0.26.0+35, kAppVersion 0.26.0, update-test fixtures, STATUS, LOG.
- Commits: this ship commit (ship.sh).
- Checks: analyze ✅ · tests 1238 passed, 1 skipped · build ✅ (scripts/check.ps1) · installed — (GitHub prerelease only)
- Notes / assumptions / left undone: none.

## 2026-12-12 — Orchestrator — ship/v0.25.0

- Task: ship v0.25.0 — Notes editor, Plan day strip and month calendar, Plan manage list, Wallet FAB, update install fix
- Changed: pubspec 0.25.0+34, kAppVersion 0.25.0, update-test fixtures, STATUS, LOG.
- Commits: this ship commit (ship.sh).
- Checks: analyze ✅ · tests 1160 passed, 1 skipped · build ✅ (scripts/check.ps1) · installed — (GitHub prerelease only)
- Notes / assumptions / left undone: none.

## 2026-12-12 — Orchestrator (Claude Code) — ship/v0.24.0

- Task: ship v0.24.0 — Focus (engine, setup/running screens, stats, Today button, done-by-focus
  habits, focus coach card), Next up looks ahead 7 days, owner answers (Week starts dropped, original
  tick pop restored behind the Tick effect flag, Fuel protein grams only). Completes the redesign plan.
- Changed: pubspec 0.24.0+33, kAppVersion 0.24.0, update-test fixtures, STATUS, LOG. Features merged
  via #65 (Devin), #66 (Pi), #67 (OpenCode), #68 and #69 (Devin).
- Commits: this ship commit.
- Checks: analyze ✅ · tests 1097 passed, 1 skipped · build ✅ (scripts/check.ps1) · installed — (GitHub prerelease only, per owner)
- Notes / assumptions / left undone: a stored prefs.weekStart is ignored, not deleted. Freepi added as
  a Pi provider for builders (orchestration tooling only, nothing in the app).

## 2026-12-12 — Orchestrator (Claude Code) — ship/v0.23.0

- Task: ship redesign phase 7 (Notes) plus owner-requested update work as v0.23.0 (0.23.0+32).
- Merged: #61 Notes (OpenCode): screen with search, filters, groups (Pinned / Today / This week /
  Earlier), note sheet (pin, habit or day tag), Today header button, speed-dial Note, habit detail
  section; a test proves note text never reaches the Coach context or logs. #62 native Focus
  alarm (Devin): `FocusAlarm.kt` exact alarm with inexact fallback, notification channel,
  `lib/core/alarm/focus_alarm.dart` (unused until the Focus screens). #63 update notifications
  and in-app install (Devin): periodic `JobScheduler` check of `releases.atom`, one notification per
  version, `DownloadManager` + `FileProvider` install with the unknown-apps prompt, browser
  fallback; Install on the Today banner, the Check now snackbar and the Orbit card.
- Owner reports handled: Check now had no install option (Settings only showed a snackbar).
- Builders: Pi task 31 stopped after 18 min without commits; its work went into #63.
- Release fixes: update-check test fixtures bumped (next version 0.24.0).
- Checks: analyze ✅ · tests 1015 passed, 1 skipped · release APK built by check.ps1.

## 2026-12-12 — Orchestrator (Claude Code) — ship/v0.22.0

- Task: ship redesign phase 6 as v0.22.0 (0.22.0+31).
- Merged: #59 Coach cards with parameters (Devin): `[[card:<id> key=value]]` parser (max 2 per
  reply, old ids unchanged), registry validating ids/keys/types/ranges/habit names (invalid cards
  dropped whole), local engines for `habit_whatif`, `weight_trend days=30|90`,
  `budget_projection` (integer paisa); card controls recompute locally; the system-prompt card list
  is generated from the registry. `focus_vs_goal` waits for Focus (v0.24). Coach screen restyle
  shipped earlier in v0.21.0 (#55).
- Release fixes: update-check test fixtures bumped (next version 0.23.0).
- Checks: analyze ✅ · tests 972 passed, 1 skipped · release APK built by check.ps1.

## 2026-12-12 — Orchestrator (Claude Code) — fix/update-fallback (v0.21.1)

- Task: hotfix v0.21.1 (0.21.1+30). Owner report: Check now said "You're up to date" while
  v0.20.0 was on GitHub.
- Cause: the unauthenticated GitHub API allows 60 requests/hour per public IP; the owner's ISP
  shares one IPv4 across customers (CGNAT), so the API answered 403 and `check()` turned every
  failure into "no update".
- Fix: `UpdateChecker.check()` returns `UpdateCheckResult` (info + failed). On a non-200 or error
  from the API it falls back to `https://github.com/skltn-ez/orbit/releases.atom` (no API limit),
  parsed with RegExp (absolute or relative tag links; non-version tags skipped), APK URL built
  from the tag. The Orbit card says "Couldn't reach GitHub. Try again later." when both fail and
  "You're up to date" only after a real check. Built by Pi; orchestrator fixed the link regex
  (Pi assumed relative links; the real feed is absolute) and added a real-feed test.
- Checks: analyze ✅ · tests 935 passed, 1 skipped · release APK built by check.ps1.

## 2026-12-12 — Orchestrator (Claude Code) — ship/v0.21.0

- Task: ship redesign phase 5 as v0.21.0 (0.21.0+29).
- Merged: #50 `OrbitSizes` sheet size tokens; #51 Appearance (live preview, theme list with
  Mono first, Done colour, Corners); #52 Preferences + flags in `app_settings` (`prefs.*`,
  carried by backups; every haptic goes through `orbitHaptic`); #53 Settings hub (Orbit card,
  App / Areas / Coach / Data groups, backup and restore in a sheet; update switch now only in
  Preferences); #54 Completed last (default Off) + Tick effect pop (default On); #55 Coach
  screen restyle (header without the period chip, starters, Copy/Retry, inline errors);
  #56 Week starts (default Mon; calendar-week grids follow it, rolling 7-day windows stay).
- Owner decisions: QUESTIONS #8-10 answered; #15 defaults used (Day starts dropped); #16 Fuel
  row shows the calorie target only.
- Builders: OpenCode back on free models with freellmapi fallback (run-opencode.sh); Pi added
  on freellmapi (run-pi.sh) and replaces Haiku subagents; scorecard in
  `C:\dev\orbit-tasks\SCORECARD.md`.
- Release fixes: update-check test fixtures bumped (next version 0.22.0).
- Checks: analyze ✅ · tests 934 passed, 1 skipped · release APK built by check.ps1.
- Left open: Coach cards (task 25, Devin), Notes (#27 branch waiting for v0.23), Focus engine
  (task 28, Pi fix-up running).

## 2026-12-12 — Orchestrator (Claude Code) — ship/v0.20.0

- Task: ship redesign phase 4 as v0.20.0 (0.20.0+28).
- Merged: #41 Wallet (spent hero, grey donut, budget alert, day-grouped items); #42 Insights
  (Ask Coach, habit chips, 90-day heatmap, stats; period switch and Plan card removed per
  owner decision 9); #43 Plan (week strip, countdown ring, NOW line, week cards); #44 Fuel +
  weight history (7-day average over days with entries, DECISIONS #22); #45 habit sheet
  (route opens a sheet, lucide icon grid, Weekly N times as an even weekday mask, Focus
  toggle hidden until v0.24), Pause sheet, habit detail (tiles, month calendar, Mark done /
  Undo); #46 transaction sheet + DonutChart track and second centre line (decision 10) +
  Wallet header button; #47 Log food (meal-aware CTA, meal preselect), Log weight (0.1 kg
  steppers, real tiles), kcal target; #48 add-to-plan sheet + Today Next up Mono card hidden
  when the day is empty (decision 8).
- Owner changes: releases go to GitHub only (no phone install). OpenCode is back as a
  builder via `C:\dev\orbit-tasks\run-opencode.sh` (free OpenCode models first, freellmapi
  on limits); its first task is the sheet size tokens cleanup.
- Release fixes: update-check test fixtures bumped (next version 0.21.0).
- Checks: analyze ✅ · tests 856 passed, 1 skipped · release APK built by check.ps1.
- Left open: sheets still hold size literals (task 19, OpenCode); QUESTIONS #11-14 defaults
  in use (validation unchanged, "Edit habit"/"Save", Focus toggle hidden, Mark done/Undo on
  tapped day).

## 2026-12-11 — Orchestrator (Claude Code) — ship/v0.19.0

- Task: ship redesign phases 0-3 as v0.19.0 (0.19.0+27).
- Merged: #30 debug builds install as "Orbit Dev" (com.sira.orbit.dev; release key check only
  for release tasks); #31 commit-msg hook + check.ps1 step rejecting AI attribution lines
  (`scripts/install-hooks.ps1`, core.hooksPath=.githooks installed); #33 schema v8 (`notes`,
  `focus_sessions`, `habits.focus_minutes`, FKs ON DELETE SET NULL, DECISIONS #37); #32 Mono
  theme (new default, one-time switch for existing installs, done colour, corners, new
  colour/radius/text tokens, squircle shapes, 48dp targets); #34/#37 to-dos card (3 rows,
  "n left · See all" in the header, expands in place); #35 hero (ring, all done, new user,
  Mono glance cards); #36 habit cards + dash strip + W/M/Y + tap-a-day + snackbar helper;
  #38 Mono flat blocks (untouched tabs show surface cards, contrast test); #39 Today
  header/collapse/nav shrink/speed dial + integration.
- Builders: Devin (dangerous mode) and Claude Haiku subagents; OpenCode retired after its
  run mode could not commit or run flutter. Owner decisions live in
  `C:\dev\orbit-tasks\QUESTIONS.md` (Notes/Focus buttons and the speed-dial Note slot hidden
  until built; old themes kept; on-device schema checks dropped by the owner).
- Release fixes: update-check test fixtures bumped (next version 0.20.0).
- Checks: analyze ✅ · tests 783 passed, 1 skipped · build/install below.
- Left open: Next up card stays on Today (QUESTIONS #8, awaiting owner).

## 2026-12-11 — Orchestrator (Claude Code) — claude/orbit-redesign-orchestration-593579

- Task: start the redesign (v0.19-v0.25): put the spec on main, plan phases 0-2.
- Changed: `docs/redesign/REDESIGN-SPEC.md` + `docs/design/redesign/` mockups via
  PR #29 (merged). Builder worktrees `C:\dev\orbit-devin` and `C:\dev\orbit-opencode`
  (detached at origin/main). Task files in `C:\dev\orbit-tasks\` (README + 00..03).
- Checks: docs only, no code changed.
- Notes / assumptions: no `chore/dev-app-id` branch existed anywhere (local, remote,
  worktrees), so task 00 creates it. `habits.icon` already exists since v2, so schema v8
  only adds `focus_minutes` + `notes` + `focus_sessions` (FKs ON DELETE SET NULL). New
  settings (done colour, corners, menu label opens, prefs) are `app_settings` keys, no
  schema change. Mono maps habit/food/money/train blocks to #F4F4F5 with onBlock #141416
  so the existing contrast rule holds; not-yet-restyled tabs show white blocks until
  phase 4. Done colour absent = theme default (Mono white, other themes habit colour).
  Corners Soft scales only the new radius fields. Builders never edit LOG/STATUS.

## 2026-12-11 — Devin — ship/habit-pause

- Task: review, fix and ship `feat/habit-pause` (cf0180e, schema v7) as
  v0.18.0 (0.18.0+26). Branch `ship/habit-pause` off
  `origin/feat/habit-pause` (based on v0.17.0 / 3bd5b98).
- Changed (review fixes, small commits):
  - `test/drift/generated/schema.dart/schema_v7.dart` held the full
    `DatabaseAtV7` codegen instead of the schema-verification TableInfo
    form; regenerated via `drift_dev schema generate` (make-migrations
    output was already reproducible).
  - `test/drift/v7_migration_test.dart` now seeds a real v6 dataset
    (two habits incl. a steps habit, logs, step logs, to-do, both
    app_settings rows) and proves every row survives with
    `paused_*` null.
  - `test/features/backup/backup_test.dart` gained a real v6 backup
    restore test (validate -> migrate to user_version 7 -> rows kept,
    unpaused).
  - `test/features/habits/habit_engine_test.dart` gained a table-driven
    `isPausedDay`/`isScheduledDay` case list plus strength exclusion,
    full-window pause, pause ending today, future pause, steps-habit
    credit and pause over a non-daily schedule.
  - `test/features/habits/habit_screens_test.dart` gained widget tests
    for the collapsed "Paused (n)" section and the pause sheet
    (save window + resume).
  - `habit_pause_sheet.dart`: Material `Icons.close` -> `LucideIcons.x`
    (lucide-only convention).
  - `habit_tile.dart`: a paused row's action announced "Complete" to
    screen readers while its tap was dead; it now announces "Paused".
  - Version bump 0.18.0+26; update-checker fixtures moved to 0.19.0 as
    the "newer release" (the dismissed-until-newer test now uses 0.20.0).
- Commits: see git log (ship/habit-pause).
- Checks: analyze clean - 673 tests passed, 1 skipped - check.ps1
  (analyze + tests + release build + adb install -r) OVERALL PASS.
- Notes / assumptions: coachContext sends aggregates only, so no pause
  dates leave the phone (nothing new is sent). Paused days behave like
  unscheduled days per DECISIONS #36; logs kept but earn nothing. The
  pause sheet's date picker anchors on the injected today; an
  other-timezone device still records the picked calendar date.

## 2026-12-09 — Buffy (Freebuff) — feat/habit-pause

- Task: add a pause for habits so Sira can pause for travel/illness without losing data or streaks.
- Changed: schema v7 (`paused_from`/`paused_until` on habits, migration + dumps + v7 test); engine `isPausedDay` folded into `isScheduledDay`; repository `pauseHabit`/`resumeHabit`; pause fields threaded through habit/insights/today/log-sheet mappings; Today "Paused (n)" collapsed section (muted, no check); habit detail "Pause habit…" menu + pause sheet (from/until date pickers, resume now) + "Paused …" note; DECISIONS #36.
- Commits: see git log (feat/habit-pause).
- Checks: analyze clean · drift + engine + provider tests green · full test run before push (see report).
- Notes / assumptions: paused days excluded from streaks/rates/heatmap/hero; logs on paused days kept but earn nothing; backup needs no change (columns ride along, v6 backups migrate on reopen). No version bump (Devin ships), no APK build.

## 2026-12-09 — Devin — ship/update-banner

- Task: review, fix and ship the "Update available" banner
  (`feat/update-banner`, Freepi) as v0.17.0 (0.17.0+25). Branch
  `ship/update-banner` off `origin/feat/update-banner`; work only in
  `C:\dev\orbit`. `chore/dev-app-id` is not merged on main — nothing to
  merge.
- Changed (review fixes, small commits):
  - `UpdateController.checkNow` now awaits an in-flight check
    (`_inFlight`) instead of returning the stale `state.info`, so the
    Settings snackbar always reports the real result; `_checking` was
    replaced by the future itself.
  - Banner buttons overflowed by 8.3 px at 320 px / textScaler 1.3
    (default M3 padding + minimum sizes); both buttons now use
    `space.space3` horizontal padding and `minimumSize Size(0, 40)`.
    Caught by a new 320 px / 1.3x banner layout test.
  - URL allow-list test extended with the lookalikes
    `orbit.evil`, `orbitx` and the bare repo URL (all rejected).
  - pubspec 0.17.0+25; `kAppVersion = '0.17.0'`; STATUS updated.
- Commits: aaf72ec, 6e4f063, plus the version/docs commit.
- Checks: analyze clean · targeted update tests green · check.ps1
  -Install (see report).
- Notes / assumptions: the checker applies the 8 s timeout per request
  leg (connect, response, body) rather than one total budget; "Check
  now" while checks are disabled still runs (explicit user action).
  Controller settings are read once at start via `get()` — a backup
  restore mid-session would need an app restart to pick up, same as
  before. On-device "Check now" is pressed only after the GitHub
  release exists.

## 2026-12-09 — Freepi — feat/update-banner

- Task: an "Update available" banner on Today. Orbit checks GitHub
  Releases of skltn-ez/orbit and tells the user when a newer version
  exists. Branch `feat/update-banner` off `origin/main` (v0.16.0). No
  new packages, no schema change, no APK/adb, no merge, no version bump.
- Changed:
  - `lib/core/app_version.dart` (`kAppVersion = '0.16.0'`), a matching
    guard in `scripts/check.ps1`, and an AGENTS.md line to bump it with
    pubspec.
  - `lib/core/update/update_checker.dart`: `GET ?per_page=10` with
    `dart:io HttpClient` (8 s timeout, `User-Agent: Orbit-app`, no
    token); drafts skipped, prereleases included, leading `x.y.z` of
    each tag compared; `UpdateInfo` carries the release page and the
    arm64-v8a APK asset URL (or null); every error returns null. Fetch
    is injected, so tests never touch the network.
  - `lib/core/update/update_providers.dart`: `updateProvider` checks on
    start and on resume at most once per 12 hours (`update.lastCheck`,
    time from `clockProvider`), only when `update.enabled` is not
    `false`; the banner shows only for a newer, not-dismissed version.
  - Settings → About (`about_section.dart` at the top of Settings):
    "Version <kAppVersion>", "Check for updates" toggle (default on),
    "Check now" (ignores the throttle, snackbar result).
  - Today banner (`update_banner.dart` above the hero): surface card,
    download icon in habit colour, "Orbit <v> is available" +
    "You have <kAppVersion>", Later (writes `update.dismissed`) and
    Update (habit pill). `AppearOnMount` entrance.
  - `lib/core/platform/open_url.dart` + `MainActivity.kt`: the
    `orbit/open_url` channel opens the URL in the browser; only
    `https://github.com/skltn-ez/orbit/` URLs pass, checked in both
    Dart and Kotlin.
  - docs: DECISIONS #35 (GitHub is the second network contact, next to
    OpenRouter), a matching note in `docs/phase6/COACH_SPEC.md`.
  - tests: checker fixtures (17), provider throttle/dismiss/disabled
    (7), banner widget (6), Settings About rows (5). No network, no
    sleeps; teardown per DECISIONS #21.
- Commits: 222b633 (version + checker), ef5a6cc (provider + Settings),
  e603379 (banner + opener), this entry.
- Checks: `flutter analyze` clean · `flutter test` FULL green (see
  report). Build/install not run (forbidden by the task).
- Notes / assumptions: the check attempt time is recorded even when the
  request fails, so going offline cannot hammer GitHub on every resume.
  The controller reads the three settings keys with plain `get` calls
  (not the watch stream) so the first check starts at once. Visual and
  device pass still belong to the owner; Devin ships v0.17.0.

## 2026-12-09 — Devin — ship/appearance

- Task: review, fix and ship Settings → Appearance (`feat/appearance`,
  Freepi) as v0.16.0 (0.16.0+24). Branch `ship/appearance` off
  `origin/feat/appearance`; work only in `C:\dev\orbit`.
- Changed (review fixes, small commits):
  - `OrbitPalette` gained `==`/`hashCode` over every field: an
    `app_settings` write that reproduces the same palette no longer
    re-emits `orbitPaletteProvider`, so `AnimatedTheme` does not
    re-animate on unrelated settings writes (custom theme active).
  - `OrbitApp` derives status/navigation bar icon brightness from the
    ground's luminance — a light custom ground no longer gets
    light-on-light system icons (all five presets are dark, so their
    look is unchanged).
  - Appearance card border animation now goes through `OrbitMotion`
    (`quick` + `curve`, zero under reduce motion) instead of a literal
    200 ms `Curves.easeOut`.
  - Tests added: `OrbitPalette`/`OrbitColors`/`ThemeData` equality,
    provider dedupe on an identical rewrite, and a 320 px / 1.3x
    layout test covering the Appearance screen, the custom sheet and
    the colour-picker sheet.
  - pubspec 0.16.0+24; STATUS: Appearance done, next = Sira uses Orbit
    daily for 3-4 days.
- Commits: 3de98ea, aad4e1e, plus the version/docs commit.
- Checks: analyze clean · targeted tests green · check.ps1 -Install
  (see report).
- Notes / assumptions: persistence across restart is covered at the
  provider level (settings row → `fromJson` round-trip) plus the
  screen test asserting the `theme.preset` row; no separate
  kill-and-relaunch widget test. Material defaults (cursor, selection,
  snackbars, dialogs, sheets) all derive from the palette-built
  `ColorScheme`/`scaffoldBackgroundColor` — no hard-coded colours
  remain in `lib/` outside `orbit_palette.dart`/`orbit_colors.dart`.

## 2026-12-09 — Freepi — feat/appearance

- Task: Settings → Appearance with colour themes (5 presets + custom), dark
  only. Branch `feat/appearance` off `origin/main` (v0.15.0). No new
  packages, no APK/adb, no merge, no version bump.
- Changed:
  - spec: `docs/phase9/SPEC.md` (beginner summary, palette model, preset
    table, contrast adjustments, storage keys) and DECISIONS #34.
  - theme: `lib/core/theme/orbit_palette.dart` (immutable 15-colour palette,
    `derived` factory for surfaceNav/hairline/habitMid/habitLow/blockTrack,
    five presets, custom JSON, WCAG helpers); `OrbitColors` is now built
    from a palette and has value equality; `buildOrbitTheme(palette)`.
  - schema v6: `app_settings` (additive), dump + generated schemas + a
    v5→v6 data-integrity test with rows in every v5 table.
  - backup: `requiredTablesForVersion` requires `app_settings` only at
    user_version >= 6; tests for a v5 backup → v6 and a fake v6 without the
    table.
  - data/state: `SettingsRepository`, `appearanceProvider` (stream),
    `orbitPaletteProvider` (falls back to Blocks on missing/invalid JSON),
    `AppearanceController`; `OrbitApp` builds its theme from the provider
    with `themeAnimationDuration` from `OrbitMotion` (zero under reduce
    motion) and an `AnnotatedRegion` for status/navigation bar colours.
  - UI: Settings row “Appearance” (palette icon) → `/settings/appearance`;
    `appearance_screen.dart` (six cards, role dots with a habit pill, 2 px
    selected ring + check, tap applies); `custom_theme_sheet.dart` (“Your
    colours” eight rows, 24-swatch picker per role with a `#RRGGBB` field,
    inline coral contrast warning, Save disabled while unreadable, “Reset to
    <preset>”).
  - third-party: `THIRD_PARTY_NOTICES.md` entries with links and copyright
    lines for Catppuccin, Tokyo Night, Nord and Gruvbox (all MIT).
  - tests: `test/theme/palette_test.dart` (16), appearance provider (5) and
    screen (5) tests, `test/drift/v6_migration_test.dart`; only hard-coded
    colours left in `lib/` are inside `orbit_colors.dart` itself.
- Commits: this entry's commit set (`palette model`, `schema v6`, `UI`,
  `tests + docs`).
- Checks: `flutter analyze` clean · `flutter test` 607 passed, 1 skipped
  (live OpenRouter). Build/install not run (forbidden by the task).
- Notes / assumptions: Nord habit/alert and Gruvbox alert were lightened
  minimally to pass 4.5:1 (SPEC table); Catppuccin and Tokyo Night use
  published values. `OrbitColors` gained value equality because an unequal
  theme on every build made `AnimatedTheme` schedule a frame and broke
  `donut_chart_test`. Custom themes keep the preset they were copied from
  as `from` inside the `theme.custom` JSON. Visual/device pass still
  belongs to the owner.

## 2026-12-09 — Devin — ship/today-revamp

- Task: review, fix and ship the Today revamp (`feat/today-revamp`,
  Freepi) as v0.15.0 (0.15.0+23). Branch `ship/today-revamp` off
  `origin/feat/today-revamp`; work only in `C:\dev\orbit`.
- Changed (review fixes, small commits):
  - `lib/core/utils/grouped_int.dart` (new): the shared comma-grouped
    integer formatter. `TodayFuel.number` and the Fuel tab's `_fmt` both
    use it — the Fuel glance now reads "1,500 kcal left today", not
    "1500". Wallet already used `formatPaisa` (lakh grouping).
  - `computeTodayHero`: a pending today renders `partial` on the 7-day
    strip, never the empty/missed cell; past missed days stay empty and
    unscheduled days keep the track colour. New unit test.
  - `PlanNextUpCard` (Plan tab + Coach card) now reads
    `planNowUpProvider`: a running block shows "Now · <name> until
    HH:MM" instead of "Nothing left today". The now-unused
    `nextUpProvider` is removed; its provider tests moved to
    `planNowUpProvider` and the "moves on by itself" widget test now
    covers running -> ended -> next.
  - pubspec 0.15.0+23; DESIGN-SYSTEM.md notes `radius-row` (22) for
    Today list cards/rows.
- Commits: 77cc213, 9a056ab, e4ee883, this entry.
- Checks: `scripts/check.ps1 -Install` all PASS — secrets scan, manifest
  INTERNET, analyze clean, `flutter test` 572 passed / 1 skipped (live
  OpenRouter), release APKs built, `adb install -r` on the phone.
- Notes / assumptions / left undone: on-device check was look-only via a
  uiautomator semantics dump (the model can't view screenshots): Today
  showed the real data — hero "1 of 1 / all done" + "2 day streak",
  "Morning Run · Done · 2 day streak", Fuel "1,500 kcal left today",
  Wallet "Rs 3,500 spent today", To-dos "1", "Create new" — so `install
  -r` preserved app data. The two dump files pulled to the phone were
  deleted afterwards; nothing was created in the app. ASSUMPTIONS: the
  mockup has no separate "failed" strip colour, so pending-today maps to
  `partial` (the only in-progress state); mockup-derived geometry stays
  as widget constants (radius 7 strip cell, 10 overdue chip, etc.) per
  the existing convention — only radius 22 became a token. The phone
  listed twice in `adb devices`; the install used the
  `adb-RZ8W40GBDSA-9WxFDU._adb-tls-connect._tcp` serial.

## 2026-12-09 — Freepi — feat/today-revamp (follow-ups)

- Task: two small follow-ups on the revamp — (A) Today rolls over to the
  new Kathmandu day while the app is open and on app resume; (B) Next up
  keeps a running Plan block instead of dropping it when it starts. Same
  rules: no APK, no adb, no packages, no schema/engine/repository change,
  push after each part.
- Changed:
  - `lib/core/time/day_key.dart` (new): `todayNowProvider` (last minute
    tick, else the injected clock) and `dayKeyProvider`.
  - `today_screen.dart`: date line, hero, strip, glance and to-dos all
    watch the day key; `WidgetsBindingObserver` invalidates
    `nowTickProvider` on resume because the timer stops while the app is
    suspended. `_dateLine` now takes the day key.
  - `today_providers.dart`, `habit_providers.dart` (board + per-habit
    stats): read the day key instead of the clock once at build, so rows
    and counts roll at midnight too.
  - `plan_providers.dart`: `PlanUpNext`, `currentOrNextUp` (running block
    wins, half-open, else the engine's `nextUp`) and
    `planNowUpProvider`; `plan_engine.dart` untouched.
  - `today_next_up.dart`: running block shows "Now · until HH:MM" and
    "n min left"; the next block shows only after the running one ends.
  - tests: new `today_rollover_test.dart` (23:59 → 00:00 NPT: date line,
    hero counts, spend and Overdue chip all change, bounded pumps because
    the minute tick never settles); `today_glance_test` next-up cases now
    use `planNowUpProvider` plus a running case; `plan_providers_test`
    unit test for before/during (start and middle)/after a block.
- Commits: 4106e8d (Part A), 4e6dd03 (Part B), this entry.
- Checks: analyze ✅ · tests 571 passed, 1 skipped · build/install not run
  (out of scope for this task).
- Notes: the Plan tab's own Next up card still uses `nextUpProvider` (it
  says "Nothing left today" during the last block); only the Today card
  changed, per the request. "n min left" is shown in minutes and says
  "1 min left" for the last minute.

## 2026-12-09 — Freepi — feat/today-revamp

- Task: revamp the Today screen to the approved Blocks mockup (one colour
  hero per screen, colour = ownership). Branch `feat/today-revamp` off
  `origin/main` (v0.14.0). UI + providers only: no schema, engine,
  repository or package change, no APK, no adb, no merge, no version bump.
- Changed:
  - header: Kathmandu date line (label/muted) + "Today" (screen-title),
    44x44 `surface` settings button (`radius-sm`).
  - hero (`today_hero.dart`): lilac block, "Habits done", best current
    streak with flame (hidden at 0), hero-number "2 of 3" with the
    one to go / n to go / all done caption, on-block progress bar and a
    7-day strip (22 px cells, 7 px radius, 2 px inner border on today).
    Empty state: "No habits yet" + "Add a habit".
  - glance row (`today_glance.dart`): Fuel and Wallet blocks (min 112,
    `radius-lg`), unlogged fuel says "Log food"/"Nothing logged yet",
    wallet uses `formatPaisa`; both `context.go` to their tab.
  - next up (`today_next_up.dart`): train block with a 40 px icon tile,
    "Next up · HH:MM", "in n min"/"now", hidden when nothing is left.
  - habit rows (`habit_tile.dart`): done = lilac block with an `on-block`
    check, pending = surface row with a 2 px lilac ring, steps = surface
    row with the 6 px bar and a list-icon ring; colour change animates
    through `AnimatedContainer` + `OrbitMotion`, the pop and haptic stay.
    The ring/check does the logging; the row body opens the detail.
  - create button: `CreateMenu`'s closed state is now the 58x58 `radius-md`
    lilac FAB with a 26 px plus, icon only, `Semantics` label "Create new"
    (fixes the truncated "C..." label).
  - to-dos (`todos_section.dart`): one `surface` card (`radius-row` 22)
    with 24 px ring checkboxes, a quiet due caption or the coral Overdue
    chip, inset hairline dividers, a plus "Add a to-do" row that opens
    the existing sheet, and "Done (n)" under the card. The inline field,
    its plus button and the "No date" chip are gone.
  - providers (`today_providers.dart`): `todayHeroProvider`,
    `todayFuelProvider`, `todaySpendProvider` — combinations of existing
    streams; all counting stays in `habit_engine.dart`.
  - token: `radius-row` (22 px) added to `tokens.json` + `OrbitRadius`.
  - tests: new `today_hero_test` (4), `today_providers_test` (8),
    `today_glance_test` (7), `today_habit_rows_test` (3),
    `today_layout_test` (320 px @ 1.3, no overflow); updated
    `create_menu_test` (icon-only + a11y label), `today_create_menu_test`,
    `habit_screens_test`, `habit_steps_screens_test`,
    `applied_motion_test`, `todos_section_test`, `shell_drag_test`,
    `sheets_navbar_test`.
- Commits: 5263408, cdb94ec, 37da853, aea50a1, 288a0fa, c132e0c, this
  entry.
- Checks: `flutter analyze` clean · `flutter test` 569 passed, 1 skipped
  (live OpenRouter test) · build/install not run (forbidden by the task).
- Notes / assumptions / left undone: a completed steps habit shows a done
  block but keeps its list-icon button (a checklist has no single undo);
  the row body opens habit detail and the ring/check does the logging;
  unlogged Fuel never reads 0; radius 7 (strip cell) and 10 (overdue
  chip) stay local constants, radius 22 is the new `radius-row` token.
  Device pass (320 dp, 1.3x, real taps) still belongs to the owner; no PR
  was opened and nothing was merged.

## 2026-12-10 — Devin — ship/phase-8-todos-steps

- Task: review, fix and ship Freepi's Create new menu + Phase 8 to-dos &
  Steps habits (schema v5) as v0.14.0 (0.14.0+22). Branch
  `ship/phase-8-todos-steps` off `origin/phase/8-todos-steps`.
- Changed (review fixes, all small commits):
  - `archiveAllSteps` on `StepsRepository`: switching a habit away from
    Steps used `setSteps([])`, which re-synced `habits.target` to 0 and
    clobbered the target `updateHabit` had just written for the new
    kind. `habit_form_screen` now calls `archiveAllSteps` (archives only,
    target untouched).
  - `habit_tile`: taps AND long-press route by the watched
    `habitIdsWithStepsProvider` set — long-press on a steps habit used to
    open the numeric log sheet, which would write `habit_logs.value`
    without step logs. Taps are held (`null`) until the steps set emits
    its first value, so a fast tap can't mistake a steps habit for a
    plain `count` habit and +1 the log.
  - `todos_section`: a just-ticked to-do stayed in `watchOpen`'s result
    only until the stream emitted, unmounting the row before
    `PopOnChange` could play. The section now keeps just-done rows
    rendered as done for one `OrbitMotion.normal` beat, then they fold
    into "Done (n)"; unticking inside the window restores the row.
  - `insights_providers`: `_habitInfo` never set `hasSteps`, so the
    Insights tab and the Coach context scored steps habits
    all-or-nothing instead of `min(value/target, 1)`. The snapshot
    stream now also watches active steps. New test asserts to-do and
    step titles never reach `coachContext`.
  - `todos_section`: the overdue due-date label no longer uses the
    alert colour — coral stays on the "Overdue" chip only.
  - `create_menu_test`: new test that content under the closed
    `Positioned.fill` overlay still receives taps (only the pill is
    hit-testable); sheet-from-panel already closes first and opens on
    the root navigator above the nav bar.
- Commits: `371218d`, `353f710`, `4639d9d`, `3a115d5`, `f7183c8`,
  `16ea1bb`; version bump + this entry in the ship commit.
- Checks: `scripts/check.ps1 -Install` — see report.
- Notes / assumptions / left undone: the same skipped live OpenRouter
  test remains skipped. Review items verified: schema v5 additive-only
  with v4->v5 migration test (rows in every table), v5 backup
  round-trip + v4 backup restores then migrates, step toggle is one
  transaction, engine partial-credit table tests incl. NPT midnight,
  `git diff origin/main -- test/` shows no changed expectations in
  existing habit engine tests (additions only), MIT text for Watermelon
  UI in THIRD_PARTY_NOTICES.md, pubspec.lock unchanged.

## 2026-12-09 — Claude — phase/8-todos-steps

- Task: Phase 8 — schema v5 plus two features: to-dos on Today and habits
  with sub-tasks ("steps"). One additive migration for both.
- Changed:
  - spec: `docs/phase8/SPEC.md` (owner's decided rules copied verbatim),
    `docs/DECISIONS.md` #32 (to-dos) and #33 (steps: partial days count
    as credit, a streak day still needs the full checklist).
  - schema v5: `lib/core/db/tables.dart` (`Todos`, `HabitSteps`,
    `HabitStepLogs`), `app_database.dart` (schemaVersion 5, one
    `createTable`-only step), `drift_schema_v5.json`, regenerated
    `test/drift/**/generated`, `test/drift/app_database_migration_test.dart`
    (fresh = 5, new tables present), `test/drift/app_database/migration_test.dart`
    (v4->v5 with rows in every table), `backup_files.dart`
    (`requiredTablesForVersion`: v5 tables required only at user_version>=5),
    `backup_test.dart` (v5 round-trip, v4 backup -> restore -> migrate,
    fake v5 without tables is rejected).
  - engine: `habit_engine.dart` — `HabitInfo.hasSteps`, `habitDayCredit()`,
    `_stepsCompletionRate()`; steps habits are `kind='count'` with
    `target` = active step count, so the CHECK constraint is untouched.
  - data: `lib/features/todos/data/todo_repository.dart`,
    `lib/features/habits/data/steps_repository.dart` (step toggle writes
    `habit_step_logs` and `habit_logs.value` in ONE transaction; value 0
    removes the day log), providers in `features/todos/providers/` and
    `features/habits/providers/habit_steps_providers.dart`
    (`combineLatest3`), `habitIdsWithSteps` on `TodayHabitBoard`.
  - UI: `features/todos/ui/{todo_format,todo_sheet,todos_section}.dart`
    (quick-add, overdue-first list with a coral chip, tick with pop +
    haptic, `Done (n)` collapse for the last 7 days, edit sheet with
    Undo delete), `features/habits/ui/steps_sheet.dart`, the "2/4 steps"
    tile with `AnimatedProgressBar` in `habit_tile.dart`, a Steps kind
    with a 2..10 row editor in `habit_form_screen.dart`, `TodosSection`
    wired into Today plus a sixth Create new item (colours.train).
  - tests: `habit_steps_engine_test.dart` (23), `todo_and_steps_repository_test.dart`
    (11), `todos_section_test.dart` (8), `habit_steps_screens_test.dart`
    (5); `today_create_menu_test.dart` now expects six items and targets
    the pill's own plus (the to-dos quick-add has one too);
    `sheets_navbar_test.dart` targets the habit-log sheet's field
    (Today has a text field now).
- Commits: spec commit, `bca9071` (schema v5), `b267938` (repos +
  providers + engine), `8e59eda` (UI)
- Checks: analyze clean · tests 542 passed, 1 skipped · build not run
  (agent rule: no APK locally) · installed not run
- Notes / assumptions / left undone: no version bump (Devin tags).
  Device pass still open (checklist sheet, 2/4 tile, overdue ordering,
  Undo, 320 dp @ 1.3x). Partial days count as credit but not as streak
  days, and editing a checklist re-scores past days — both accepted in
  DECISIONS #33. Repeats, reminders, notes and Coach are explicitly out
  of scope for to-dos. Branch is stacked on `feat/today-create-menu`, so
  that PR lands first.

## 2026-12-09 — Claude — feat/today-create-menu

- Task: a "Create new" menu on Today (Watermelon UI's Create New
  disclosure behaviour, reimplemented in Dart), plus the third-party
  notice it needs. Branch `feat/today-create-menu` off `origin/main`
  (v0.13.0). No version bump (Devin ships that).
- Changed:
  - `lib/core/widgets/create_menu.dart` — new `CreateMenu` /
    `CreateMenuItem`: a 58 px pill in the area colour (plus + label) that
    morphs up and left into a `surface` panel (radius-lg, hairline
    border) with a 3-column tile grid. One `TweenAnimationBuilder`
    (0 -> 1) on `OrbitMotion.normal` / `Curves.easeOut`; pill fades out
    over the first 40%, panel fades in over the last 60%, fill lerps
    area colour -> surface. `ground` 60% scrim (tap closes), `PopScope`
    so system Back closes the panel first, `HapticFeedback.selectionClick`
    on open, tiles press with `hairline` + 0.96 scale over
    `OrbitMotion.press` (new 120 ms token), and a tile awaits the close
    before running its action once. Reduce motion flips it in one frame.
  - `lib/features/today/ui/today_screen.dart` — the menu replaces the
    absent FAB, anchored at the same insets (`navBarReserve - inset +
    gap`) with items Food / Weight / Expense / Plan entry / New habit;
    all dates come from `clockProvider`; list padding now clears the
    pill (`navBarReserve + AddFab.size + space-3`).
  - `lib/features/plan/ui/plan_sheet_actions.dart` — new
    `openPlanSheet`; `plan_screen.dart` now delegates to it, so the Plan
    tab and Today share the sheet + saved/Undo snackbar (no duplication).
  - `THIRD_PARTY_NOTICES.md` + a README credits line (Watermelon UI MIT
    copyright, link, what was ported).
  - Tests: `test/core/widgets/create_menu_test.dart` (open/close via
    button, scrim, Back, tile-closes-then-onTap-once, one-frame under
    reduce motion, 250 ms morph widths, 320 px @ textScaler 1.3 with no
    overflow) and `test/features/today/today_create_menu_test.dart`
    (pill present, five items in order, each action's sheet/form, last
    row not covered).
- Commits: 2401b31 (CreateMenu + tests), 30839d9 (notices), d3273d6
  (Today wiring + openPlanSheet), <this docs commit>
- Checks: `flutter analyze` clean · `flutter test` 485 passed, 1 skipped
  (was 477/1). No APK, no adb, no merge.
- Notes / assumptions / left undone: `CreateMenu` is placed as
  `Positioned.fill` (it owns the scrim) and anchors the pill itself with
  the same insets the FAB uses — a bare `Positioned(right:, bottom:)`
  could not draw a full-screen scrim. Harness note:
  `orbitTestFrame(animationsEnabled: true)` alone does NOT animate a real
  `AnimationController`; `AnimationController` reads
  `SemanticsBinding.disableAnimations` and shortens durations to 5%, so a
  motion test also needs `useOrbitMotion(true)` (documented in
  `test/helpers/orbit_test_harness.dart`). All five lucide icons
  (utensils, scale, wallet, calendarPlus, repeat) exist in
  `lucide_icons` 0.257.0.

## 2026-12-09 — Devin — ship/phase-7-motion

- Task: review, fix and ship Freepi's Phase 7 motion + consistency work as
  v0.13.0 (0.13.0+21). Branch `ship/phase-7-motion` off
  `origin/feat/motion-polish`.
- Changed:
  - Review fix: `HabitLogSheet._save` now fires
    `HapticFeedback.lightImpact` on the not-done -> done edge for today's
    scheduled habit (same rule as `HabitTile._onTap`); `_clear` never
    vibrates. Previously only the tile tap paths vibrated.
  - `test/core/widgets/appear_on_mount_test.dart`: new test — a newly
    keyed row animates its entrance while existing keyed rows stay
    settled (covers review item 2).
  - `pubspec.yaml` -> `0.13.0+21`; STATUS updated: Phase 7 done, next is
    3-4 days of real use, no new features.
- Commits: 0847bc4 (review fix); version bump + this entry in the ship
  commit.
- Checks: `scripts/check.ps1 -Install` — see report.
- Notes / assumptions / left undone: the single skipped test is the live
  OpenRouter smoke test (`ORBIT_TEST_OPENROUTER_KEY` unset) — still
  intentionally skipped. Heatmap "cells fade in" is implemented as one
  250 ms fade of the whole grid (`AppearOnMount` with `slidePixels: 0`),
  not per-cell stagger — inside the <= 400 ms budget. Empty-state wording
  left for the owner per `docs/phase7/CONSISTENCY.md`.

## 2026-12-09 — Claude — feat/motion-polish

- Task: Phase 7 polish — motion foundation, applied motion, list/route
  motion, and a cross-screen consistency audit. No packages, no schema
  change, no engine/repository change, no APK, no version bump.
- Changed:
  - `lib/core/motion/orbit_motion.dart` (durations 200/250 ms,
    `Curves.easeOut`, `OrbitMotion.of(context)` -> `Duration.zero` under
    reduce motion), `orbit_page_transition.dart` (`orbitPage` =
    `CustomTransitionPage`, fade + 8 px lift).
  - `lib/core/widgets/`: `animated_number.dart`, `animated_progress_bar.dart`,
    `appear_on_mount.dart`, `pop_on_change.dart`; `block.dart` gained
    `numberValue`/`numberFormat` and uses the shared bar.
  - Applied: Today `X of Y` + bar, habit-tile tick pop (with the existing
    haptic), Fuel kcal hero + bar, Wallet Spent hero + budget bars, habit
    detail Strength, all four Insights card numbers; food/transaction/habit
    rows fade + rise once (keyed by id); heatmap fade; every pushed route
    uses `orbitPage`; tab switches untouched.
  - `docs/phase7/CONSISTENCY.md` + the fixes it found (title sizes, page
    padding of the settings family, raw insets/radii in the wallet dialogs,
    the weight sheet's 32 px number, one caption-sized empty note).
  - `test/helpers/orbit_test_harness.dart`: tests flip the platform
    `disableAnimations` flag (same switch as the phone setting) from
    `setUp`, so all existing tests stay on the first frame; only the new
    motion tests enable animations and advance with `tester.pump(Duration)`.
- Commits: 2badcdf, d733201, d6a3a5e, 521649a
- Checks: `flutter analyze` clean; `flutter test` 468 passed, 1 skipped
  (was 460/1). Release build and adb not run in this phase (out of scope).
- Notes / assumptions / left undone: controllers are created in
  `initState`, never lazily in `dispose` (a reduce-motion build would
  otherwise create a ticker after deactivation — caught by the wallet
  tests). `Plan` untouched beyond one empty-note style; empty-state
  wording for Fuel/Wallet/Weight still states the fact without the next
  step, listed for the owner in CONSISTENCY.md rather than rewritten.

## 2026-12-08 — Devin — chore/final-icon

- Task: replace the PR #6 placeholder launcher icon with the final Orbit
  icon; ship as `0.12.1+20`.
- Changed: `android/app/src/main/res/` — new `drawable/ic_launcher_{foreground,background,monochrome}.xml`
  vector/shape drawables, `mipmap-anydpi-v26/ic_launcher{,_round}.xml`
  adaptive icons with monochrome layer, per-density `ic_launcher.png` +
  `ic_launcher_round.png` (all 5 densities); deleted old
  `mipmap-*/ic_launcher_foreground.png` placeholders and
  `values/colors.xml` (`ic_launcher_background` color no longer
  referenced); manifest gained `android:roundIcon="@mipmap/ic_launcher_round"`.
  Removed `scripts/make_icon.py`; added `docs/design/icon/` (SVG sources
  of truth + 512/1024 PNGs + README). Version `0.12.1+20`; STATUS/LOG.
- Commits: 3cf44fa (res+manifest), 7c4d457 (remove make_icon.py),
  2cc1fc3 (icon sources), <docs/version commit>
- Checks: `powershell -NoProfile -ExecutionPolicy Bypass -File scripts/check.ps1 -Install`
  — all PASS (analyze, tests, release build, adb install -r).
- Notes / assumptions / left undone: LOG.md's older 2026-12-07
  chore/app-icon entry still names `scripts/make_icon.py` — left as
  historical record. Device was unlocked on the launcher; Orbit present
  in the app drawer and `adb install -r` succeeded, but this environment
  cannot render screenshots, so the visual check (home icon, round mask,
  themed monochrome) was not confirmed on-device. No files added to the
  device; nothing to clean up.

## 2026-12-08 — Devin — ship/wallet-redesign (feat/wallet-redesign)

- Task: review + ship Wallet redesign (4 commits, 450 tests).
- Review findings: `compareMonths` was receiving only current-month
  transactions, so `previousExpense` was always null; fixed by passing
  unfiltered `pair.transactions` and covered by a new provider test.
  Theme tokens used throughout; `alert` coral only for over-budget /
  negative net; animations 250 ms easeOut with `Duration.zero` when
  animations disabled and controllers disposed. Edited tests updated to
  match new UI text without weakening assertions; new Coach card test
  covers wallet cards at 280 dp.
- Changed: version `0.12.0+19`; `docs/STATUS.md` updated.
- Commits: review/ship commit on `ship/wallet-redesign`.
- Checks: `powershell -NoProfile -ExecutionPolicy Bypass -File scripts/check.ps1 -Install`.
- Notes / assumptions / left undone: installed on attached device via
  `adb install -r` only; no uninstall/pm clear.

## 2026-12-08 — wallet-redesign — feat/wallet-redesign

- Task: restyle the Wallet tab and shared Wallet cards (`WalletSummaryCard`,
  `WalletBudgetCard`), add `DonutChart` and the "Where it went" breakdown
  card, and polish transaction/budget rows.
- Changed: `lib/core/widgets/donut_chart.dart` (new CustomPainter ring
  chart with 250ms easeOut sweep, reduced-motion support, and optional
  >=8% surface badges); `lib/core/widgets/orbit_card.dart` (optional
  `borderRadius`); `lib/features/wallet/providers/wallet_providers.dart`
  (pass all transactions to `compareMonths` so month-over-month
  comparison sees previous month spend); `lib/features/wallet/ui/spend_chart.dart`
  (optional `barColor`, `highlightIndex`, `highlightColor`, `gridColor`,
  250ms grow-up animation); `lib/features/wallet/ui/wallet_summary_card.dart`
  (green `money` hero block with "Spent this month"/"Spent in <Month>",
  overall budget line, comparison pill chip, embedded daily-spend bars
  with today highlighted, and side-by-side Income/Net tiles; `compact`
  mode for Coach cards); `lib/features/wallet/ui/wallet_format.dart`
  (`formatPaisaShort`); `lib/features/wallet/ui/wallet_breakdown_card.dart`
  ("Where it went" card with top 4 categories + "Other" and hairline
  Breakdown tiles, hidden when expense is 0);
  `lib/features/wallet/ui/wallet_budget_card.dart` (`radiusLg` card,
  "left"/"over" pill on row title, spent/limit below bar, 280dp-safe);
  `lib/features/wallet/ui/wallet_screen.dart` (money-tinted transaction
  icon tiles, green income pills, `WalletBreakdownCard`);
  `lib/features/coach/ui/coach_cards.dart` (pass `monthKey`, `isCurrent`,
  `todayDayKey`, and `compact: true` to `WalletSummaryCard`); tests in
  `test/core/widgets/donut_chart_test.dart`,
  `test/features/wallet/wallet_format_test.dart`,
  `test/features/wallet/wallet_providers_test.dart`,
  `test/features/wallet/wallet_screens_test.dart`,
  `test/features/coach/coach_cards_test.dart`, and
  `test/app/shell_drag_test.dart`.
- Commits: c55f3b0, 6d2f579, 7cb75f5, plus Part 4 commit on `feat/wallet-redesign`.
- Checks: analyze ✅ · tests 450 passed (+1 skipped live) · build/install skipped (not allowed for this task).
- Notes / assumptions / left undone: `wallet_providers.dart` now passes
  unfiltered `pair.transactions` into `compareMonths` so `WalletMonth.comparison`
  has previous-month expenses when present in DB; APK build, `adb install`,
  and PR merge left for review.

## 2026-12-12 — Devin — ship/coach-cards (feat/coach-cards)

- Task: review + ship Coach cards (8 commits, spec
  `docs/phase6/COACH_CARDS.md`) as `0.11.0+18`.
- Changed: (agent) `coach_card_tags.dart` parser (7 ids, own-line tags
  only, unknown/over-cap/malformed dropped, max 2, cap text never
  shown), prompt lists the ids, `coach_cards.dart` maps each id to the
  widget its tab uses, `coach_reply_view.dart` renders prose+cards;
  Wallet/Plan/Insights private widgets extracted verbatim
  (`WalletSummaryCard`, `WalletBudgetCard`, `PlanNextUpCard`,
  `PlanExamCard`, `WeightTrendCard`, `insight_cards.dart` + `compact`
  on `InsightCard`) — screens pixel-identical, no test touched.
  (review fix) `/fuel/weight` card now `push`es instead of `go` so Back
  returns to the chat.
- Commits: fc89725, c23020a, 2b11a47, 0fdbeaa, 7307d1f, 65c67ad,
  b5d0cc0, abdb6c3, 99d59d8 (agent); review fix + version/docs + this
  entry (ship).
- Checks: secrets scan ✅ · manifest guard ✅ · analyze ✅ · tests 437
  passed (+1 skipped live) · build ✅ · `adb install -r` ✅ on the
  mDNS device.
- Review findings: parser cannot crash on odd output (bounded regexes,
  tags vanish silently); request body unchanged — client test still
  proves no notes/food names; all five card routes exist; extracted
  widgets are verbatim moves with identical default keys/behaviour;
  `context.go` on `/fuel/weight` was a real bug (Back exited the app) —
  fixed to `push`.
- Notes / assumptions / left undone: phone was PIN-locked at ship
  time, so the interactive on-device pass (Wallet/Plan/Insights
  unchanged, two Coach questions rendering cards, tap-through, Clear
  chat) is left for the owner — widget tests cover cards at 280dp and
  360x640 with tap routes asserted. DECISIONS #31 records the
  model-requests/app-renders contract.

## 2026-12-12 — Devin — fix/coach-network

- Task: fix Coach unreachable in release builds + honest errors +
  check.ps1 adb serial parsing; ship as `0.10.1+16`.
- Changed: `INTERNET` permission added to the MAIN AndroidManifest
  (debug/profile had it; release did not — root cause of every Coach
  request failing); `coach_client.dart` typed-error rework —
  `CoachException.details` safe category, new `CoachBlockedException`
  for EACCES/EPERM socket denials, DNS/no-route/TLS mapping, status
  codes carry `http-N` details; chat error bar gets a "Details"
  expander, Settings snackbars append the category; `CoachChat._send`
  catch-all so unexpected errors can't stick on "sending";
  `check.ps1` gains a main-manifest permission guard, TAB-based
  `adb devices` parsing (`Get-FirstAdbSerial`, quoted `adb -s`), and a
  `-SelfTest` switch; version 0.10.1+16.
- Commits: 3d647c7, bc60d47, version/docs commit, this entry.
- Checks: secrets scan ✅ · manifest guard ✅ · analyze ✅ · tests ✅
  (389 passed, +1 skipped live) · build ✅ · `adb install -r` ✅ on the
  mDNS serial (previously SKIPped by the broken parser) · on-device
  Settings → Coach → Test connection = "Connection works." with the
  owner's saved key (never viewed/copied/logged; read-only GET /key).
- Notes / assumptions / left undone: device left on the Today tab, no
  data touched. mDNS serial `adb-RZ8W40GBDSA-9WxFDU
  (2)._adb-tls-connect._tcp` confirmed as the real-world case the old
  regex could not parse.

## 2026-12-12 — Devin — fix/coach-polish

- Task: Coach polish — no markdown package, insight-first prompt, honest
  coach-context wording, and a header that fits a 360dp phone.
- Changed: `coach/domain/coach_markdown.dart` (tiny parser: `**bold**`
  runs, `- `/`* ` bullets, every other `*`/`#` stripped) +
  `ui/coach_markdown_view.dart` renderer; `coachSystemPrompt` rewritten
  (lead with 1-2 insights, one concrete suggestion, ~90 words, no number
  dumps, no disclaimers unless asked, thin data = one short line);
  `coachContext` says today/tomorrow, pluralises counts (1 class /
  3 classes) and omits `weakest` when it is the same habit as `best`;
  Coach header: period chip on its own row, eye icon in the app bar
  (tooltip "What Coach sees") beside the trash, messages start at the
  top and the quick-prompt chips live in the empty state; tests
  (`coach_markdown_test.dart`, 360x640 no-overflow / bold / eye-icon
  widget tests, engine wording tests).
- Commits: 8542040, 3370ddc (merge main), 89159a0 (review fix: restored
  the not-medical/not-financial-advice rule the rewrite had dropped —
  COACH_SPEC still requires it), version/docs commit, this entry.
- Checks: secrets scan ✅ · manifest guard ✅ · analyze ✅ · tests 402
  passed (+1 skipped live) · build ✅ · `adb install -r` ✅ · on-device:
  Coach header shows eye icon + period chip on its own row, a real
  reply rendered with zero asterisks (bold path covered by widget
  tests — the model answered plain text per the new prompt), Clear
  chat verified.
- Review findings: markdown parser safe on nested/unclosed `**`
  (unmatched markers stripped, no crash, no leftovers); coachContext
  wording keeps names+numbers only — no-notes/no-food-names tests
  intact; 360dp layout covered by a no-overflow widget test. One real
  fix: system prompt had dropped the medical/financial-advice ban.
- Notes / assumptions / left undone: one habit (or an all-equal field)
  now reports `weakestHabitName == null`, so the 50/50 tie test expects
  null instead of `Alpha`. Arrow keys and markdown beyond bold/bullets
  are still stripped, not rendered.

## 2026-12-12 — Devin — phase/6b-coach

- Task: Phase 6b — Coach chat (Insights → Coach) per
  `docs/phase6/COACH_SPEC.md`; OpenRouter key in secure storage,
  Settings → Coach section, chat screen, tests, ship as `0.10.0+15`.
- Changed: `flutter_secure_storage` 11.2.0 (only new package) +
  `android:allowBackup="false"`; `lib/features/coach/` (key store,
  settings store, `OpenRouterCoachClient` over dart:io HttpClient with
  typed errors, providers, chat + settings screens); Insights Coach row
  enabled, `/insights/coach` + `/settings/coach` routes, coach-context
  period param; `insightsSnapshotForPeriodProvider` family refactor;
  secrets scan (`sk-or-`) added to `scripts/check.ps1` + AGENTS.md
  pre-push grep; tests under `test/features/coach/` + updated insights
  screen test; version 0.10.0+15.
- Commits: 17c1e9b (spec), 20a5a31, b4d9bf2, e6289b3, version/docs
  commit, this entry.
- Checks: secrets scan ✅ · analyze ✅ · tests 382 passed (+1 skipped
  live OpenRouter test) · build ✅ · install SKIP (no device attached —
  owner device-tests). Merged via PR #16, tag `v0.10.0-phase6b`.
- Notes / assumptions / left undone: real `flutter_secure_storage`
  channel never completes inside widget-test fake-async — widget tests
  substitute `FakeCoachKeyStore` (same for `coachSettingsProvider`,
  which does real file IO). Chat history is memory-only (no schema
  change); only `coachContext` output + messages leave the phone. No
  real key available — live path tested via fake transport only;
  `ORBIT_TEST_OPENROUTER_KEY` env var enables the optional live test.
  Owner enters the key on device themselves.

## 2026-12-11 — Devin — ship/phase-6a-insights

- Task: review + ship Phase 6a (Insights) — merged `main` into the branch,
  reviewed every commit against `docs/phase6/INSIGHTS_SPEC.md`, ran the
  full pipeline, bumped to `0.9.0+14`.
- Changed: `pubspec.yaml` (version), `docs/STATUS.md`, this entry.
- Commits: 82a5b1f (merge main), version/docs commit, this entry.
- Checks: analyze ✅ · tests ✅ (all passed) · build ✅ · install skipped (no
  device attached; owner already device-tested the branch).
- Notes / assumptions / left undone: review confirmed (a) the
  `habit_engine` refactor is a clean extraction — `completionRate` is a
  thin wrapper over `habitCompletionCounts`, same loop conditions, no
  habit test changed; (b) `coachContext` emits snapshot fields only
  (habit/category/plan names + numbers, never notes or food names) and is
  capped at `coachContextMaxChars`; (c) no junk text in
  `lib/features/insights`; (d) widget tests use the DECISIONS #21 teardown
  (unmount → pump → `Duration.zero` → `runAsync(db.close)`),
  `nowTickProvider` overridden with `Stream.value`, no sleeps /
  `pumpAndSettle` while ticking. No fixes were needed. Device checklist
  left to the owner.

## 2026-12-11 — Freepi — phase/6a-insights

- Task: Phase 6a — Insights tab without AI: spec, pure-Dart engine,
  providers, Week / 30 days cards, "What Coach sees" preview and a
  disabled Coach entry. No packages, no schema change, no version bump.
- Changed: `docs/phase6/INSIGHTS_SPEC.md` (new); 
  `lib/features/insights/engine/insights_engine.dart` (new);
  `lib/features/insights/providers/insights_providers.dart` (new);
  `lib/features/insights/ui/{insights_screen,insight_card,coach_context_screen}.dart`
  (placeholder replaced); `lib/features/habits/engine/habit_engine.dart`
  (`habitStartDay` + `habitCompletionCounts` exported, `completionRate`
  now rides on the counters — same math); 
  `lib/features/habits/data/habit_repository.dart`
  (`watchAllHabitLogs`); `lib/app/router.dart`
  (`/insights/coach-context`); three new test files (engine 27,
  providers 7, screens 10); `docs/STATUS.md`.
- Commits: c1d9f3b (spec), 36b3518 (engine), c431630 (providers),
  ca05b7c (UI), this entry.
- Checks: analyze ✅ · tests 343 passed · build/installed: not run (out of
  scope for this task — no APK step requested).
- Notes / assumptions / left undone: score (0..100) is the aggregate
  `done/scheduled` over active habits, pending today out of both counts;
  the previous wallet period is the whole week/30 days before the start
  (not the truncated current one); `weightChangeGrams` needs two
  weigh-ins and can legitimately report 0 while the week is young;
  the insights providers follow `nowTickProvider` so the day key rolls at
  midnight, and widget tests override it with `Stream.value(now)` and
  pump `Duration.zero` after unmount so drift's `markAsClosed` timer fires
  before `runAsync(db.close)`. Phase 6b (the chat) is untouched.

## 2026-12-08 — Devin — feat/backup

- Task: manual backup + restore in Settings (job A of a two-job goal).
- Changed: `docs/backup/SPEC.md` (new); `AGENTS.md` (on-device no-trace
  rule); `lib/features/backup/` (backup_files, backup_service,
  providers); `lib/features/settings/ui/settings_screen.dart` (Backup
  section); `lib/core/db/providers.dart` (guarded double-close);
  `pubspec.yaml`/`pubspec.lock` (`file_picker` 13.4.1 pinned, `path` +
  `path_provider` declared direct — already transitive, zero new resolved
  packages); `test/features/backup/backup_test.dart` (12 tests);
  `docs/DECISIONS.md` #28; version 0.8.0+13.
- Commits: 6395921 (spec+rule), 9e458ab (feature+tests+version)
- Checks: analyze ✅ · tests 311 passed · build ✅ · installed ✅
  (`adb install -r` Success — check.ps1's device regex missed the
  mDNS serial containing a space, installed manually; owner verified the
  backup flow on-device themselves, no test files left behind)
- Notes / assumptions / left undone: export = `VACUUM INTO` temp file →
  `FilePicker.saveFile` → temp deleted; restore validates header +
  integrity_check + user_version in [2, schemaVersion] + required v2
  tables before touching anything, safety-copies current DB to
  `documents/safety/` (last 3), swaps file, reopens via
  `appDatabaseProvider` invalidation so drift migrations run; any
  post-safety failure rolls back automatically. file_picker 13.4.1 chosen
  over 13.5.0 (published 2026-12-06, under the 7-day rule). content://
  picks are streamed to a temp file then deleted. No schema change.

## 2026-12-10 — Devin — main (review + ship)

- Task: final review and ship of `fix/plan-next-up` and
  `feat/habit-strength` (both written by another agent).
- Changed: `pubspec.yaml` (0.7.1+12); `docs/STATUS.md`.
- Commits: merges `e25a416` (PR #12) and `d3b2189` (PR #13); this entry's
  commit.
- Checks: analyze ✅ · tests 299 passed · build/installed via
  `scripts/check.ps1 -Install` ✅
- Notes / assumptions / left undone: reviewed both diffs before merging —
  `fix/plan-next-up` adds `MinuteTicker`/`minuteTicks`/`nowTickProvider`
  (timer cancelled in `ref.onDispose` and stream `onCancel`; no
  `pumpAndSettle` while ticking; no sleeps/longer timeouts; no committed
  `test/**/dbg*` files; clock only via `clockProvider`/overrides).
  `feat/habit-strength` matches `docs/phase2/STRENGTH.md` exactly (90-day
  scheduled window from `max(startDay, today-89)`, half-life 12 days,
  `min(value/target, 1)` partial credit, pending today excluded from both
  sums, `null` when nothing counts), is pure Dart with no schema change,
  and has table-driven tests incl. the worked example (87). One merge
  conflict in `docs/LOG.md` resolved keeping both entries newest-first.
  `C:\dev\orbit-freepi2` worktree unregistered but its empty directory is
  locked by a process — removal retried at session end.

## 2026-12-10 — Devin — feat/habit-strength

- Task: habit strength score — a 0..100 "how strong is this habit right
  now" number that does not collapse on one bad day.
- Changed: `docs/phase2/STRENGTH.md` (new: rule, worked example, boundaries);
  `lib/features/habits/engine/habit_engine.dart` (`habitStrength`,
  `habitStrengthWindowDays`, `habitStrengthHalfLifeDays`, `strength` on
  `HabitStats`); `lib/features/habits/ui/habit_detail_screen.dart` (Strength
  stat in lilac, `-` when null, values scale down rather than overflow);
  `docs/phase2/SPEC.md` + `SCREENS.md`; tests (table-driven engine cases,
  worked example, widget display + unscored dash).
- Commits: this entry's commit (plus the STRENGTH.md doc commit)
- Checks: analyze ✅ · tests 294 passed · build not run (no APK per this
  task) · installed ❌ (not requested)
- Notes / assumptions / left undone: strength reuses `_startDay`,
  `isScheduledDay` and `_countsDone`, so "done" means the same thing here as
  in streaks/completion; a pending today leaves the window (both sums), and
  archived habits stay computable. Weights decay as 0.5^(age/12), so days
  past ~60 days are individually under 4% — one old miss is invisible after
  rounding, which is intended (the 90-day trim is tested from the exclusion
  side: an untrimmed window would score 99, not 100). No schema change, no
  new packages. The detail stats row now carries five figures; widget-test
  surface is 800x600, so a 360 dp phone relies on the FittedBox scale-down
  (flagged for the device check when a build is next allowed).
## 2026-12-09 — Devin — fix/plan-next-up

- Task: Next up went stale while the app stayed open — "now" was read once
  at build, so at 10:05 the card still named a 09:00 block.
- Changed: `lib/core/time/clock.dart` (MinuteTicker + `minuteTicks` +
  `nowTickProvider`: emits now, then at each next minute boundary, cancels its
  timer in `ref.onDispose`); `lib/features/plan/providers/plan_providers.dart`
  (`planNowProvider`, tick-derived `planTodayProvider` / `planNowMinuteProvider`,
  `nextUpProvider` combines data with the tick and so never flickers back to
  loading); tests: `test/core/time/minute_ticks_test.dart` (new) and new cases
  in `test/features/plan/plan_providers_test.dart` (midnight rollover) and
  `test/features/plan/plan_screens_test.dart` (Next up moves on by itself).
- Commits: this entry's commit
- Checks: analyze ✅ · tests 293 passed · build not run (docs/logic fix, no
  APK per this task) · installed ❌ (not requested)
- Notes / assumptions / left undone: fake async only, no sleeps — tests advance
  `tester.pump(Duration)` with a mutable clock override and unmount before the
  drift teardown; no `pumpAndSettle` while the tick is live. UTC minute
  boundaries equal Kathmandu ones (UTC+5:45 is a whole number of minutes).
  Other screens still read `clockProvider` once (screenshot/refresh level), a
  tick for them is deliberately out of scope.

## 2026-12-08 — Devin — phase/5-plan (final review + ship)

- Task: Final review of the Phase 5 branch (another agent's work), merge
  fix/drift-cleanup first, merge main into the branch, version 0.7.0+11,
  full check + device verification, docs, PR/merge/tag.
- Changed: reviewed all phase/5-plan commits (schema v4 migration +
  data-integrity test, engine, providers, screens, fix round); discarded
  stale uncommitted wallet-test variants on main (superseded by the
  committed fix/drift-cleanup versions); merged main into phase/5-plan
  (clean); pubspec 0.7.0+11; STATUS/DECISIONS #27; this LOG entry.
- Commits: ea50022 merge main, 7ee9eeb docs/version, <hash-fix> log
- Checks: analyze ✅ · tests 288 passed · build/install via check.ps1 -Install
- Notes / assumptions / left undone: schema v4 is additive only
  (plan_items + plan_events + 2 indexes; v1→vN loop excludes them, v3→v4
  step creates them); migration test seeds every v3 table and asserts all
  fields survive; plan `note` column exists but the sheet has no note
  field (reserved, occurrences carry it through); overlap detection is
  warn-only by owner decision; nextUpProvider computes "now" once per
  provider build (re-emits on data change, not on a timer).

## 2026-12-08 — Freepi (deepseek-v4.1-flash) — phase/5-plan (fix round)

- Task: fix round on top of the Phase 5 work — merge `fix/drift-cleanup`,
  tighten `plan_items.weekdayMask`, cover the real time picker, quality grep.
- Changed: merge of fix/drift-cleanup (LOG.md conflict resolved by keeping
  both entries, newest first); lib/core/db/tables.dart
  (weekday_mask is now `integer()` with no default and
  `CHECK (weekday_mask >= 1 AND weekday_mask <= 127)`), regenerated
  app_database.g.dart/.steps.dart, drift_schemas/.../drift_schema_v4.json and
  test/drift/**/generated with the documented commands (schema dump →
  move into drift_schemas/app_database/ → make-migrations → schema
  generate into test/drift/generated/schema.dart/);
  lib/features/plan/data/plan_repository.dart (weekdayMask no longer wrapped
  in a Value); test/features/plan/plan_repository_test.dart (+ mask 0 is
  rejected); test/features/plan/plan_screens_test.dart (+ a test that opens
  the add sheet, sets start AND end through the real showTimePicker dialog in
  keyboard mode, saves, and asserts 08:30/10:15 in the DB);
  lib/features/plan/ui/*.dart (Lucide chevrons/clock/alert/x instead of
  Material icons, to match the rest of the app).
- Commits: 8cc71cc merge, a014810 schema CHECK, 09233c2 picker test,
  26044e5 icons, <this commit> docs.
- Checks: analyze ✅ · tests 288 passed (was 286) · build/install NOT run (task
  forbids APK/adb).
- Notes / assumptions / left undone: the v3→v4 data-integrity test already
  seeded a real row in every v3 table (habits, habit_logs, profile,
  food_entries, weight_entries, money_categories, transactions,
  monthly_budgets, category_budgets) and asserted each field, so nothing was
  added there. The weekday_mask DEFAULT had to go with the CHECK: a default
  of 0 would have produced rows the constraint rejects, and a default of 127
  would silently mean "every day", so the column is now required and the
  repository always passes it. Quality grep found nothing to fix:
  `DateTime.now(` appears only as the injected-clock fallback inside
  orbitNow, `asyncExpand` only in comments explaining why it is not used,
  `showModalBottomSheet` only inside the shared showOrbitSheet helper, and
  every `colors.alert` use is a warning, validation error or destructive
  action.

## 2026-12-08 — Freepi (deepseek-v4.1-flash) — phase/5-plan

- Task: Phase 5 Plan tab, end to end in five parts: spec/owner decisions,
  schema v4 + repository, providers, screens, widget tests.
- Changed: docs/phase5/SPEC.md (owner decisions 1-5 folded in, open
  questions removed, kinds = class/training/exam/other, exam strip, overlap
  warning, timed-only); lib/core/db/tables.dart + app_database.dart (schema
  v4: `plan_items`, `plan_events`, two indexes, v3→v4 upgrade step, v1→v2
  loop excludes the new tables/indexes); regenerated drift assets
  (app_database.g.dart/.steps.dart, drift_schemas/.../drift_schema_v4.json,
  test/drift/**/generated); lib/features/plan/data/plan_repository.dart;
  lib/features/plan/providers/plan_providers.dart;
  lib/features/plan/ui/{plan_screen,plan_day_view,plan_week_view,plan_item_sheet,plan_format}.dart;
  tests: test/drift/app_database/migration_test.dart (+v3→v4 data-integrity),
  test/drift/app_database_migration_test.dart,
  test/features/plan/{plan_repository,plan_providers,plan_screens}_test.dart;
  STATUS.
- Commits: bca6c89 docs, 50d769a schema v4 + repository, 7f96bab providers,
  2280fae screens, <this commit> widget tests + docs.
- Checks: analyze ✅ · tests 286 passed (was 240) · build/install NOT run
  (task forbids APK/adb).
- Notes / assumptions / left undone: v4 is additive only — nothing on an
  existing table changed, and the v3→v4 test seeds a real row in every v3
  table and asserts each field survives. Weekly rows are archived (soft
  delete) and Undo unarchives; a one-off is hard-deleted and Undo re-inserts
  an identical row. "Exactly one of weekdayMask / day" is expressed by the
  two tables (a row physically has only one of them), not by a nullable
  column trick. Overlap detection is engine-only: the day view marks
  conflicting rows and the sheet warns, but Save is always allowed (owner
  decision 4). The sheet's overlap probe looks 14 days ahead for a weekly
  entry, so a semester-long clash is reported from its next two weeks. Times
  come from `showTimePicker`/`showDatePicker` only; the tests drive the form
  with its defaults (09:00–10:00) plus seeded rows, so no picker is tapped.
  PlanScreen opens on Day; tapping a week section header opens that day. No
  version bump, no tag, no merge.

## 2026-12-08 — Freepi (deepseek-v4.1-flash) — fix/drift-cleanup

- Task: make the blocked-category-delete message accurate for both FK
  blockers (transactions AND per-category budgets).
- Changed: lib/features/wallet/ui/wallet_manage_screen.dart (the catch no
  longer claims "has transactions"; it now says "Food is used by
  transactions or budgets — archive it instead?"); test/features/wallet/
  wallet_screens_test.dart (both the transaction case and the budget-only
  case assert the exact new wording, and the budget-only case also asserts
  the old wording is gone).
- Commits: <this commit>.
- Checks: analyze ✅ · tests 213 passed · build/install NOT run (task forbids
  APK/adb).
- Notes / assumptions / left undone: the delete path itself was already
  correct — `category_budgets.categoryId` is `ON DELETE RESTRICT`, so a
  budget-only category throws the same `SqliteException` and lands in the
  same catch. Only the copy was wrong. The wording names both blockers
  because the repository cannot tell which FK fired without an extra query,
  and either way the right action is Archive.
## 2026-12-08 — Freepi (Particle-1) — phase/5-plan

- Task: Phase 5 (Plan/Calendar) spec + pure-Dart engine only — no schema, no UI, no providers.
- Changed: docs/phase5/SPEC.md (new: beginner summary + worked week, v1 scope = day view / week view / next up / weekly items + one-off events, PROPOSED additive schema v4 `plan_items` + `plan_events` with every field justified, engine API, table test plan, 5 owner questions); lib/features/plan/engine/plan_engine.dart (new: PlanKind/PlanItemInfo/PlanEventInfo/PlanOccurrence/PlanConflict, planItemActiveOn, occurrencesForDay, occurrencesForWeek, nextUp, planConflicts, weekDayKeys, formatMinutes); test/features/plan/plan_engine_test.dart (new: 27 table-driven tests); STATUS next-phase pointer.
- Commits: 2c5114a spec, <this commit> engine + tests + docs.
- Checks: analyze ✅ · tests 240 passed (was 213) · build/install NOT run (task forbids APK/adb).
- Notes / assumptions / left undone: day-key math is IMPORTED from `lib/features/habits/engine/habit_engine.dart` (addDays/weekdayOf/mondayOfWeek) instead of being copied — move to `lib/core/time/` only when a third feature needs it. Times are integer minutes since midnight (NPT) and blocks are half-open, so 10:00-11:00 + 11:00-12:00 is not a conflict. `nextUp` takes minuteOfDay and never looks at another day; a block starting exactly now is not "next up". Unknown stored kind strings map to `other` (future-proof). Schema v4 is a PROPOSAL only — `lib/core/db` untouched, so `schemaVersion` is still 3.

## 2026-12-08 — Freepi (Particle-1) — fix/drift-cleanup

- Task: Cleanup pass on the drift migration test assets + lock down the category-delete FK path with tests.
- Changed: test/features/wallet/wallet_repository_test.dart (new: deleting a category that has a `category_budgets` row but no transactions throws and deletes nothing); test/features/wallet/wallet_screens_test.dart (new: same case through Manage categories & budgets — no crash, no raw exception, archive offer shown, category + budget survive); version 0.6.1+10.
- Commits: <this commit>
- Checks: analyze ✅ · tests 213 passed (was 211) · build/install NOT run (task forbids APK/adb; use scripts/check.ps1).
- Notes / assumptions / left undone: `test/drift/generated/schema.dart` is a DIRECTORY (drift's `schema generate <path>.dart` quirk) and is USED — `test/drift/app_database_migration_test.dart:7` imports `generated/schema.dart/schema.dart`, so it was NOT deleted. A later fix would be to regenerate into `test/drift/generated/schema/` (no `.dart`) and update that import; not done here because no schema work is allowed on this branch. The delete flow needs no fix: a budget-only category already falls into the generic catch and shows the "has transactions — archive it instead?" snackbar with a working Archive action — correct behaviour, but the wording is imprecise for the budget-only case (says "transactions" when a budget is the blocker). Existing screens were left untouched per instructions.

## 2026-12-08 — Devin — phase/4-wallet

- Task: Phase 4 — Wallet tab (money in/out, categories, monthly budgets), pure-Dart engine + providers + screens; schema v3 for per-category budgets.
- Changed: docs/phase4/{SPEC,CODE_TOUR}.md; schema v3 category_budgets table + migration test + generated drift assets; lib/core/money/paisa.dart (parse/format, lakh grouping); lib/features/wallet/{engine,wallet_engine.dart, providers/wallet_providers.dart, data/wallet_repository.dart (category update/delete + budget get/watch), ui/{wallet_screen,transaction_sheet,spend_chart,wallet_manage_screen,wallet_icons,wallet_format}.dart}; router /wallet/manage; version 0.6.0+9; STATUS/DECISIONS #25-26.
- Commits: c106d1f spec, 7ab7a3b schema v3 + repo, c07c2ea engine+paisa, 78db415 providers, e54ef17 UI, a4410e2 widget tests, d553ecf docs
- Checks: analyze ✅ · tests 211 passed · build/install via check.ps1 -Install
- Notes / assumptions / left undone: schema v2 → v3 justified by per-category budgets (DECISIONS #25); money = integer paisa everywhere, only float is unclamped budget ratio (#26); drift watch .first never emits in widget-test fake-async — copy-last-month uses one-shot get* queries; manage screen category rows keyed cat-name-<id> because budget rows render the same name; amount field formatter strips '-' so negative-input rejection is covered by parsePaisa unit tests, UI test uses 0/1.234/abc/over-max instead.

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
