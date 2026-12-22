# Orbit — agent notes

Personal Android app: a day tracker where every part of life owns a colour
(design: `docs/design/DESIGN-SYSTEM.md` + `docs/design/tokens.json` — the
design source of truth). Repo: github.com/skltn-ez/orbit.

## Start here

1. Read `docs/STATUS.md` (where we are), then `docs/DECISIONS.md` (why
   things are the way they are), then the current phase spec
   (`docs/phase<N>/SPEC.md`).
2. Finish line for every task:
   `powershell -NoProfile -ExecutionPolicy Bypass -File scripts/check.ps1`
   must be green (analyze + tests + release build; `-Install` also installs).
3. Every session must end with a `docs/LOG.md` entry; update
   `docs/STATUS.md` if the phase state changed.
4. One agent per folder at a time — use `git worktree` for parallel work.
5. Never edit drift schema/migrations without a migration test
   (`test/drift/`).

## Rules

- Spec-first: behaviour specs live in `C:\dev\flightdeck\docs` and
  `C:\dev\streak-plus\docs\plus` — READ-ONLY references. NEVER copy code
  from `C:\dev\streak-plus` or from Streak (GPL). Specs/docs only.
- Flutter is pinned at **3.41.9 / Dart 3.11.5 — do NOT upgrade.** Dependency
  versions must resolve against this SDK (notably `meta` is pinned to 1.17.0
  by the Flutter SDK, which constrains analyzer-based tooling — drift and
  drift_dev are pinned to 2.33.0 for this reason).
- Time zone is **Asia/Kathmandu (UTC+5:45)**; all dates are local dates —
  use `lib/core/utils/local_clock.dart`, never raw `DateTime.now()` for
  user-facing dates.
- PowerShell 5.1: `.ps1` scripts must be pure ASCII (no em-dashes/smart
  quotes — PS 5.1 misreads UTF-8-no-BOM); read UTF-8 files with
  `Get-Content -Encoding UTF8`.
- No hard-coded colours or sizes in `lib/features/` — read
  `OrbitColors`/`OrbitText`/`OrbitSpace`/`OrbitRadius` via
  `context.orbitColors` etc. Area colour is passed into shared components,
  never duplicated.
- Bump `kAppVersion` in `lib/core/app_version.dart` with the pubspec
  `version:` line (without `+build`); `scripts/check.ps1` fails when
  they differ.
- One commit per task; `git add` specific paths, **never `git add -A`**;
  never rewrite history or force-push.
- Secrets never in the repo. Run `git grep -i -n "password\|storepass\|\.jks"`
  and `git grep -n -E "sk-or-[A-Za-z0-9_-]{16,}"` before every push and
  confirm nothing secret is tracked (the Coach OpenRouter key lives only
  in flutter_secure_storage — never in the DB, files, logs or backups).
- `.gitignore` must keep covering: `*.jks`, `*.keystore`, `key.properties`,
  `local.properties`, `/build`, `*.apk`.

## Commit identity

- Every commit is authored and committed as the repo's configured git user.
  Never set `--author`, never change `git config user.*`.
- No "Co-authored-by:", "Generated with", "Devin" or any AI attribution
  lines in commit messages, PR titles/bodies, tags or release notes.
- Install the commit-msg attribution guard once per clone:
  `powershell -NoProfile -ExecutionPolicy Bypass -File scripts/install-hooks.ps1`
  (sets `core.hooksPath=.githooks`; `scripts/check.ps1` fails on
  attribution lines in branch commits too).

## Branching

- `main` is always releasable. Work happens on `phase/<n>-<name>` or
  `fix/<name>` branches, merged via PR with
  `gh pr merge --merge --delete-branch`.
- Tags and releases only on `main` after merge.

## Data rules

- Money: integer paisa (1 NPR = 100 paisa). Never double for money.
- Calendar days: TEXT 'YYYY-MM-DD' in Asia/Kathmandu local time
  (UTC+05:45, no DST), via one shared helper. Instants: INTEGER UTC
  milliseconds.
- All "now"/"today" go through an injectable Clock provider. Tests use a
  fixed clock — never `DateTime.now()`.
- Every schema change = schemaVersion bump + migration + schema dump +
  migration test.

## Pipeline (every task)

1. `flutter analyze` clean + `flutter test` FULLY green.
2. `flutter build apk --release --split-per-abi`.
3. `adb install -r` on the phone — NEVER `adb uninstall`, `pm clear` or
   anything that wipes app data; if install fails, log it and continue.
   Device rule: on-device checks must leave no trace — delete anything
   you add on the phone to verify a flow (test backups, picked files,
   temp artifacts), and say so in the report.
4. GitHub release on skltn-ez/orbit: from the PC with
   `gh release create --prerelease`, or signed on GitHub by the `release`
   workflow (`docs/RELEASING.md`).
5. Push.

## Signing

Release builds read `android/key.properties` (gitignored) →
`C:/Users/skltn/keys/orbit.jks`. If it is missing the release build FAILS
with a clear message — never fall back to the debug key for release.
On GitHub the same key comes from secrets in the `release` environment
(main only); see `docs/RELEASING.md`.
`applicationId` is `com.sira.orbit` forever; label "Orbit".

## Architecture

- `lib/core/` — theme (token ThemeExtensions generated from tokens.json),
  db (drift), widgets (Block, OrbitCard, SegmentedSelector, SegmentPager,
  AddFab, OrbitNavBar), utils.
- `lib/features/<feature>/{data,domain,ui}` — feature code.
- State: Riverpod (`ProviderScope` in `main.dart`, providers in
  `lib/core/**/providers.dart`).
- DB: drift (SQLite) via `drift_flutter`. `schemaVersion` bumps require an
  `onUpgrade` step AND regenerating migration test assets:
  `dart run drift_dev make-migrations` then
  `dart run drift_dev schema generate drift_schemas/app_database test/drift/generated/schema.dart`.
- Navigation: go_router; five tabs in a `StatefulShellRoute` (OrbitShell +
  OrbitNavBar), Settings/About pushed on top.

## Working style

- `/goal` drives phased work (`docs/ROADMAP.md`); lanes get disjoint files.
- Logic touching dates, counts or storage gets unit tests. Widget tests for
  every shared component. Fix flaky tests at the root, never with longer
  timeouts.
