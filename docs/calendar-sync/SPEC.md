# Calendar sync — Plan <-> Google calendar (task 45)

Two-way sync between Orbit's Plan tab and one calendar in the owner's
Google account, chosen in Orbit. Off by default; enabled in
Settings -> Plan -> "Calendar sync". Owner decisions (12 Dec): plan item
NAME, TIMES, DAYS and LOCATION may leave the phone for that calendar;
plan item NOTES never do — they are never written to an event
description and the sync never reads `DESCRIPTION`. Nothing else
(habits, fuel, wallet, notes, focus) ever reaches the calendar.

Spec: `C:\dev\orbit-tasks\45-calendar-sync.md`. Behaves like
`docs/phase5/SPEC.md` for the plan model.

---

## Architecture

- **No new packages.** Native Kotlin talks to `CalendarContract` over
  the `orbit/calendar` MethodChannel, same pattern as `orbit/update`.
- **No schema change.** All sync state lives in `app_settings` (JSON),
  so a backup carries it for free (PART 5).
- **The sync engine is pure Dart**
  (`lib/features/calendar_sync/engine/sync_engine.dart`): inputs are
  Orbit plan rows, a calendar snapshot and the stored sync state;
  output is a list of operations plus the next sync state. It never
  touches Flutter, drift or a clock ("now" is a parameter).
- **Kotlin only moves data.** `CalendarSync.kt` lists writable
  calendars, reads events in a window and executes insert / update /
  delete. `CalendarSyncJob.kt` is a JobScheduler job with a
  content-URI trigger on `CalendarContract.Events.CONTENT_URI` so a
  calendar edit wakes a sync while the app is closed (it runs a
  headless Flutter engine executing the `calendarSyncEntry` entry
  point, which runs the same Dart engine).

## Stored state (`app_settings` keys)

| Key | Value |
|---|---|
| `calendarSync.enabled` | `'1'` / `'0'` |
| `calendarSync.calendarId` | chosen calendar `_id` as a string |
| `calendarSync.state` | JSON `SyncState` (below) |
| `calendarSync.lastResult` | last one-line result, e.g. `12 sent, 3 imported, 1 skipped` |

`SyncState` JSON:

```json
{
  "pairs": {
    "item:3":  {"ev": 4815162342, "os": "...", "cs": "...", "imported": false},
    "event:7": {"ev": 4815162399, "os": "...", "cs": "...", "imported": true}
  },
  "lastSyncMs": 1765000000000
}
```

- `pairs` maps an Orbit row (`item:<plan_items.id>` /
  `event:<plan_events.id>`) to the calendar event `_id` it is synced
  with, plus the **orbit snapshot** (`os`) and **calendar snapshot**
  (`cs`) taken at the last sync, and `imported` (true when the Orbit
  row was created FROM a calendar event — its Google event is only
  stamped `CUSTOM_APP_*` after the user edits the row in Orbit).
- Snapshots are canonical field strings, not hashes (equality is the
  whole point; a canonical string is debuggable and stable across
  runs). See "Snapshots" below.
- `lastSyncMs` is informational (drives the "last sync" line); it is
  never used for change detection.

## Ownership marks on events

Orbit-written and Orbit-stamped events carry:

- `Events.CUSTOM_APP_PACKAGE = "com.sira.orbit"`
- `Events.CUSTOM_APP_URI = "orbit://plan/item/<id>"` or
  `"orbit://plan/event/<id>"`

On pull, an event is "ours" when `CUSTOM_APP_PACKAGE` is
`com.sira.orbit` **and** the URI parses to an existing Orbit row.
Events without the stamp are import candidates. Events stamped to an
Orbit row that no longer exists (hard-deleted one-off, or an archived
weekly item deleted for good) are deleted from the calendar — Orbit
created them, so deleting is safe.

## Field mapping

### Orbit -> calendar

| Orbit field | Calendar field |
|---|---|
| `name` | `TITLE` |
| weekly `weekdayMask` + `startMinute`/`endMinute` | one series: `RRULE=FREQ=WEEKLY;BYDAY=MO,TU[,…]` (+`;UNTIL=YYYYMMDD` from `validUntil`) |
| one-off `day` + minutes | single `DTSTART`/`DTEND` instants |
| `location` | `EVENT_LOCATION` |
| `kind`, `note`, `sortOrder`, `createdAt` | **never sent** — `DESCRIPTION` stays empty |

- Times are Kathmandu wall clock; `EVENT_TIMEZONE=Asia/Kathmandu` and
  `DTSTART`/`DTEND` are UTC instants computed with the fixed +5:45
  offset (`kOrbitUtcOffset`, no DST).
- Weekly `DTSTART` = the first mask-matching day on/after
  `validFrom`, else on/after the item's Kathmandu created day, else
  today. `DURATION` = `endMinute - startMinute`.
- `validUntil` -> `UNTIL=YYYYMMDD` (inclusive, matches Orbit's
  inclusive bound).
- Orbit `validFrom` has no calendar field; it only picks the
  `DTSTART` anchor. A `validFrom` change therefore recreates the
  series (new `_id`), as do `weekdayMask`, `startMinute` and
  `endMinute` changes — see "Recreate rule".
- `CUSTOM_APP_PACKAGE`/`CUSTOM_APP_URI` are written on every push,
  including the first push of an imported row (that is the "stamp on
  user edit" moment).

### Calendar -> Orbit

| Calendar field | Orbit field |
|---|---|
| `TITLE` | `name` |
| single event `DTSTART`/`DTEND` | `day`, `startMinute`, `endMinute` (Kathmandu) |
| series `RRULE` `BYDAY` | `weekdayMask` |
| series `DTSTART` time + duration | `startMinute`/`endMinute` |
| `RRULE` `UNTIL`/`COUNT` | `validUntil` (inclusive day key) |
| `EVENT_LOCATION` | `location` |
| (absent) | `kind='other'`, `note=null` for imports; existing `kind`/`note`/`validFrom` kept on updates |

- Instants are converted UTC -> Kathmandu (+5:45) before becoming day
  keys / minutes.
- `UNTIL=YYYYMMDD` -> that day key. `UNTIL` with a time -> the
  Kathmandu day of that instant. `COUNT=n` -> the day of the n-th
  `BYDAY` occurrence on/after `DTSTART`.
- Imported weekly items get `validFrom=null` — the series `DTSTART`
  only approximates Orbit's semester start, so it is never pulled
  into `validFrom` (push-only field).

## Sync rules

A sync run:

1. Loads Orbit rows (weekly items incl. archived, one-off events),
   reads calendar events in the window **-7 .. +90 days** around
   today, loads `SyncState`.
2. Matches calendar events to Orbit rows by `CUSTOM_APP_URI`, then by
   the stored `ev` id (covers imports not yet stamped).
3. For each pair computes `os` (Orbit canonical) and `cs` (calendar
   canonical mapped to Orbit fields) and compares with the stored
   snapshots:
   - only `os` changed -> **push** (update, or recreate — see below)
   - only `cs` changed -> **pull** (update the Orbit row)
   - both changed -> **conflict: Orbit wins**, push, count a conflict
   - neither -> nothing (idempotent)
4. Orbit rows with no pair -> **push create** (active rows only;
   archived unpaired rows are ignored).
5. Archived weekly rows with a pair -> **push delete** the event and
   drop the pair. One-off events are hard-deleted in Orbit, so a
   missing `event:` row with a stamped event -> **push delete**.
6. Paired calendar events absent from the read (deleted in the
   calendar app, `deleted=0` query) -> **pull delete**: archive the
   weekly item (reversible), hard-delete the one-off row (there is no
   archive for `plan_events`; the user can re-add it). The pair is
   dropped. Never deletes calendar events Orbit did not create —
   except the imported-item case below.
7. Calendar events with no pair and no Orbit stamp, inside the
   window:
   - all-day (`DTSTART` allDay or no end) -> **skipped**
   - single timed event -> **import** as a one-off `plan_events` row
     (`kind='other'`, description never read)
   - `RRULE` = simple `FREQ=WEEKLY;BYDAY=..` with optional
     `UNTIL`/`COUNT`/`INTERVAL=1`, no `EXDATE`/`RDATE` -> **import**
     as a weekly `plan_items` row (`kind='other'`)
   - any other recurrence, exceptions (`RECURRENCE_ID` set —
     single-occurrence overrides stay calendar-only), zero/negative
     duration -> **skipped**
8. For an imported pair, a later Orbit-side edit pushes the update
   AND stamps `CUSTOM_APP_*` (the event then matches by URI like any
   Orbit event). Untouched imports are never written to Google.
9. Deletes in Orbit of an imported row delete the matching Google
   event — the one case where Orbit removes an event it did not
   create (owner decision: "unless the user deleted the matching
   imported item in Orbit").
10. Applies pull mutations to the DB, executes push ops through the
    channel, stores the new `SyncState` + `lastSyncMs` +
    `lastResult`, returns the result line.

### Snapshots

- `os` (weekly): `name | mask | start | end | location | validFrom |
  validUntil` — `kind`, `note`, `sortOrder`, `createdAt` excluded
  (not calendar-visible; a note-only edit must not push).
- `os` (one-off): `name | day | start | end | location`.
- `cs`: the same fields as `os` but derived from the calendar event
  through the calendar->Orbit mapping, minus `validFrom` (not
  representable). For a pushed pair `cs` is the canonical form of
  what Orbit wrote, so a push leaves both snapshots equal to the new
  state and the next run is a no-op.

### Recreate rule

A weekly series is **recreated** (delete old `_id`, insert new,
update the pair) when `weekdayMask`, `validFrom` or `startMinute`
changes — those fields define `DTSTART`/`BYDAY` identity and Google
cannot move a series' anchor in place. `endMinute` (duration),
`validUntil` (`UNTIL`), `name` and `location` update in place.

### Result line

`<sent> sent, <imported> imported, <skipped> skipped` plus
`, <n> conflict(s), kept Orbit` when conflicts occurred and
`, <n> removed` when calendar-side deletes were applied. Stored in
`calendarSync.lastResult` and shown under the sync section.

## Triggers

- **App start / resume** — `calendarSyncAutoProvider` (watched once
  from `OrbitApp`) runs a sync when the app starts and on every
  resume, only while enabled.
- **After any plan edit** — the same provider listens to the plan
  items+events stream and runs a sync **debounced 5 s** so a burst of
  sheet saves produces one sync.
- **Sync now** — the button in Settings -> Plan.
- **While closed** — `CalendarSyncJobService`, a JobScheduler job
  registered with `addTriggerContentUri(
  CalendarContract.Events.CONTENT_URI)` and scheduled only while sync
  is enabled. On a calendar change it starts a headless
  `FlutterEngine` running the `@pragma('vm:entry-point')`
  `calendarSyncEntry()` which runs one sync through the same service
  and reports back over a channel so the engine is disposed.

Sync is idempotent: matching is by `CUSTOM_APP_URI` / stored event
id, and a second identical run produces zero ops.

## Privacy

- Outgoing payload per event: `TITLE` (name), `DTSTART`/`DTEND` or
  `RRULE`, `EVENT_LOCATION`, `EVENT_TIMEZONE`, `CUSTOM_APP_*`.
  `DESCRIPTION` is always empty; `note` is never read into any
  outgoing map (a unit test asserts this).
- Incoming: `DESCRIPTION` is never selected. Only title, times,
  location, recurrence shape and the custom-app marks are read.
- Calendar names shown in the picker come from the device calendar
  provider (account + display name + colour); nothing is uploaded.

## Edge cases

- **Permission denied** — the switch stays off and the section shows
  a one-line explanation; runtime `READ_CALENDAR` +
  `WRITE_CALENDAR` are requested only when the user turns sync on.
- **No writable calendars** — picker shows "No writable calendars".
- **Calendar deleted / account removed** — reads return empty or
  throw; the run reports failure, state is untouched, switch stays
  on (user can pick another calendar or turn off).
- **Series edited to a non-simple RRULE in Google** — `cs` changes but
  cannot map; counted skipped, hashes left stale so it retries (and
  recounts) each sync. Orbit data is never overwritten by an
  unmappable calendar state.
- **`DTSTART` anchor vs `validFrom`** — pull never writes
  `validFrom`; a Google-side `DTSTART` change updates times/days but
  keeps Orbit's `validFrom`.
- **Backup/restore** — `app_settings` rows ride inside the backup
  file. After a restore the stored `ev` ids may be stale on a
  different device; matching falls back to `CUSTOM_APP_URI`, which
  re-pairs every Orbit-stamped event before any create, so a restore
  never duplicates events. Imported-but-unstamped pairs whose `ev`
  id is stale are treated as new calendar events and re-imported —
  documented limitation (their Orbit rows keep `imported` pairs only
  via `ev`; a URI-stamped event is the durable link).

## Test plan

`test/features/calendar_sync/`:

- `sync_engine_test.dart` — table tests over pure inputs: create,
  edit each field on each side, delete each side, both-side conflict,
  import single / weekly / complex-RRULE / all-day / exception
  instance, idempotent second run, restore re-match by URI, notes
  absent from every outgoing payload.
- `calendar_sync_service_test.dart` — in-memory DB + fake bridge:
  enable flow, permission denied, picker data, sync-now result line,
  debounce.
- `calendar_sync_section_test.dart` — widget test of the Settings ->
  Plan section with a `MethodChannel` fake / fake bridge.

Kotlin: mapping helpers stay thin; no new test deps (the project has
no Android unit-test setup — logic lives in Dart where it is tested).
