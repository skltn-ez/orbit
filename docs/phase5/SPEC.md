# Phase 5 — Plan / Calendar spec

Behaviour references (READ-ONLY, specs only — never code):
`C:\dev\streak-plus\docs\plus` (`phase-calendar.md`, `REPORT-calendar.md`,
`ROADMAP.md`, `phase-2.md` §Lane T) and `C:\dev\flightdeck\docs`
(`PLAN.md` §4.2–4.3: optional scheduled local time per habit, days of
week, start/end date, weekly training calendar). This file is the Orbit
spec; where they differ, this file wins.

Phase 5 ships the whole tab: schema v4 (`plan_items` + `plan_events`),
the pure-Dart engine, the Riverpod providers and the Day/Week screens.
The owner answered the v1 questions on 2026-12-08 — see **Owner
decisions** below; that section is binding and the schema/UI sections
match it.

---

## Beginner summary

The **Plan** tab answers one question: *"what is on today, and what is
next?"*

It is not a to-do list and not a Google Calendar clone. It holds the
things that have a **time of day**: your college classes, your gym
sessions, and the occasional one-off (an exam, a dentist appointment).

There are only two kinds of entry:

1. **Weekly item** — repeats on chosen weekdays. "DBMS class, Sun and
   Tue, 10:00–11:30, room 204, semester runs 2026-01-05 → 2026-05-29."
2. **One-off event** — happens exactly once on one date. "Database exam,
   Wed 2026-03-11, 09:00–11:00."

Orbit turns those into **occurrences** on a real date, and then shows:

- **Day view** — every occurrence for one date, in time order, with a
  blue left bar for classes/training (Blocks design, `train` blue).
- **Week view** — Monday→Sunday, same items spread across the columns.
- **Next up** — the single next thing that has not started yet today,
  so opening the app shows "Next up: Gym, 18:15" without scrolling.

Worked example — a real week (Mon 2026-03-09 → Sun 2026-03-15, NPT):

| Entry | Rule | Shown on |
|---|---|---|
| DBMS class | weekly, Sun + Tue, 10:00–11:30, semester 2026-01-05 → 2026-05-29 | Sun 8th, Tue 10th |
| Gym | weekly, Mon + Wed + Fri, 18:15–19:15, no semester bound | Mon 9th, Wed 11th, Fri 13th |
| Database exam | one-off, Wed 2026-03-11, 09:00–11:00 | Wed 11th only |

- Tue 2026-03-10 → DBMS class 10:00–11:30 (1 occurrence).
- Wed 2026-03-11 → exam 09:00–11:00 **and** gym 18:15–19:15 (2
  occurrences, no conflict — they only touch nothing, they are apart).
- Next up on Wed 11th at 12:00 → "Gym 18:15".
- Next up on Wed 11th at 23:59 → nothing (the day is over).
- If you move the gym to 10:30 on Wed, the exam (09:00–11:00) and the
  gym (10:30–11:30) **overlap** → the week view marks Wednesday as a
  conflict. 10:00–11:00 next to 11:00–12:00 is **not** a conflict.

---

## What the Plan tab does in v1 (small on purpose)

One screen, two segments via the shared `SegmentedSelector` +
`SegmentPager` (same widget as Fuel/Wallet):

- **Day (default segment)** — the selected date's occurrences in time
  order. Header: "Plan" + date label + ‹ › steppers + "Today" jump when
  away. Each row is an OrbitCard with a blue left bar: time
  ("10:00 – 11:30"), name, kind chip, and a small location line. Every
  kind uses the blue `train` colour (see decision 2); `alert` coral is
  reserved for warnings and destructive actions, never decoration.
- **Week** — Mon→Sun for the week containing the selected date, 7
  stacked day sections (device width decides; the engine returns a flat
  ordered list either way). Today's section is marked and tapping a day
  section switches to Day view for that date.
- **Next up** — one OrbitCard above the segments on today only:
  "Next up · Gym 18:15". Out of the day → the card says "Nothing left
  today". Not today → the card is hidden.
- **Upcoming exams** — a strip under the day list: every exam-kind
  occurrence in the next 30 days with "in N days".
- Adding: FAB (`train` blue) → sheet with a Weekly/One-off toggle and
  kind chips; the form is the same fields the engine takes. Weekly rows
  also appear in Settings → Plan (later); one-offs never repeat.
- Empty states: "No classes or sessions yet" + "Add your first class"
  for an empty day; "Nothing scheduled this week" for an empty week.

Explicitly **out of v1** (kept out of the schema too): device calendar
sync, Google sign-in, RRULE export, reminders/notifications, multiple
calendars per user, attendees, drag-to-reschedule.

---

## Owner decisions (2026-12-08) — binding

1. **Day view is the default segment**; Week is one tap away.
2. **Kinds are `class`, `training`, `exam`, `other`.** An exam is its own
   kind, not `other`. *All* kinds render in the blue `train` colour;
   coral `alert` is only for warnings and destructive actions.
3. **Weekly items have an optional `validFrom`/`validUntil` semester
   window.** No pause feature in v1.
4. **Overlaps are allowed.** A conflicting entry saves, the day view
   shows a warning marker on the conflicting rows and the sheet shows a
   warning line while editing. Touching blocks (`10:00–11:00` next to
   `11:00–12:00`) are not overlaps.
5. **Timed entries only.** No all-day / untimed entries in v1.

---

## Schema v4 (additive only)

v3 today: `app_meta`, `habits`, `habit_logs`, `profile`, `food_entries`,
`weight_entries`, `money_categories`, `transactions`, `monthly_budgets`,
`category_budgets`.

v4 adds **two tables and nothing else**. No column is dropped, renamed
or retyped; every existing row is untouched. Migration:
`schemaVersion 3 → 4` + `onUpgrade` step creating both tables + drift
migration assets + SchemaVerifier test proving v3 data survives.

### `plan_items` — weekly recurring entries (class / training / exam / other)

| Column | Type | Why |
|---|---|---|
| `id` | INT PK autoincrement | Stable identity for edit/delete/occurrence mapping. |
| `name` | TEXT NOT NULL | "DBMS", "Gym" — the only thing the row must have. |
| `kind` | TEXT NOT NULL, CHECK IN ('class','training','exam','other') | The four v1 kinds (decision 2); drives the chip label and future filters. All kinds render blue, so `kind` never picks a colour. |
| `weekdayMask` | INT NOT NULL DEFAULT 0, CHECK 0..127 | Same Mon=1 … Sun=64 bitmask as `habits.scheduleMask` (DECISIONS #13/#17) — one mental model, one set of helpers (`1 << (weekday-1)`). 0 = no days = never shown (kept, not special-cased). |
| `startMinute` | INT NOT NULL, CHECK 0..1439 | Minutes since midnight, Asia/Kathmandu. Integers match the app's "no float, local wall clock" rule; a time of day is not an instant and must not be stored as UTC ms (it would drift across devices/zones). |
| `endMinute` | INT NOT NULL, CHECK 1..1440 AND `end_minute > start_minute` | Same unit. 1440 allows "ends at midnight"; strictly greater than start forbids zero/negative-length blocks (the engine also relies on `start < end`). |
| `location` | TEXT NULL | Room / teacher / gym — the reference specs show room and teacher on class cards. |
| `note` | TEXT NULL | Free text ("bring lab manual"); flightdeck §4.3 keeps workout notes. |
| `validFrom` | TEXT NULL ('YYYY-MM-DD') | Optional semester/term **start** day key, inclusive. Why nullable: gym has no semester, a class does. Day keys (not ms) per DECISIONS #5. |
| `validUntil` | TEXT NULL ('YYYY-MM-DD') | Optional **end** day key, inclusive — an RRULE-style `UNTIL` from the reference spec, expressed as a local date. Inclusive because "semester ends 2026-05-29" means that Friday still has class. |
| `createdAt` | INT NOT NULL | UTC ms, same as `habits.createdAt`; ordering + future sync/backup. |
| `archivedAt` | INT NULL | Soft delete, like `habits.archivedAt` / `money_categories.archivedAt`: past occurrences keep their name instead of vanishing. |
| `sortOrder` | INT NOT NULL DEFAULT 0 | Stable manual order for same-time items and the manage list. |

Index: `idx_plan_items_archived` on `archivedAt` (list queries filter on
it). Weekday/mask lookups happen in Dart on a handful of rows — no index
needed.

### `plan_events` — one-off entries

| Column | Type | Why |
|---|---|---|
| `id` | INT PK autoincrement | Stable identity. |
| `name` | TEXT NOT NULL | "Database exam". |
| `kind` | TEXT NOT NULL, CHECK IN ('class','training','exam','other') | The same four kinds as `plan_items` (decision 2) — an exam is its own kind, and a one-off exam is the common case. |
| `day` | TEXT NOT NULL ('YYYY-MM-DD') | Kathmandu day key (DECISIONS #5) — a one-off happens on a date, so no weekday mask and no validity window. |
| `startMinute` | INT NOT NULL, CHECK 0..1439 | Same minute unit as `plan_items`. |
| `endMinute` | INT NOT NULL, CHECK 1..1440 AND `end_minute > start_minute` | Same rule as `plan_items`. |
| `location` | TEXT NULL | Where. |
| `note` | TEXT NULL | Free text. |
| `createdAt` | INT NOT NULL | UTC ms. |

Index: `idx_plan_events_day` on `day` (every query is "give me this day
/ this week").

### Why two tables and not one

A weekly item has a mask + validity window and no date; a one-off has a
date and no mask. One table would need four nullable columns plus CHECKs
that each row type fills the right half — exactly the kind of
half-empty row the project avoids (`food_entries` vs `weight_entries`
are separate for the same reason). Two small tables + one merged
`PlanOccurrence` value in the engine keeps every column meaningful, and
splitting them makes "exactly one of (weekdayMask, day)" a fact of the
schema rather than a CHECK that half the rows have to satisfy.

### Time model (hard rules)

- Times are **integer minutes since midnight in Asia/Kathmandu**
  (0 … 1440). No `DateTime`, no UTC ms, no device zone.
- Dates are **'YYYY-MM-DD' day keys**, exactly like habits/fuel/wallet.
- "Now" is injected (`clockProvider`) and turned into a day key + a
  minute-of-day by the provider layer; the engine never reads a clock.
- A block is half-open `[startMinute, endMinute)`: `10:00–11:00` and
  `11:00–12:00` do not overlap.

---

## Engine API (`lib/features/plan/engine/plan_engine.dart`)

Pure Dart. No Flutter, no drift, no `DateTime.now()`. Inputs are plain
value classes (callers adapt drift rows), "today" is always a parameter.

```dart
enum PlanKind { classSession, training, other, exam }

class PlanItemInfo {            // a plan_items row
  const PlanItemInfo({
    required this.id,
    required this.name,
    required this.kind,
    required this.weekdayMask,
    required this.startMinute,
    required this.endMinute,
    this.location,
    this.note,
    this.validFrom,
    this.validUntil,
    this.archivedAtMs,
    this.sortOrder = 0,
  });
  // ... fields as above; `kind` stays a String
  // ('class'|'training'|'exam'|'other')
}

class PlanEventInfo {           // a plan_events row
  const PlanEventInfo({
    required this.id,
    required this.name,
    required this.kind,        // 'class'|'training'|'other'|'exam'
    required this.day,
    required this.startMinute,
    required this.endMinute,
    this.location,
  });
}

class PlanOccurrence {          // one thing on one date
  const PlanOccurrence({
    required this.day,
    required this.source,      // PlanSource.weekly | PlanSource.oneOff
    required this.sourceId,
    required this.name,
    required this.kind,
    required this.startMinute,
    required this.endMinute,
    this.location,
    this.note,
  });
}

class PlanConflict { const PlanConflict(this.a, this.b); final PlanOccurrence a, b; }

// --- day-key helpers (re-exported, not re-written) ---
// addDays / weekdayOf / mondayOfWeek come from habit_engine.dart and
// KathmanduDay; the plan engine adds only:
List<String> weekDayKeys(String dayKeyInWeek);   // Mon..Sun, 7 keys

// --- activity window ---
bool planItemActiveOn(PlanItemInfo item, String day);

// --- occurrences ---
List<PlanOccurrence> occurrencesForDay(
  List<PlanItemInfo> items,
  List<PlanEventInfo> events,
  String day,
);
List<PlanOccurrence> occurrencesForWeek(
  List<PlanItemInfo> items,
  List<PlanEventInfo> events,
  String dayInWeek,        // any day; week is Mon..Sun
);

// --- next up ---
PlanOccurrence? nextUp(
  List<PlanItemInfo> items,
  List<PlanEventInfo> events,
  String day,
  int minuteOfDay,         // 0..1440, "now" supplied by the caller
);

// --- conflicts ---
List<PlanConflict> planConflicts(List<PlanOccurrence> occurrences);

// --- small helpers used by the UI ---
String formatMinutes(int m);            // 9:05 -> "09:05"; 1440 -> "24:00"
int minutesOfDayOf(int hour, int minute); // == hour * 60 + minute
PlanKind planKindFromString(String stored); // total: unknown -> other
int compareOccurrences(PlanOccurrence a, PlanOccurrence b); // canonical order
```

Semantics, written down so tests can pin them:

- `planItemActiveOn` = `weekdayMask` has `weekdayOf(day)` **and**
  (`validFrom` == null or `day >= validFrom`) **and**
  (`validUntil` == null or `day <= validUntil`). Archived items
  (`archivedAtMs != null`) are **not** active. String comparison is
  safe because every day key is zero-padded 'YYYY-MM-DD'.
- `occurrencesForDay` = active weekly items on that day + one-off events
  whose `day` equals it, sorted by `startMinute`, then `endMinute` desc
  (longer first), then `name`, then `sourceId`.
- `occurrencesForWeek` = the 7 day lists from Monday, flattened;
  occurrences keep their own `day`, so the UI can group.
- `nextUp` = the first occurrence of `day` whose `startMinute >
  minuteOfDay` (a block already started is **not** "next up");
  `null` when nothing is left. It never looks at another day.
- `planConflicts` = every unordered pair in one day with
  `a.startMinute < b.endMinute && b.startMinute < a.endMinute`. Touching
  blocks (`a.end == b.start`) are not conflicts. Returned in list order.
- `formatMinutes` handles 1440 → "24:00" and pads to two digits; 0 is
  "00:00".
- **Day-key math is not re-written**: the engine imports `addDays`,
  `weekdayOf` and `mondayOfWeek` from
  `lib/features/habits/engine/habit_engine.dart` (pure Dart, no DB) and
  adds only `weekDayKeys`. If a third feature ever needs them, move the
  three helpers into `lib/core/time/` and re-export — not before.

---

## Test plan (`test/features/plan/plan_engine_test.dart`)

Table-driven, fixed day keys, no clock, no DB (engine tests already
exist; the provider/repository/screen tests are listed after them):

1. **Empty** — no items, no events → empty day, empty week, `nextUp`
   null, no conflicts.
2. **Single item** — one weekly class → appears only on its weekday.
3. **Recurring on several weekdays** — mask Sun+Tue+Fri → exactly those
   three in a week, in time order.
4. **One-off on a recurring day** — both occurrences on the same date,
   correctly ordered; the one-off does not appear the next week.
5. **Semester boundaries** — `validFrom` = first day → present; day
   before → absent; `validUntil` = last day → present; day after →
   absent; both null → always active; `validUntil < validFrom` → never
   active (degenerate, no crash).
6. **Overlaps** — 09:00–11:00 vs 10:00–11:30 → one conflict; three
   mutually overlapping blocks → three pairs.
7. **Touching but not overlapping** — 10:00–11:00 and 11:00–12:00 → no
   conflict; same start → conflict.
8. **Next up** — at 23:59 → null; at exactly a block's start → that
   block is skipped, the following one wins; nothing left today → null;
   day with only past blocks → null.
9. **Week view crossing a month boundary** — Mon 2026-03-30 →
   Sun 2026-04-05: 7 keys, first is `2026-03-30`, last `2026-04-05`,
   items on both sides of the boundary appear once each.

The full `flutter test` suite must stay green — the engine is additive.

### Data layer (`test/drift/app_database/migration_test.dart`,
`test/features/plan/plan_repository_test.dart`)

- v3 → v4 with a real row in **every** v3 table (habits, habit_logs,
  profile, food_entries, weight_entries, money_categories,
  transactions, monthly_budgets, category_budgets): every row is
  unchanged and `plan_items`/`plan_events` start empty.
- The generated `migrateAndValidate` loop stays green for every
  version pair (v1→v4, v2→v4, v3→v4).
- CHECK constraints: `end_minute > start_minute`, minute ranges, the
  four kinds, `weekday_mask` 0..127.
- Repository: add/update/archive a weekly item, add/update/delete a
  one-off, and the watch streams emit the new rows.

### Providers (`test/features/plan/plan_providers_test.dart`)

In-memory DB + overridden `clockProvider`; `_combineLatest` must emit
for both sources (no `asyncExpand`, DECISIONS #18).

### Screens (`test/features/plan/plan_screens_test.dart`)

Empty state; add a weekly class → shows on its weekdays only; one-off
exam → shows on its day and in upcoming exams; semester boundaries;
overlap warning with save still allowed; touching times warn nothing;
validation errors; edit; delete + undo; day/week switch; date nav.
In-memory DB, `tester.runAsync(db.close)` teardown (DECISIONS #21), no
sleeps and no longer timeouts.

---

## Finish line for phase 5

`flutter analyze` clean + `flutter test` green → LOG entry → commit on
`phase/5-plan` → push. No version bump, no APK, no adb.
