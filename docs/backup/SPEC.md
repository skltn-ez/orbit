# Backup & restore spec

Owner decision (2026-12-08): Orbit gets a manual backup/restore in
Settings. Exactly one new package is allowed — `file_picker` — for the
native save/open dialogs. No cloud sync, no automatic backups, no
scheduled anything. This file is the spec; where it is silent, prefer
the simplest safe behaviour.

---

## Beginner summary

Your Orbit data lives in one SQLite file on the phone. **Back up now**
takes a consistent snapshot of that file (SQLite `VACUUM INTO`, so the
copy is never torn while the app is writing) and hands it to the
system save dialog — pick Downloads, Drive, wherever. The file is a
normal `.db` you can keep anywhere safe.

**Restore from backup** is the dangerous direction: it *replaces* all
current data with the file you pick. Before touching anything Orbit
checks the file is really an Orbit database (SQLite header,
`PRAGMA integrity_check`, schema version not newer than the app, all
expected tables present) and always keeps a **safety copy** of the
current database first (last 3 kept). If the restore fails halfway,
Orbit puts the safety copy back automatically.

Older backups are fine: a v2 backup migrates up to the current schema
on open, exactly like an app update would.

---

## Owner decisions (binding)

- One new package only: `file_picker` (pinned `13.4.1` — newest release
  at least 7 days old that resolves against Flutter 3.41.9 / Dart
  3.11.5; `13.5.0` was published 2026-12-06 and is too fresh).
- `path_provider` is declared as a direct dependency — it was already
  in the lockfile transitively via `drift_flutter`; declaring it adds
  no new resolved package. Needed to locate the documents directory.
- No schema change. The "last backup" timestamp lives in a plain file
  in the app documents dir, not in `app_meta` (keeps DB writes out of
  the backup path and out of migrations).
- Restore keeps the last **3** safety copies in
  `documents/safety/orbit-before-restore-<UTC-ms>.db`.

## Export — "Back up now"

Settings → Backup section → **Back up now**:

1. `VACUUM INTO '<temp>'` on the open database — a consistent snapshot
   written to a temp file inside the documents dir. Never copy the
   live `.sqlite` file while it is open.
2. `FilePicker.platform.saveFile` with the bytes read from the temp
   file; suggested name `orbit-backup-YYYY-MM-DD-HHMM.db` where the
   timestamp is **Kathmandu** wall-clock time via `clockProvider`
   (`orbitNow`).
3. Delete the temp file afterwards (success or failure).
4. On success write the current instant (UTC ms) to
   `documents/last-backup.txt`; Settings shows "Last backup: today" /
   "N days ago" / "never" (Kathmandu day comparison).
5. Cancelled picker = silent no-op, not an error.

## Restore — "Restore from backup"

Settings → **Restore from backup**:

1. Coral (`colors.alert`) confirm dialog: explains all current data
   will be replaced and a safety copy is kept. Cancel = nothing.
2. `FilePicker.platform.pickFiles` filtered to `.db`/`.sqlite`/
   `.sqlite3`.
3. **Validate before touching anything** (`BackupValidator`):
   - file starts with the 16-byte SQLite header `SQLite format 3\0`;
   - `PRAGMA integrity_check` returns `ok`;
   - `PRAGMA user_version` is `>= 2` and `<=` the app's
     `schemaVersion` (newer backups are refused — the app can't know
     their shape);
   - every table present at schema v2 exists (`app_meta`, `habits`,
     `habit_logs`, `profile`, `weight_entries`, `food_entries`,
     `money_categories`, `transactions`, `monthly_budgets`). Tables
     added later (`category_budgets`, `plan_items`, `plan_events`,
     `todos`, `habit_steps`, `habit_step_logs`, `app_settings`, and —
     for `user_version >= 8` only — `notes`, `focus_sessions`) are
     created by the normal migration on reopen.
   Any failure → clear snackbar, live data untouched.
4. **Safety copy first**: `VACUUM INTO` the *current* database to
   `documents/safety/orbit-before-restore-<timestamp>.db`, then prune
   to the newest 3.
5. Close the database, copy the picked file over `orbit.sqlite`,
   reopen. Drift runs `onUpgrade` for older backups, so a v2 file
   arrives at the current schema with its rows intact.
6. **Rollback**: if anything fails after the safety copy was written
   (close/copy/reopen/migration), copy the safety file back over
   `orbit.sqlite`, reopen, invalidate providers again, and tell the
   user the restore failed and the previous data was restored.
7. On success: invalidate `appDatabaseProvider` so every repository
   provider rebuilds on the new file; snackbar "Backup restored".

## Testing (no device)

- Round trip: seed habits/logs/food/weight/transactions/budgets/
  category budgets/plan items+events → export snapshot → wipe →
  restore → identical rows.
- v2-schema fixture backup → restore migrates to v4, data intact.
- Rejections (random bytes, truncated db, `user_version` 99, missing
  tables) each leave live data untouched.
- Safety copies: created on every restore attempt, max 3 kept.
- Mid-restore failure rolls back to the safety copy.
- All file work in temp dirs; `AppDatabase.test` on
  `NativeDatabase(File(path))`; awaited `db.close()` teardowns.
