# Orbit — decisions

Numbered, short. Each: decision · why · don't change unless.

1. **Flutter 3.41.9 / Dart 3.11.5, all deps pinned** (drift+drift_dev 2.33.0, riverpod 2.6.1, go_router 17.5.0, sqlite3_flutter_libs, build_runner 2.15.1). Why: flutter's meta 1.17.0 pin breaks newer analyzer-based packages. Don't upgrade Flutter/Dart/Gradle/AGP/Kotlin/SDK or any pub package unless the owner says so.

2. **Clean-room only.** Streak+ (`C:\dev\streak-plus`) and Streak (GPL) code is never copied — specs/docs are read-only behaviour references. Why: GPL contamination + licence cleanliness. Don't copy code; reimplement from specs.

3. **Blocks design + `docs/design/tokens.json` is the design source of truth.** Theme lives in OrbitColors/Text/Space/Radius ThemeExtensions; `test/theme/token_test.dart` fails if a token is missing. No hard-coded colours/sizes in features. Don't hard-code; extend tokens.json + regenerate.

4. **Money = integer paisa** (1 NPR = 100). Never double/float for money. Don't change — floats lose cents.

5. **Calendar days = TEXT 'YYYY-MM-DD' in Asia/Kathmandu** (UTC+05:45, no DST) via `lib/core/time/kathmandu_day.dart`; instants = INTEGER UTC ms; all "now" via injectable `clockProvider` (tests use a fixed clock, never `DateTime.now()`). Don't derive days from timestamps or device timezone.

6. **drift migrations are mandatory per schema change**: bump schemaVersion + onUpgrade step + `dart run drift_dev make-migrations` + `schema generate` + SchemaVerifier migration test. Don't edit schema/migrations without a migration test.

7. **Release signing fails closed**: `android/key.properties` → `C:/Users/skltn/keys/orbit.jks`; missing file = build error, never debug-key fallback. applicationId `com.sira.orbit` forever.

8. **Device installs are `adb install -r` only** — never uninstall, pm clear, or anything wiping app data.

9. **Branching**: `main` always releasable; work on `phase/<n>-<name>`/`fix/<name>`; merge via `gh pr merge --merge --delete-branch`; tags/releases only on main after merge.

10. **No AI attribution** in commits, PRs, tags or release notes; commits use the repo's configured git user only.

11. **NavBar drag = absolute position**: highlighted tab = slot under the finger's x (`localPosition.dx / itemWidth`), commit on release, revert on vertical-leave/cancel. Root cause of the Phase-0.1 inversion: the old code accumulated `details.delta.dx` swipe distance with the wrong sign (swipe-delta semantics, not position) and never previewed the body. Don't reintroduce delta-based or velocity-based tab selection.

12. **go_router tab preview needs `preload: true`** on every StatefulShellBranch, else unvisited tabs have no navigator to preview. Don't remove preload.

13. **Habit streaks count scheduled days only.** Unscheduled days neither break nor extend a streak; a log on an unscheduled day is ignored. Today pending does not break the streak — it anchors on the latest scheduled day ≤ today (today itself if already done). Don't "fix" this to calendar-day streaks.

14. **Habit lifetime start = earliest of createdAt-day and first-log-day** (Kathmandu days). An early log is treated as evidence the habit existed earlier; `createdAt` bounds the window only when no earlier log exists. Archived habits keep computable stats but are excluded from aggregates (today summary).

15. **Heatmap intensity**: null = unscheduled/future/before-start (UI dims); 0 = scheduled not done; 1 = partial <50% of target; 2 = ≥50% but not done; 3 = done. Cells are Mon–Sun week aligned, ending today.

16. **completionRate leaves a pending today out of both numbers** — today counts only once done (same rule as streaks). Don't count it as a scheduled-but-undone day in the denominator.

17. **Editing a habit's schedule recalculates all streaks.** The engine always evaluates the CURRENT scheduleMask over the full history — past streaks are not preserved per-era. The edit form shows "Past streaks are recalculated with the new schedule." Don't add per-era masks without a schema change.

18. **Combine-latest, never asyncExpand, for multi-stream providers.** Drift watch streams never complete, so `Stream.asyncExpand` stalls forever waiting for the outer stream. `_combineLatest` in habit_providers.dart subscribes to both streams and emits on either update. Reuse that helper for any future provider needing 2+ live inputs.

19. **Widget tests must NOT close the in-memory drift DB.** `db.close()` awaits drift's stream-cleanup timers, which cannot fire inside a widget test's fake-async zone — the teardown hangs forever. Leak the in-memory DB instead; unmount the app and `pumpAndSettle()` so the cancel timers fire before test end.

20. **Phase 3 stays on schema v2** — `food_entries` (day/meal/name/kcal/macros), `weight_entries` (UNIQUE day, grams), and `profile.kcalTarget` already covered everything; no migration. Don't add columns without a real need.

21. **Widget-test DB teardown: `tester.runAsync(() => db.close)`** after unmount+pumpAndSettle — runAsync escapes the fake-async zone so drift's cleanup futures complete. Supersedes the leak workaround in #19; all widget tests now close their DB.

22. **Weight "near" window = ±3 days** for change-vs-N-days-ago; nearest weigh-in wins, ties go earlier. On-target kcal window = ±10% inclusive. 7-day average counts only days WITH entries (unlogged ≠ zero, per flightdeck data rules).

23. **All modal bottom sheets go through `showOrbitSheet`** (`lib/core/widgets/orbit_sheet.dart`): `useRootNavigator: true` + `isScrollControlled: true`. Root navigator puts the sheet ABOVE the shell's floating OrbitNavBar — branch-navigator sheets rendered underneath it and covered Save. Content pads bottom by `MediaQuery.viewInsets.bottom` so Save stays above the keyboard. The nav bar hides entirely while `viewInsets.bottom > 0` (it must never ride the keyboard). Don't add per-screen `showModalBottomSheet` calls.

24. **`updateFoodEntry` macro params are `Value<double?>?`** — omit = unchanged, `Value(x)` = set, `const Value(null)` = clear. Plain `double?` can't express "clear to NULL" vs "leave alone"; the food sheet always sends all three so a blank field clears the macro.

25. **Schema v3 = `category_budgets` table only** (month 'YYYY-MM' + categoryId + amountPaisa, index on month). Per-category monthly budgets cannot be expressed by `monthly_budgets` (one overall row per month), and the goal requires them. Purely additive: new table, no column changes, existing rows untouched; the v1→v2 upgrade step explicitly excludes it so it isn't created twice. Migration test seeds v2 habits/logs/food/weight/categories/transactions/budgets and verifies all survive.

26. **Money display = Indian lakh grouping** ("Rs 1,25,000.50"), `.00` dropped for whole rupees, sign before "Rs". `parsePaisa` accepts commas anywhere, rejects empty/non-numeric/negative/zero/>2 decimals/>Rs 1 crore — returns null, never throws, never uses doubles. All money math is integer paisa; the only float in the feature is the unclamped budget `ratio` used for thresholds, never for amounts.

27. **Schema v4 = `plan_items` + `plan_events` only** (additive; nothing on existing tables). Weekly recurring entries live in `plan_items` (weekdayMask Mon=1..Sun=64, startMinute/endMinute = integer minutes since midnight Kathmandu, optional validFrom/validUntil 'YYYY-MM-DD' window, archivedAt soft delete); one-offs live in `plan_events` (single `day` key, hard delete). Split into two tables instead of one nullable-column table so "exactly one of weekday set / single day" is enforced by shape, and so CHECK constraints can differ. `weekday_mask` CHECK is 1..127 — an all-days-off weekly row is meaningless; the sheet also validates mask != 0. Overlaps are warn-only (engine flags, UI marks, Save always allowed — owner decision).

28. **Backup/restore uses `file_picker` 13.4.1 — the only new package.** Pinned exactly: 13.5.0 (2026-12-06) was under 7 days old; 13.4.1 (2026-11-21) is the newest release that resolves against Flutter 3.41.9 / Dart 3.11.5 (needs Dart >=3.10, Flutter >=3.38). `path` and `path_provider` are declared as direct deps even though they were already transitive via drift/drift_flutter — declaring them adds zero new resolved packages and satisfies `depend_on_referenced_packages`. Export is `VACUUM INTO` a temp file (never copy the live file while open) then `FilePicker.saveFile`; restore validates header + `PRAGMA integrity_check` + `user_version` in [2, schemaVersion] + required v2 tables BEFORE touching anything, always `VACUUM INTO`s a safety copy to `documents/safety/` (last 3 kept), swaps the file, and reopens through `appDatabaseProvider` invalidation so drift migrations run. Any post-safety failure rolls back automatically. Don't add auto-backup, cloud sync, or schema changes for this feature.

29. **Coach key lives only in `flutter_secure_storage` 11.2.0** — the one allowed new package, pinned exactly (newest release resolving against Flutter 3.41.9 / Dart 3.11.5; needs Dart >=3.8). Stored under a single prefs key; UI shows it masked (`sk-or-...last4`), never logged, never in drift DB/prefs/backups/repo. `AndroidManifest.xml` sets `android:allowBackup="false"` because the plugin persists via app SharedPreferences which Android auto-backup would otherwise sweep; the in-app backup feature only `VACUUM INTO`s the drift DB file, so the key is never inside an orbit-backup file (covered by a test). Non-secret coach settings (model, default period, noticeSeen flag) live as JSON in `coach-settings.json` in the app documents dir. HTTP is `dart:io HttpClient` behind a `CoachTransport` seam — the `http` package was NOT added. Only `coachContext` output (numbers + habit/category/plan names) and chat turns leave the phone; notes, food names and raw rows never do. Don't store the key anywhere else or re-enable auto-backup.

30. **Release manifest must declare INTERNET itself.** Flutter's template only puts `<uses-permission android:name="android.permission.INTERNET"/>` in debug/profile manifests, so release builds silently lose all network — every Coach request failed with a socket permission error while the phone was online. The permission now lives in `android/app/src/main/AndroidManifest.xml` and `scripts/check.ps1` fails if it disappears. Coach socket errors are mapped honestly: EACCES/EPERM -> `CoachBlockedException` ("the phone blocked the connection"), DNS/no-route -> `CoachOfflineException`, TLS -> `CoachUnavailableException`; every `CoachException` carries a safe `details` category (errno number only, never hostnames/keys/bodies) shown under a "Details" expander in chat and appended to Settings snackbars. `check.ps1` parses `adb devices` by TAB (mDNS serials contain spaces) and `-SelfTest` covers the parser. Don't remove the permission or weaken the secrets/error rules.

31. **Coach cards are model-requested, app-rendered.** The system prompt may emit `[[card:<id>]]` on its own line (7 ids, max 2 per reply); `parseCoachReply` drops unknown/over-cap/malformed tags silently and strips tag-shaped text from prose, so no bracket ever reaches the screen. Each id maps to the SAME widget its tab uses (extracted, not copied — WalletSummaryCard/WalletBudgetCard/PlanNextUpCard/PlanExamCard/WeightTrendCard/insight cards) fed only by local providers; nothing card-related is added to the OpenRouter request and replies still carry no notes/food names. Tap routes: tab cards `go` to their branch; `/fuel/weight` is `push`ed so Back returns to the chat. Don't let the model draw UI or send card data anywhere — ids only.

32. **Schema v5 = `todos` + `habit_steps` + `habit_step_logs` (one additive migration).** v4 -> v5 only creates tables: no existing column, CHECK or row is touched, so a v1/v2/v3/v4 database upgrades without a rebuild. `todos.title` is CHECK 1..120 chars, `due_day` is a Kathmandu `'YYYY-MM-DD'` key or NULL, `done_at` is INTEGER UTC ms (like every other instant in Orbit — drift's `dateTime()` would store seconds). `habit_steps` hangs off `habits` with `ON DELETE CASCADE` (hard delete) and `archived_at` (soft delete) — the same pair of behaviours habits already have; `habit_step_logs` has `UNIQUE(step_id, day)` and cascades from both `habit_steps` and `habits`. Restore validation requires the v5 tables **only** when the backup's `user_version >= 5`, so a v4 file still restores and then migrates. Don't add to-dos or steps to the Coach context, and don't edit this migration after it ships.

33. **To-dos stay local and simple; steps habits are `kind = 'count'` with `target` = active steps.** A to-do is one line (1..120 chars) + optional due day, no repeats/reminders/notes/priorities; open ones sort overdue-first then by due day then oldest-first, done ones hide after 7 days and only collapse into "Done (n)". To-dos are NEVER sent to the Coach (not in `coachContext`, not in "What Coach sees"). A steps habit does NOT get a new `kind` (the CHECK constraint would need a table rebuild): it stays `'count'` with `target` = number of active steps and 2..10 rows in `habit_steps`, and `habit_logs.value` is the number of steps checked that day — written together with the `habit_step_logs` row in one transaction. DECISION (Sira, 2026-12-09): for steps habits ONLY, completion %, strength and heatmap use `min(value/target, 1)` as the day's credit (2 of 4 = 0.5, two half days = 1 day), while the streak still needs `value >= target` and a pending today never breaks it; plain check/count/duration habits keep their exact current behaviour. Editing steps later changes `target`, so past days are re-scored against the new count — the same accepted quirk as editing a schedule (DECISIONS #17). Step titles are never sent to the Coach.
