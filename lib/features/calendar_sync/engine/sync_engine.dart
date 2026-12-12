/// Pure-Dart two-way sync engine: Orbit plan rows <-> calendar events.
///
/// No Flutter, no drift, no `DateTime.now()`: "today" and the sync window
/// are parameters, instants arrive as UTC milliseconds and leave as UTC
/// milliseconds. Kathmandu is UTC+05:45 with no DST, so wall-clock <->
/// instant conversion is fixed-offset arithmetic ([kOrbitUtcOffset]).
///
/// See docs/calendar-sync/SPEC.md for the mapping and rules this file
/// implements. The service layer (`calendar_sync_service.dart`) feeds it
/// drift rows + a calendar snapshot + the stored [SyncState] and executes
/// the returned [PushOp]s / [OrbitMutation]s.
library;

import '../../../core/time/kathmandu_day.dart';
import '../../../core/utils/local_clock.dart' show kOrbitUtcOffset;
import '../../habits/engine/habit_engine.dart' show addDays, weekdayOf;

/// Our package stamp on calendar events we created or adopted.
const String kOrbitCalendarPackage = 'com.sira.orbit';
const String kOrbitCalendarTimeZone = 'Asia/Kathmandu';

/// Orbit-side snapshot of a weekly `plan_items` row. `kind`, `note`,
/// `sortOrder` and `createdAt` are deliberately absent: they are not
/// calendar-visible, so changing them must not push.
String orbitItemSnapshot({
  required String name,
  required int weekdayMask,
  required int startMinute,
  required int endMinute,
  required String? location,
  required String? validFrom,
  required String? validUntil,
}) =>
    'W|$name|$weekdayMask|$startMinute|$endMinute|${location ?? ''}|'
    '${validFrom ?? ''}|${validUntil ?? ''}';

/// Orbit-side snapshot of a one-off `plan_events` row.
String orbitEventSnapshot({
  required String name,
  required String day,
  required int startMinute,
  required int endMinute,
  required String? location,
}) =>
    'E|$name|$day|$startMinute|$endMinute|${location ?? ''}';

/// A weekly `plan_items` row as the engine sees it.
class OrbitPlanItem {
  const OrbitPlanItem({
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
    this.archived = false,
    this.createdDay,
  });

  final int id;
  final String name;

  /// Stored kind string — never synced, kept for completeness.
  final String kind;
  final int weekdayMask;
  final int startMinute;
  final int endMinute;
  final String? location;
  final String? note;
  final String? validFrom;
  final String? validUntil;
  final bool archived;

  /// Kathmandu 'YYYY-MM-DD' of `createdAt` — the DTSTART anchor fallback.
  final String? createdDay;

  String get orbitKey => 'item:$id';
}

/// A one-off `plan_events` row as the engine sees it.
class OrbitPlanEvent {
  const OrbitPlanEvent({
    required this.id,
    required this.name,
    required this.kind,
    required this.day,
    required this.startMinute,
    required this.endMinute,
    this.location,
    this.note,
  });

  final int id;
  final String name;
  final String kind;
  final String day;
  final int startMinute;
  final int endMinute;
  final String? location;
  final String? note;

  String get orbitKey => 'event:$id';
}

/// One row read from `CalendarContract.Events` (or the fake in tests).
class CalEvent {
  const CalEvent({
    required this.id,
    required this.title,
    required this.dtstartUtcMs,
    this.dtendUtcMs,
    this.durationMinutes,
    this.allDay = false,
    this.location,
    this.timeZone,
    this.rrule,
    this.hasExdate = false,
    this.hasRdate = false,
    this.recurrenceId,
    this.originalId,
    this.customAppPackage,
    this.customAppUri,
  });

  /// `Events._id`.
  final int id;
  final String title;
  final int dtstartUtcMs;

  /// Resolved end instant (from `DTEND` or `DURATION`); null when the
  /// provider gave neither.
  final int? dtendUtcMs;
  final int? durationMinutes;
  final bool allDay;
  final String? location;
  final String? timeZone;
  final String? rrule;
  final bool hasExdate;
  final bool hasRdate;

  /// Non-null on single-occurrence exceptions of a series — those stay
  /// calendar-only and are counted as skipped.
  final String? recurrenceId;
  final int? originalId;
  final String? customAppPackage;
  final String? customAppUri;
}

/// One expanded occurrence read from `CalendarContract.Instances` —
/// the provider-applied view of a recurring event (EXDATE, RDATE and
/// moved occurrences already resolved).
class CalInstance {
  const CalInstance({
    required this.eventId,
    required this.beginUtcMs,
    this.endUtcMs,
    this.title = '',
    this.allDay = false,
    this.location,
  });

  /// `Events._id` of the series this instance belongs to.
  final int eventId;
  final int beginUtcMs;
  final int? endUtcMs;
  final String title;
  final bool allDay;
  final String? location;
}

/// One synced pair: Orbit row <-> calendar event, with the snapshots
/// taken at the last sync.
class SyncPair {
  const SyncPair({
    required this.orbitKey,
    required this.eventId,
    required this.os,
    required this.cs,
    this.imported = false,
  });

  /// `item:<id>` or `event:<id>`.
  final String orbitKey;

  /// `Events._id`; -1 marks a create whose id the channel has not
  /// returned yet (the service fills it in).
  final int eventId;
  final String os;
  final String cs;

  /// True when the Orbit row was imported FROM this calendar event —
  /// its Google event is only stamped `CUSTOM_APP_*` after the user
  /// edits the row in Orbit.
  final bool imported;

  SyncPair copyWith({int? eventId, String? os, String? cs, bool? imported}) =>
      SyncPair(
        orbitKey: orbitKey,
        eventId: eventId ?? this.eventId,
        os: os ?? this.os,
        cs: cs ?? this.cs,
        imported: imported ?? this.imported,
      );
}

/// A calendar event mapped onto Orbit fields — the common shape both
/// snapshots and pull mutations are built from.
class CalMapping {
  const CalMapping._({
    required this.weekly,
    required this.name,
    this.weekdayMask,
    this.day,
    required this.startMinute,
    required this.endMinute,
    this.location,
    this.validUntil,
    this.anchorDay,
  });

  factory CalMapping.weekly({
    required String name,
    required int weekdayMask,
    required int startMinute,
    required int endMinute,
    String? location,
    String? validUntil,
    String? anchorDay,
  }) => CalMapping._(
    weekly: true,
    name: name,
    weekdayMask: weekdayMask,
    startMinute: startMinute,
    endMinute: endMinute,
    location: location,
    validUntil: validUntil,
    anchorDay: anchorDay,
  );

  factory CalMapping.single({
    required String name,
    required String day,
    required int startMinute,
    required int endMinute,
    String? location,
  }) => CalMapping._(
    weekly: false,
    name: name,
    day: day,
    startMinute: startMinute,
    endMinute: endMinute,
    location: location,
    anchorDay: day,
  );

  final bool weekly;
  final String name;
  final int? weekdayMask;
  final String? day;
  final int startMinute;
  final int endMinute;
  final String? location;
  final String? validUntil;

  /// Kathmandu day of the series `DTSTART` (weekly) — the anchor a
  /// recreated series must keep. Equals [day] for single events.
  final String? anchorDay;
}

/// Calendar-side snapshot: the same field set as the Orbit snapshot but
/// derived through the calendar->Orbit mapping (no `validFrom` — the
/// calendar cannot represent it).
String calSnapshot(CalMapping m) => m.weekly
    ? 'W|${m.name}|${m.weekdayMask}|${m.startMinute}|${m.endMinute}|'
          '${m.location ?? ''}|${m.validUntil ?? ''}'
    : 'E|${m.name}|${m.day}|${m.startMinute}|${m.endMinute}|'
          '${m.location ?? ''}';

/// The [CalMapping] an Orbit row would produce on the calendar — used
/// for the `cs` snapshot stored after a push, so the next read-back
/// compares equal.
CalMapping mappingFromItem(OrbitPlanItem item) => CalMapping.weekly(
  name: item.name,
  weekdayMask: item.weekdayMask,
  startMinute: item.startMinute,
  endMinute: item.endMinute,
  location: item.location,
  validUntil: item.validUntil,
);

CalMapping mappingFromEvent(OrbitPlanEvent event) => CalMapping.single(
  name: event.name,
  day: event.day,
  startMinute: event.startMinute,
  endMinute: event.endMinute,
  location: event.location,
);

// ---------------------------------------------------------------------------
// Time helpers (Kathmandu = UTC+05:45, fixed offset)
// ---------------------------------------------------------------------------

/// Kathmandu wall-clock fields of a UTC instant: returns
/// `(dayKey, minuteOfDay)`.
(String, int) kathmanduDayAndMinute(int utcMs) {
  final wall = DateTime.fromMillisecondsSinceEpoch(
    utcMs,
    isUtc: true,
  ).add(kOrbitUtcOffset);
  final key =
      '${wall.year.toString().padLeft(4, '0')}-'
      '${wall.month.toString().padLeft(2, '0')}-'
      '${wall.day.toString().padLeft(2, '0')}';
  return (key, wall.hour * 60 + wall.minute);
}

/// UTC milliseconds for a Kathmandu wall-clock day + minute-of-day.
int kathmanduWallToUtcMs(String dayKey, int minuteOfDay) {
  final d = KathmanduDay.fromDayKey(dayKey);
  if (d == null) return 0;
  final naiveUtc = DateTime.utc(
    d.year,
    d.month,
    d.day,
  ).add(Duration(minutes: minuteOfDay));
  return naiveUtc.subtract(kOrbitUtcOffset).millisecondsSinceEpoch;
}

/// 'YYYY-MM-DD' of a UTC instant's UTC calendar date — all-day fields
/// are calendar dates and are NEVER converted to Kathmandu.
String utcDayKeyOf(int utcMs) {
  final d = DateTime.fromMillisecondsSinceEpoch(utcMs, isUtc: true);
  return '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}

/// The day keys an all-day event covers: UTC dates from the floor of
/// [startUtcMs] up to but not including [endUtcMs] (exclusive; null
/// means a single day). Multi-day events yield one key per day.
List<String> allDayUtcDays(int startUtcMs, int? endUtcMs) {
  final first = DateTime.fromMillisecondsSinceEpoch(startUtcMs, isUtc: true);
  var ms = DateTime.utc(first.year, first.month, first.day)
      .millisecondsSinceEpoch;
  final endMs = endUtcMs ?? ms + 86400000;
  final days = <String>[];
  while (ms < endMs) {
    days.add(utcDayKeyOf(ms));
    ms += 86400000;
  }
  return days;
}

// ---------------------------------------------------------------------------
// RRULE parsing / building
// ---------------------------------------------------------------------------

const _bydayCodes = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];

/// `FREQ=WEEKLY;BYDAY=MO,TU[;UNTIL=YYYYMMDD]` for a mask.
String weeklyRrule(int weekdayMask, {String? validUntil}) {
  final days = <String>[
    for (var i = 0; i < 7; i++)
      if (weekdayMask & (1 << i) != 0) _bydayCodes[i],
  ];
  var rule = 'FREQ=WEEKLY;BYDAY=${days.join(',')}';
  if (validUntil != null) {
    rule += ';UNTIL=${validUntil.replaceAll('-', '')}';
  }
  return rule;
}

class _ParsedRrule {
  const _ParsedRrule({
    required this.weekdayMask,
    this.untilDay,
    this.count,
  });

  final int weekdayMask;
  final String? untilDay;
  final int? count;
}

/// Parses a *simple* weekly RRULE. Returns null for anything else
/// (other frequencies, intervals, BYMONTH, …) — those events are
/// skipped, never imported and never allowed to overwrite Orbit.
_ParsedRrule? _parseSimpleWeeklyRrule(String rrule) {
  final parts = <String, String>{};
  for (final raw in rrule.split(';')) {
    final eq = raw.indexOf('=');
    if (eq <= 0) return null;
    parts[raw.substring(0, eq).trim().toUpperCase()] = raw
        .substring(eq + 1)
        .trim()
        .toUpperCase();
  }
  if (parts['FREQ'] != 'WEEKLY') return null;
  if (parts['INTERVAL'] != null && parts['INTERVAL'] != '1') return null;
  final byday = parts['BYDAY'];
  if (byday == null || byday.isEmpty) return null;
  var mask = 0;
  for (final code in byday.split(',')) {
    final idx = _bydayCodes.indexOf(code.trim());
    if (idx < 0) return null;
    mask |= 1 << idx;
  }
  if (mask == 0) return null;

  String? untilDay;
  int? count;
  final until = parts['UNTIL'];
  if (until != null) {
    untilDay = rruleUntilDay(until);
    if (untilDay == null) return null;
  }
  final countRaw = parts['COUNT'];
  if (countRaw != null) {
    count = int.tryParse(countRaw);
    if (count == null || count <= 0) return null;
    if (until != null) return null; // both bounds: not "simple"
  }
  return _ParsedRrule(weekdayMask: mask, untilDay: untilDay, count: count);
}

/// `UNTIL=20260529` / `20260529T235959Z` -> 'YYYY-MM-DD'. Date-only
/// values are already calendar dates; `Z` datetimes convert to
/// Kathmandu; naive datetimes keep their date part (RFC local time).
String? rruleUntilDay(String until) {
  final u = until.trim().toUpperCase();
  if (RegExp(r'^\d{8}$').hasMatch(u)) {
    return '${u.substring(0, 4)}-${u.substring(4, 6)}-${u.substring(6, 8)}';
  }
  final m = RegExp(
    r'^(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})(Z?)$',
  ).firstMatch(u);
  if (m == null) return null;
  final day = '${m.group(1)}-${m.group(2)}-${m.group(3)}';
  if (m.group(7) == 'Z') {
    final utcMs = DateTime.utc(
      int.parse(m.group(1)!),
      int.parse(m.group(2)!),
      int.parse(m.group(3)!),
      int.parse(m.group(4)!),
      int.parse(m.group(5)!),
      int.parse(m.group(6)!),
    ).millisecondsSinceEpoch;
    return kathmanduDayAndMinute(utcMs).$1;
  }
  return KathmanduDay.fromDayKey(day) == null ? null : day;
}

/// The day of the [count]-th mask occurrence on/after [anchorDay]
/// (the anchor itself counts when it matches). Null when the count is
/// unreachable within ~10 years.
String? countUntilDay(String anchorDay, int weekdayMask, int count) {
  var seen = 0;
  for (var i = 0; i < 3700; i++) {
    final day = addDays(anchorDay, i);
    if (weekdayMask & (1 << (weekdayOf(day) - 1)) != 0) {
      seen++;
      if (seen == count) return day;
    }
  }
  return null;
}

// ---------------------------------------------------------------------------
// Calendar event -> Orbit mapping
// ---------------------------------------------------------------------------

/// A row the calendar side wants in Orbit for a managed series — the
/// fields a `plan_events` row must carry. The occurrence key lives in
/// the surrounding map, not here.
class _ManagedWant {
  const _ManagedWant({
    required this.day,
    required this.startMinute,
    required this.endMinute,
    required this.name,
    this.location,
  });

  final String day;
  final int startMinute;
  final int endMinute;
  final String name;
  final String? location;
}

class _CalMapResult {
  const _CalMapResult._(this.mapping, this.skipReason);

  final CalMapping? mapping;

  /// One of the `kSkip*` buckets when [mapping] is null.
  final String? skipReason;
}

_CalMapResult _mapCalEvent(CalEvent cal) {
  if (cal.allDay) return const _CalMapResult._(null, kSkipAllDay);
  if (cal.recurrenceId != null) {
    return const _CalMapResult._(null, kSkipOccurrence);
  }
  if (cal.hasExdate || cal.hasRdate) {
    return const _CalMapResult._(null, kSkipRepeat);
  }
  final endUtc = cal.dtendUtcMs;
  if (endUtc == null || endUtc <= cal.dtstartUtcMs) {
    return const _CalMapResult._(null, kSkipUnmappable);
  }

  final (startDay, startMinute) = kathmanduDayAndMinute(cal.dtstartUtcMs);
  final (rawEndDay, rawEndMinute) = kathmanduDayAndMinute(endUtc);
  int endMinute;
  if (rawEndDay == startDay) {
    endMinute = rawEndMinute;
  } else if (rawEndDay == addDays(startDay, 1) && rawEndMinute == 0) {
    endMinute = 1440; // ends at midnight — Orbit's max endMinute
  } else {
    return const _CalMapResult._(null, kSkipMidnight);
  }
  if (endMinute <= startMinute) {
    return const _CalMapResult._(null, kSkipUnmappable);
  }

  final rrule = cal.rrule;
  if (rrule == null || rrule.trim().isEmpty) {
    return _CalMapResult._(
      CalMapping.single(
        name: cal.title,
        day: startDay,
        startMinute: startMinute,
        endMinute: endMinute,
        location: _emptyToNull(cal.location),
      ),
      null,
    );
  }

  final parsed = _parseSimpleWeeklyRrule(rrule);
  if (parsed == null) {
    return const _CalMapResult._(null, kSkipRepeat);
  }

  String? validUntil = parsed.untilDay;
  if (validUntil == null && parsed.count != null) {
    validUntil = countUntilDay(startDay, parsed.weekdayMask, parsed.count!);
    if (validUntil == null) {
      return const _CalMapResult._(null, kSkipUnmappable);
    }
  }

  return _CalMapResult._(
    CalMapping.weekly(
      name: cal.title,
      weekdayMask: parsed.weekdayMask,
      startMinute: startMinute,
      endMinute: endMinute,
      location: _emptyToNull(cal.location),
      validUntil: validUntil,
      anchorDay: startDay,
    ),
    null,
  );
}

/// Maps a calendar event onto Orbit fields, or null when it cannot be
/// represented (all-day, cross-midnight, complex recurrence, no end).
CalMapping? mapCalEvent(CalEvent cal) => _mapCalEvent(cal).mapping;

/// Why [mapCalEvent] returns null for [cal] — one of the `kSkip*`
/// buckets. Null when the event maps cleanly.
String? calSkipReason(CalEvent cal) => _mapCalEvent(cal).skipReason;

/// True when [cal] is a recurring event the engine can hold as a simple
/// weekly `plan_items` row: not all-day, no EXDATE/RDATE, and a plain
/// `FREQ=WEEKLY;BYDAY` rule (INTERVAL 1, at most one of UNTIL/COUNT).
bool _isSimpleWeeklyCal(CalEvent cal) =>
    !cal.allDay &&
    !cal.hasExdate &&
    !cal.hasRdate &&
    _parseSimpleWeeklyRrule(cal.rrule ?? '') != null;

/// Maps one timed [CalInstance] onto Orbit fields with the same rules
/// as a single calendar event: same Kathmandu day, or end at next-day
/// 00:00 -> endMinute 1440. Null when it cannot be represented.
_ManagedWant? _timedInstanceWant(
  CalInstance inst,
  String name,
  String? location,
) {
  final endUtc = inst.endUtcMs;
  if (endUtc == null || endUtc <= inst.beginUtcMs) return null;
  final (startDay, startMinute) = kathmanduDayAndMinute(inst.beginUtcMs);
  final (rawEndDay, rawEndMinute) = kathmanduDayAndMinute(endUtc);
  int endMinute;
  if (rawEndDay == startDay) {
    endMinute = rawEndMinute;
  } else if (rawEndDay == addDays(startDay, 1) && rawEndMinute == 0) {
    endMinute = 1440;
  } else {
    return null;
  }
  if (endMinute <= startMinute) return null;
  return _ManagedWant(
    day: startDay,
    startMinute: startMinute,
    endMinute: endMinute,
    name: name,
    location: location,
  );
}

String? _emptyToNull(String? s) =>
    (s == null || s.trim().isEmpty) ? null : s;

/// Does a weekly series still produce an occurrence inside
/// [windowStart]..[windowEnd] (inclusive day keys)? Used so ended
/// series are not imported.
bool seriesHasOccurrenceInWindow({
  required String anchorDay,
  required int weekdayMask,
  required String? validUntil,
  required String windowStart,
  required String windowEnd,
}) {
  for (
    var day = windowStart;
    day.compareTo(windowEnd) <= 0;
    day = addDays(day, 1)
  ) {
    if (day.compareTo(anchorDay) < 0) continue;
    if (validUntil != null && day.compareTo(validUntil) > 0) continue;
    if (weekdayMask & (1 << (weekdayOf(day) - 1)) != 0) return true;
  }
  return false;
}

// ---------------------------------------------------------------------------
// Orbit -> calendar write model
// ---------------------------------------------------------------------------

/// Everything the channel needs to insert/update one event. Weekly
/// writes carry [rrule]; the native side stores them as DURATION +
/// DTSTART (DTEND stays null) and single writes as DTEND.
class CalEventWrite {
  const CalEventWrite({
    required this.title,
    required this.dtstartUtcMs,
    required this.durationMinutes,
    this.location,
    this.rrule,
    this.customAppUri,
    this.allDay = false,
  });

  final String title;
  final int dtstartUtcMs;
  final int durationMinutes;
  final String? location;
  final String? rrule;
  final String? customAppUri;
  final bool allDay;
}

/// The day a weekly series anchors on: first mask-matching day on/after
/// `validFrom`, else the created day, else today.
String seriesAnchorDay(OrbitPlanItem item, String today) {
  final from = item.validFrom ?? item.createdDay ?? today;
  for (var i = 0; i < 7; i++) {
    final day = addDays(from, i);
    if (item.weekdayMask & (1 << (weekdayOf(day) - 1)) != 0) return day;
  }
  return from;
}

CalEventWrite? writeForItem(OrbitPlanItem item, String today) {
  if (item.weekdayMask == 0) return null;
  final anchor = seriesAnchorDay(item, today);
  return CalEventWrite(
    title: item.name,
    dtstartUtcMs: kathmanduWallToUtcMs(anchor, item.startMinute),
    durationMinutes: item.endMinute - item.startMinute,
    location: item.location,
    rrule: weeklyRrule(item.weekdayMask, validUntil: item.validUntil),
    customAppUri: 'orbit://plan/item/${item.id}',
  );
}

CalEventWrite writeForEvent(OrbitPlanEvent event) => CalEventWrite(
  title: event.name,
  dtstartUtcMs: kathmanduWallToUtcMs(event.day, event.startMinute),
  durationMinutes: event.endMinute - event.startMinute,
  location: event.location,
  customAppUri: 'orbit://plan/event/${event.id}',
);

// ---------------------------------------------------------------------------
// Operations and mutations
// ---------------------------------------------------------------------------

sealed class PushOp {
  const PushOp();

  /// Orbit row key this op belongs to (`item:<id>` / `event:<id>`), used
  /// to update the pair's event id after a create/replace.
  String get orbitKey;
}

/// Insert a new event for an unpaired Orbit row.
class PushCreate extends PushOp {
  const PushCreate({required this.orbitKey, required this.write});

  @override
  final String orbitKey;
  final CalEventWrite write;
}

/// Update an existing paired event in place.
class PushUpdate extends PushOp {
  const PushUpdate({
    required this.orbitKey,
    required this.eventId,
    required this.write,
  });

  @override
  final String orbitKey;
  final int eventId;
  final CalEventWrite write;
}

/// Delete a paired (or orphaned) event.
class PushDelete extends PushOp {
  const PushDelete({required this.orbitKey, required this.eventId});

  @override
  final String orbitKey;
  final int eventId;
}

/// Recreate a series/single as the other shape or with a new anchor:
/// delete [oldEventId], insert [write], repoint the pair.
class PushReplace extends PushOp {
  const PushReplace({
    required this.orbitKey,
    required this.oldEventId,
    required this.write,
  });

  @override
  final String orbitKey;
  final int oldEventId;
  final CalEventWrite write;
}

/// A change the sync wants applied to Orbit's own tables. The service
/// translates these into repository calls; [MutCreateItem] /
/// [MutCreateEventRow] carry the pair data for an import so the service
/// can register `item:<newId>`/`event:<newId>` after insert.
sealed class OrbitMutation {
  const OrbitMutation();
}

class MutArchiveItem extends OrbitMutation {
  const MutArchiveItem(this.id);
  final int id;
}

class MutDeleteEventRow extends OrbitMutation {
  const MutDeleteEventRow(this.id);
  final int id;
}

class MutUpdateItem extends OrbitMutation {
  const MutUpdateItem({
    required this.id,
    this.name,
    this.weekdayMask,
    this.startMinute,
    this.endMinute,
    this.location,
    this.clearLocation = false,
    this.validUntil,
    this.clearValidUntil = false,
  });

  final int id;
  final String? name;
  final int? weekdayMask;
  final int? startMinute;
  final int? endMinute;
  final String? location;
  final bool clearLocation;
  final String? validUntil;
  final bool clearValidUntil;
}

class MutUpdateEventRow extends OrbitMutation {
  const MutUpdateEventRow({
    required this.id,
    this.name,
    this.day,
    this.startMinute,
    this.endMinute,
    this.location,
    this.clearLocation = false,
  });

  final int id;
  final String? name;
  final String? day;
  final int? startMinute;
  final int? endMinute;
  final String? location;
  final bool clearLocation;
}

/// An imported calendar event becoming a weekly `plan_items` row.
/// [importOs]/[importCs] are the snapshots to store under the new
/// `item:<id>` pair once the insert returns its id.
class MutCreateItem extends OrbitMutation {
  const MutCreateItem({
    required this.name,
    required this.weekdayMask,
    required this.startMinute,
    required this.endMinute,
    this.location,
    this.validUntil,
    required this.calendarEventId,
    required this.importOs,
    required this.importCs,
  });

  final String name;
  final int weekdayMask;
  final int startMinute;
  final int endMinute;
  final String? location;
  final String? validUntil;
  final int calendarEventId;
  final String importOs;
  final String importCs;
}

/// An imported calendar event becoming a one-off `plan_events` row.
class MutCreateEventRow extends OrbitMutation {
  const MutCreateEventRow({
    required this.name,
    required this.day,
    required this.startMinute,
    required this.endMinute,
    this.location,
    required this.calendarEventId,
    required this.importOs,
    required this.importCs,
  });

  final String name;
  final String day;
  final int startMinute;
  final int endMinute;
  final String? location;
  final int calendarEventId;
  final String importOs;
  final String importCs;
}

/// A calendar-owned one-off `plan_events` row: one day of an all-day
/// event or one expanded repeat occurrence. Registered in the sync
/// state's `managed` map (never `pairs`) once the insert returns its id.
class MutCreateManagedEvent extends OrbitMutation {
  const MutCreateManagedEvent({
    required this.seriesKey,
    required this.occKey,
    required this.name,
    required this.day,
    required this.startMinute,
    required this.endMinute,
    this.location,
  });

  /// `a:<calEventId>` for an all-day event, `i:<calEventId>@<beginMs>`
  /// for an expanded repeat occurrence.
  final String seriesKey;

  /// The covered day ('YYYY-MM-DD', UTC date for all-day rows) or the
  /// instance begin ms for timed occurrences.
  final String occKey;
  final String name;
  final String day;
  final int startMinute;
  final int endMinute;
  final String? location;
}

/// Skip-reason buckets counted in [SyncCounts.skipReasons]. The service
/// turns them into the parenthesised tail of the result line.
const kSkipAllDay = 'all-day';
const kSkipRepeat = 'repeat';
const kSkipOccurrence = 'occurrence';
const kSkipMidnight = 'midnight';
const kSkipWindow = 'window';
const kSkipUnmappable = 'unmappable';

class SyncCounts {
  const SyncCounts({
    this.sent = 0,
    this.imported = 0,
    this.skipped = 0,
    this.conflicts = 0,
    this.removed = 0,
    this.skipReasons = const {},
  });

  /// Push ops emitted (create/update/delete/replace).
  final int sent;

  /// New Orbit rows created from calendar events.
  final int imported;

  /// Calendar events not imported (all-day, complex recurrence,
  /// exceptions, unmappable).
  final int skipped;

  /// Per-bucket skip counts, keyed by the `kSkip*` constants; sums to
  /// [skipped].
  final Map<String, int> skipReasons;

  /// Pairs where both sides changed — Orbit won.
  final int conflicts;

  /// Orbit rows archived/deleted because their calendar event is gone.
  final int removed;

  SyncCounts copyWith({
    int? sent,
    int? imported,
    int? skipped,
    int? conflicts,
    int? removed,
    Map<String, int>? skipReasons,
  }) => SyncCounts(
    sent: sent ?? this.sent,
    imported: imported ?? this.imported,
    skipped: skipped ?? this.skipped,
    skipReasons: skipReasons ?? this.skipReasons,
    conflicts: conflicts ?? this.conflicts,
    removed: removed ?? this.removed,
  );
}

class SyncOutcome {
  const SyncOutcome({
    required this.mutations,
    required this.pushes,
    required this.pairs,
    required this.counts,
    this.managed = const {},
    this.calDeleted = const {},
  });

  final List<OrbitMutation> mutations;
  final List<PushOp> pushes;

  /// The next `SyncState.pairs`. Creates carry `eventId == -1` until the
  /// service fills in the id the channel returned; failed creates must
  /// be dropped by the service.
  final Map<String, SyncPair> pairs;

  /// The next `SyncState.managed`: series key -> occurrence key ->
  /// Orbit `plan_events` id for calendar-owned rows (all-day days and
  /// expanded repeat occurrences). Rows created this run are absent
  /// until the service merges its pending registrations.
  final Map<String, Map<String, int>> managed;

  /// The next `SyncState.calDeleted`: `seriesKey|occKey` tombstones for
  /// calendar-owned rows the user deleted in Orbit.
  final Set<String> calDeleted;
  final SyncCounts counts;
}

// ---------------------------------------------------------------------------
// Engine
// ---------------------------------------------------------------------------

/// Which way rows may flow in one sync run (settings
/// `calendarSync.direction`; missing means [both]).
enum SyncDirection {
  /// Orbit <-> calendar, current behaviour.
  both,

  /// Orbit -> calendar only: pushes happen, calendar edits/deletes
  /// never touch Orbit rows and nothing is imported.
  send,

  /// Calendar -> Orbit only: imports and pulls happen, no push op is
  /// ever emitted (repair pass included, enforced by the service).
  fetch,
}

/// Everything one sync run needs. [today] is a Kathmandu 'YYYY-MM-DD';
/// the import window is today-7 .. today+90 (spec PART 3).
class SyncInput {
  const SyncInput({
    required this.items,
    required this.events,
    required this.calendarEvents,
    required this.pairs,
    required this.today,
    this.direction = SyncDirection.both,
    this.instances = const [],
    this.managed = const {},
    this.calDeleted = const {},
  });

  final List<OrbitPlanItem> items;
  final List<OrbitPlanEvent> events;
  final List<CalEvent> calendarEvents;
  final Map<String, SyncPair> pairs;
  final String today;
  final SyncDirection direction;

  /// Expanded occurrences of recurring events that cannot be held as
  /// simple weekly items (other frequencies, intervals, EXDATE/RDATE,
  /// COUNT+UNTIL, all-day series).
  final List<CalInstance> instances;

  /// Calendar-owned rows from the stored sync state: series key ->
  /// occurrence key -> Orbit `plan_events` id.
  final Map<String, Map<String, int>> managed;

  /// `seriesKey|occKey` tombstones: calendar-owned days the user
  /// deleted in Orbit — never re-imported while the parent lives.
  final Set<String> calDeleted;
}

/// `orbit://plan/item/<id>` / `orbit://plan/event/<id>` -> orbit key.
String? orbitKeyFromUri(String? uri) {
  if (uri == null) return null;
  final m = RegExp(r'^orbit://plan/(item|event)/(\d+)$').firstMatch(uri);
  if (m == null) return null;
  return '${m.group(1)}:${m.group(2)}';
}

/// Computes the operations for one sync run. Pure: same input, same
/// output — a second run on unchanged state emits nothing.
SyncOutcome computeSync(SyncInput input) {
  final mutations = <OrbitMutation>[];
  final pushes = <PushOp>[];
  var counts = const SyncCounts();
  final pairs = Map<String, SyncPair>.of(input.pairs);
  final skipReasons = <String, int>{};

  /// Counts one skipped calendar event under [reason].
  SyncCounts skip(SyncCounts c, String reason) {
    skipReasons[reason] = (skipReasons[reason] ?? 0) + 1;
    return c.copyWith(skipped: c.skipped + 1);
  }

  final calById = {for (final c in input.calendarEvents) c.id: c};
  final usedCalIds = <int>{};

  OrbitPlanItem? itemOf(String key) {
    if (!key.startsWith('item:')) return null;
    final id = int.tryParse(key.substring(5));
    for (final i in input.items) {
      if (i.id == id) return i;
    }
    return null;
  }

  OrbitPlanEvent? eventOf(String key) {
    if (!key.startsWith('event:')) return null;
    final id = int.tryParse(key.substring(6));
    for (final e in input.events) {
      if (e.id == id) return e;
    }
    return null;
  }

  bool orbitRowExists(String key) => itemOf(key) != null || eventOf(key) != null;

  String osOfItem(OrbitPlanItem i) => orbitItemSnapshot(
    name: i.name,
    weekdayMask: i.weekdayMask,
    startMinute: i.startMinute,
    endMinute: i.endMinute,
    location: i.location,
    validFrom: i.validFrom,
    validUntil: i.validUntil,
  );

  String osOfEvent(OrbitPlanEvent e) => orbitEventSnapshot(
    name: e.name,
    day: e.day,
    startMinute: e.startMinute,
    endMinute: e.endMinute,
    location: e.location,
  );

  // -- pass A: classify calendar events ---------------------------------
  // URI-stamped events claim their Orbit row authoritatively; exceptions
  // and orphaned stamps are handled here.
  final claimed = <String, CalEvent>{};
  for (final cal in input.calendarEvents) {
    if (cal.recurrenceId != null) {
      counts = skip(counts, kSkipOccurrence);
      usedCalIds.add(cal.id);
      continue;
    }
    if (cal.customAppPackage != kOrbitCalendarPackage) continue;
    final key = orbitKeyFromUri(cal.customAppUri);
    if (key == null || !orbitRowExists(key)) {
      // Stamped but the Orbit row is gone and no pair tracks this event
      // — Orbit created it, so deleting is safe. Paired orphans are
      // deleted in pass C together with the pair cleanup.
      final tracked = pairs.values.any((p) => p.eventId == cal.id);
      if (!tracked && input.direction != SyncDirection.fetch) {
        pushes.add(PushDelete(orbitKey: 'cal:${cal.id}', eventId: cal.id));
        counts = counts.copyWith(sent: counts.sent + 1);
      }
      usedCalIds.add(cal.id);
      continue;
    }
    claimed.putIfAbsent(key, () => cal);
    usedCalIds.add(cal.id);
  }

  // -- pass B: URI-claimed pairs -----------------------------------------
  // A stamped event whose stored pair is missing or points elsewhere
  // (restore on a new device, re-stamp) is adopted with fresh snapshots
  // so nothing pushes or pulls spuriously.
  final adoptedKeys = <String>{};
  for (final entry in claimed.entries) {
    final key = entry.key;
    final cal = entry.value;
    final existing = pairs[key];
    if (existing != null && existing.eventId == cal.id) continue;
    final item = itemOf(key);
    final evt = item == null ? eventOf(key) : null;
    if (item == null && evt == null) continue;
    final os = item != null ? osOfItem(item) : osOfEvent(evt!);
    final mapping = mapCalEvent(cal);
    pairs[key] = SyncPair(
      orbitKey: key,
      eventId: cal.id,
      os: os,
      cs: mapping == null ? '!' : calSnapshot(mapping),
      imported: existing?.imported ?? false,
    );
    adoptedKeys.add(key);
  }

  // -- pass C: stored pairs -----------------------------------------------
  for (final entry in Map<String, SyncPair>.of(pairs).entries) {
    final key = entry.key;
    if (adoptedKeys.contains(key)) continue;
    if (claimed.containsKey(key)) continue; // steady-state pair: diff below
    final pair = entry.value;
    final item = itemOf(key);
    final evt = item == null ? eventOf(key) : null;
    final cal = calById[pair.eventId];

    if (item == null && evt == null) {
      // Orbit row hard-deleted. If the calendar event still exists the
      // user removed it in Orbit — delete the event (Orbit created it,
      // or it is the imported item the user deleted). Fetch mode never
      // deletes calendar events; the stamped orphan is left alone.
      if (cal != null && input.direction != SyncDirection.fetch) {
        pushes.add(PushDelete(orbitKey: key, eventId: pair.eventId));
        counts = counts.copyWith(sent: counts.sent + 1);
      }
      pairs.remove(key);
      continue;
    }

    if (cal == null) {
      if (input.direction == SyncDirection.send ||
          (input.direction == SyncDirection.fetch && !pair.imported)) {
        // Send: the calendar is write-only, so the vanished event is
        // recreated by pass D like any unpaired row. Fetch: Orbit-owned
        // pairs are frozen — drop the dead pair, the row stays as is.
        pairs.remove(key);
        continue;
      }
      // The calendar event is gone (deleted in the calendar app).
      if (item != null) {
        if (!item.archived) {
          mutations.add(MutArchiveItem(item.id));
          counts = counts.copyWith(removed: counts.removed + 1);
        }
      } else {
        mutations.add(MutDeleteEventRow(evt!.id));
        counts = counts.copyWith(removed: counts.removed + 1);
      }
      pairs.remove(key);
      continue;
    }

    if (cal.customAppPackage == kOrbitCalendarPackage &&
        orbitKeyFromUri(cal.customAppUri) != key) {
      // The event now belongs to a different Orbit row.
      pairs.remove(key);
      continue;
    }

    // A paired event is consumed — pass E must not import it again
    // (imported pairs are unstamped by design).
    usedCalIds.add(cal.id);

    counts = _processPair(
      key: key,
      item: item,
      evt: evt,
      cal: cal,
      pair: pair,
      today: input.today,
      pairs: pairs,
      mutations: mutations,
      pushes: pushes,
      counts: counts,
      skipReasons: skipReasons,
      direction: input.direction,
    );
  }

  // Steady-state claimed pairs still need their diff — run them now
  // (claimed events were skipped in pass C above).
  for (final entry in claimed.entries) {
    final key = entry.key;
    if (adoptedKeys.contains(key)) continue;
    final pair = pairs[key];
    if (pair == null) continue;
    final item = itemOf(key);
    final evt = item == null ? eventOf(key) : null;
    final cal = entry.value;
    if (item == null && evt == null) continue;
    counts = _processPair(
      key: key,
      item: item,
      evt: evt,
      cal: cal,
      pair: pair,
      today: input.today,
      pairs: pairs,
      mutations: mutations,
      pushes: pushes,
      counts: counts,
      skipReasons: skipReasons,
      direction: input.direction,
    );
  }

  // -- managed calendar-owned rows --------------------------------------
  // All-day events (and, later, expanded repeat occurrences) own one
  // plan_events row per covered day. They live in the state's `managed`
  // / `calDeleted` maps — never in `pairs` — are never pushed and never
  // stamped; the calendar side is authoritative and Orbit edits are
  // overwritten on the next run. Send mode leaves them completely alone.
  final managed = <String, Map<String, int>>{
    for (final e in input.managed.entries) e.key: Map.of(e.value),
  };
  final calDeleted = Set<String>.of(input.calDeleted);

  if (input.direction != SyncDirection.send) {
    final windowStart = addDays(input.today, -7);
    final windowEnd = addDays(input.today, 90);

    // Desired rows per series key, derived from the calendar snapshot.
    final wants = <String, Map<String, _ManagedWant>>{};
    final instancesByEvent = <int, List<CalInstance>>{};
    for (final inst in input.instances) {
      instancesByEvent.putIfAbsent(inst.eventId, () => []).add(inst);
    }
    for (final cal in input.calendarEvents) {
      if (usedCalIds.contains(cal.id)) continue;
      if (cal.customAppPackage == kOrbitCalendarPackage) continue;
      if (cal.recurrenceId != null) continue;
      final recurring = cal.rrule != null && cal.rrule!.trim().isNotEmpty;
      if (!recurring && !cal.allDay) continue;
      if (recurring && _isSimpleWeeklyCal(cal)) continue;
      usedCalIds.add(cal.id);

      final skippedBefore = counts.skipped;
      var produced = false;
      void addAllDayWants(
        String sk,
        int beginUtcMs,
        int? endUtcMs,
        String name,
        String? location,
      ) {
        final days = allDayUtcDays(beginUtcMs, endUtcMs);
        if (days.isEmpty) {
          counts = skip(counts, kSkipUnmappable);
          return;
        }
        final entry = wants.putIfAbsent(sk, () => {});
        for (final day in days) {
          if (day.compareTo(windowStart) < 0 ||
              day.compareTo(windowEnd) > 0) {
            continue;
          }
          entry[day] = _ManagedWant(
            day: day,
            startMinute: 0,
            endMinute: 1440,
            name: name,
            location: location,
          );
          produced = true;
        }
      }

      if (!recurring) {
        // All-day single event: one Orbit row per covered UTC day.
        addAllDayWants(
          'a:${cal.id}',
          cal.dtstartUtcMs,
          cal.dtendUtcMs,
          cal.title,
          _emptyToNull(cal.location),
        );
      } else {
        // A repeat the engine cannot hold as a simple weekly item:
        // expand the provider-resolved instances into one-off rows.
        final prefix = 'i:${cal.id}@';
        for (final inst in instancesByEvent[cal.id] ?? const []) {
          final name = inst.title.trim().isEmpty ? cal.title : inst.title;
          final location = inst.location ?? cal.location;
          if (inst.allDay) {
            addAllDayWants(
              '$prefix${inst.beginUtcMs}',
              inst.beginUtcMs,
              inst.endUtcMs,
              name,
              _emptyToNull(location),
            );
            continue;
          }
          final want = _timedInstanceWant(inst, name, _emptyToNull(location));
          if (want == null) {
            counts = skip(
              counts,
              inst.endUtcMs == null || inst.endUtcMs! <= inst.beginUtcMs
                  ? kSkipUnmappable
                  : kSkipMidnight,
            );
            continue;
          }
          if (want.day.compareTo(windowStart) < 0 ||
              want.day.compareTo(windowEnd) > 0) {
            continue;
          }
          wants.putIfAbsent('$prefix${inst.beginUtcMs}', () => {})[
              '${inst.beginUtcMs}'] = want;
          produced = true;
        }
      }
      if (!produced && counts.skipped == skippedBefore) {
        counts = skip(counts, kSkipWindow);
      }
    }

    // Re-derive every managed series against the desired set.
    final eventById = {for (final e in input.events) e.id: e};
    final allSeries = <String>{...managed.keys, ...wants.keys};
    for (final sk in allSeries) {
      final wantsFor = wants[sk];
      final entry = managed.putIfAbsent(sk, () => {});
      if (wantsFor == null) {
        // The calendar event is gone — remove every tracked row.
        for (final id in entry.values) {
          if (eventById.containsKey(id)) {
            mutations.add(MutDeleteEventRow(id));
            counts = counts.copyWith(removed: counts.removed + 1);
          }
        }
        managed.remove(sk);
        calDeleted.removeWhere((t) => t.startsWith('$sk|'));
        continue;
      }
      for (final ok in entry.keys.toList()) {
        final want = wantsFor[ok];
        final id = entry[ok]!;
        if (want == null) {
          // The event no longer covers this day.
          entry.remove(ok);
          if (eventById.containsKey(id)) {
            mutations.add(MutDeleteEventRow(id));
            counts = counts.copyWith(removed: counts.removed + 1);
          }
          continue;
        }
        final row = eventById[id];
        if (row == null) {
          // The user deleted this day in Orbit — remember it so the
          // next sync does not re-import it.
          entry.remove(ok);
          calDeleted.add('$sk|$ok');
          continue;
        }
        if (row.name != want.name ||
            row.startMinute != want.startMinute ||
            row.endMinute != want.endMinute ||
            row.location != want.location) {
          mutations.add(
            MutUpdateEventRow(
              id: id,
              name: want.name,
              day: want.day,
              startMinute: want.startMinute,
              endMinute: want.endMinute,
              location: want.location,
              clearLocation: want.location == null,
            ),
          );
        }
      }
      for (final w in wantsFor.entries) {
        if (entry.containsKey(w.key)) continue;
        if (calDeleted.contains('$sk|${w.key}')) continue;
        mutations.add(
          MutCreateManagedEvent(
            seriesKey: sk,
            occKey: w.key,
            name: w.value.name,
            day: w.value.day,
            startMinute: w.value.startMinute,
            endMinute: w.value.endMinute,
            location: w.value.location,
          ),
        );
        counts = counts.copyWith(imported: counts.imported + 1);
      }
      if (entry.isEmpty) managed.remove(sk);
    }
  }

  // Orbit rows owned by the calendar must never be pushed back.
  final calendarOwnedIds = <int>{
    for (final m in managed.values) ...m.values,
  };

  // -- pass D: unpaired Orbit rows -> create -------------------------------
  // Fetch mode never creates calendar events, so unpaired Orbit rows
  // are left alone entirely.
  if (input.direction != SyncDirection.fetch) {
    // Rows with a pending archive/delete mutation are already handled —
    // pushing a create for them would resurrect what the pull removed.
    final mutatedKeys = <String>{};
    for (final m in mutations) {
      if (m is MutArchiveItem) {
        mutatedKeys.add('item:${m.id}');
      } else if (m is MutDeleteEventRow) {
        mutatedKeys.add('event:${m.id}');
      }
    }
    for (final item in input.items) {
      if (item.archived) continue;
      if (mutatedKeys.contains(item.orbitKey)) continue;
      if (pairs.containsKey(item.orbitKey) ||
          claimed.containsKey(item.orbitKey)) {
        continue;
      }
      final write = writeForItem(item, input.today);
      if (write == null) continue; // mask 0: nothing to show, nothing to sync
      pushes.add(PushCreate(orbitKey: item.orbitKey, write: write));
      pairs[item.orbitKey] = SyncPair(
        orbitKey: item.orbitKey,
        eventId: -1,
        os: osOfItem(item),
        cs: calSnapshot(mappingFromItem(item)),
      );
      counts = counts.copyWith(sent: counts.sent + 1);
    }
    for (final evt in input.events) {
      if (mutatedKeys.contains(evt.orbitKey)) continue;
      if (calendarOwnedIds.contains(evt.id)) continue;
      if (pairs.containsKey(evt.orbitKey) ||
          claimed.containsKey(evt.orbitKey)) {
        continue;
      }
      pushes.add(
        PushCreate(orbitKey: evt.orbitKey, write: writeForEvent(evt)),
      );
      pairs[evt.orbitKey] = SyncPair(
        orbitKey: evt.orbitKey,
        eventId: -1,
        os: osOfEvent(evt),
        cs: calSnapshot(mappingFromEvent(evt)),
      );
      counts = counts.copyWith(sent: counts.sent + 1);
    }
  }

  // -- pass E: unclaimed calendar events -> import --------------------------
  // Send mode never imports: foreign calendar events are ignored
  // entirely (not even counted as skipped — the mode does not look at
  // the calendar->Orbit direction).
  if (input.direction != SyncDirection.send) {
    final windowStart = addDays(input.today, -7);
    final windowEnd = addDays(input.today, 90);
    for (final cal in input.calendarEvents) {
      if (usedCalIds.contains(cal.id)) continue;
      if (cal.customAppPackage == kOrbitCalendarPackage) continue;
      final mapping = mapCalEvent(cal);
      if (mapping == null) {
        counts = skip(counts, calSkipReason(cal) ?? kSkipUnmappable);
        continue;
      }
      if (mapping.weekly) {
        final inWindow = seriesHasOccurrenceInWindow(
          anchorDay: mapping.anchorDay!,
          weekdayMask: mapping.weekdayMask!,
          validUntil: mapping.validUntil,
          windowStart: windowStart,
          windowEnd: windowEnd,
        );
        if (!inWindow) {
          counts = skip(counts, kSkipWindow);
          continue;
        }
        mutations.add(
          MutCreateItem(
            name: mapping.name,
            weekdayMask: mapping.weekdayMask!,
            startMinute: mapping.startMinute,
            endMinute: mapping.endMinute,
            location: mapping.location,
            validUntil: mapping.validUntil,
            calendarEventId: cal.id,
            importOs: orbitItemSnapshot(
              name: mapping.name,
              weekdayMask: mapping.weekdayMask!,
              startMinute: mapping.startMinute,
              endMinute: mapping.endMinute,
              location: mapping.location,
              validFrom: null,
              validUntil: mapping.validUntil,
            ),
            importCs: calSnapshot(mapping),
          ),
        );
        counts = counts.copyWith(imported: counts.imported + 1);
      } else {
        if (mapping.day!.compareTo(windowStart) < 0 ||
            mapping.day!.compareTo(windowEnd) > 0) {
          counts = skip(counts, kSkipWindow);
          continue;
        }
        mutations.add(
          MutCreateEventRow(
            name: mapping.name,
            day: mapping.day!,
            startMinute: mapping.startMinute,
            endMinute: mapping.endMinute,
            location: mapping.location,
            calendarEventId: cal.id,
            importOs: orbitEventSnapshot(
              name: mapping.name,
              day: mapping.day!,
              startMinute: mapping.startMinute,
              endMinute: mapping.endMinute,
              location: mapping.location,
            ),
            importCs: calSnapshot(mapping),
          ),
        );
        counts = counts.copyWith(imported: counts.imported + 1);
      }
    }
  }

  return SyncOutcome(
    mutations: mutations,
    pushes: pushes,
    pairs: pairs,
    counts: counts.copyWith(skipReasons: skipReasons),
    managed: managed,
    calDeleted: calDeleted,
  );
}

/// Diffs one paired row against its calendar event and records the
/// resulting mutations/pushes/pair updates. Returns the updated counts.
SyncCounts _processPair({
  required String key,
  required OrbitPlanItem? item,
  required OrbitPlanEvent? evt,
  required CalEvent cal,
  required SyncPair pair,
  required String today,
  required Map<String, SyncPair> pairs,
  required List<OrbitMutation> mutations,
  required List<PushOp> pushes,
  required Map<String, int> skipReasons,
  required SyncDirection direction,
  SyncCounts counts = const SyncCounts(),
}) {
  if (direction == SyncDirection.fetch && !pair.imported) {
    // Orbit-owned pair: fetch mode applies calendar changes only to
    // rows that came from the calendar, and never pushes — frozen.
    return counts;
  }

  if (item != null && item.archived) {
    if (direction == SyncDirection.fetch) {
      // The event cannot be deleted in fetch mode; keep the pair so it
      // is not re-imported as a foreign event.
      return counts;
    }
    // Archived in Orbit -> the event goes away (spec PART 2).
    pushes.add(PushDelete(orbitKey: key, eventId: pair.eventId));
    pairs.remove(key);
    return counts.copyWith(sent: counts.sent + 1);
  }

  if (item != null && item.weekdayMask == 0) {
    if (direction == SyncDirection.fetch) return counts;
    pushes.add(PushDelete(orbitKey: key, eventId: pair.eventId));
    pairs.remove(key);
    return counts.copyWith(sent: counts.sent + 1);
  }

  final osNew = item != null
      ? orbitItemSnapshot(
          name: item.name,
          weekdayMask: item.weekdayMask,
          startMinute: item.startMinute,
          endMinute: item.endMinute,
          location: item.location,
          validFrom: item.validFrom,
          validUntil: item.validUntil,
        )
      : orbitEventSnapshot(
          name: evt!.name,
          day: evt.day,
          startMinute: evt.startMinute,
          endMinute: evt.endMinute,
          location: evt.location,
        );

  final mapping = mapCalEvent(cal);
  if (mapping == null) {
    // Calendar side can no longer be represented — store '!' once so
    // the skip is counted a single time, then stay quiet until the
    // event becomes mappable again.
    if (pair.cs != '!') {
      pairs[key] = pair.copyWith(os: osNew, cs: '!');
      final reason = calSkipReason(cal) ?? kSkipUnmappable;
      skipReasons[reason] = (skipReasons[reason] ?? 0) + 1;
      return counts.copyWith(skipped: counts.skipped + 1);
    }
    return counts;
  }

  final csNew = calSnapshot(mapping);
  final osChanged = pair.os != osNew;
  final csChanged = pair.cs != csNew;

  if (!osChanged && !csChanged) return counts;

  final shapeMatches = item != null
      ? mapping.weekly
      : !mapping.weekly;

  if (!osChanged && csChanged && shapeMatches) {
    if (direction == SyncDirection.send) {
      // Send mode ignores calendar edits: adopt the calendar snapshot
      // so the pair stays quiet until the Orbit side changes again.
      pairs[key] = pair.copyWith(os: osNew, cs: csNew);
      return counts;
    }
    // Only the calendar side moved -> pull into Orbit. Kind, note and
    // validFrom are never touched by a pull.
    if (item != null) {
      mutations.add(
        MutUpdateItem(
          id: item.id,
          name: mapping.name,
          weekdayMask: mapping.weekdayMask,
          startMinute: mapping.startMinute,
          endMinute: mapping.endMinute,
          location: mapping.location,
          clearLocation: mapping.location == null,
          validUntil: mapping.validUntil,
          clearValidUntil: mapping.validUntil == null,
        ),
      );
      pairs[key] = pair.copyWith(
        os: orbitItemSnapshot(
          name: mapping.name,
          weekdayMask: mapping.weekdayMask!,
          startMinute: mapping.startMinute,
          endMinute: mapping.endMinute,
          location: mapping.location,
          validFrom: item.validFrom,
          validUntil: mapping.validUntil,
        ),
        cs: csNew,
      );
    } else {
      mutations.add(
        MutUpdateEventRow(
          id: evt!.id,
          name: mapping.name,
          day: mapping.day,
          startMinute: mapping.startMinute,
          endMinute: mapping.endMinute,
          location: mapping.location,
          clearLocation: mapping.location == null,
        ),
      );
      pairs[key] = pair.copyWith(
        os: orbitEventSnapshot(
          name: mapping.name,
          day: mapping.day!,
          startMinute: mapping.startMinute,
          endMinute: mapping.endMinute,
          location: mapping.location,
        ),
        cs: csNew,
      );
    }
    return counts;
  }

  if (direction == SyncDirection.fetch) {
    // Orbit side changed but fetch mode never pushes: leave the pair
    // untouched so the diff (and a later both/send run) still sees it.
    return counts;
  }

  // Orbit side changed (with or without a calendar change) -> Orbit
  // wins; a both-sides change is a counted conflict. Shape mismatches
  // (series <-> single) also land here: the calendar is recreated.
  final conflict = osChanged && csChanged;
  final csWrite = item != null
      ? calSnapshot(mappingFromItem(item))
      : calSnapshot(mappingFromEvent(evt!));

  if (item != null) {
    final write = writeForItem(item, today);
    if (write == null) {
      pushes.add(PushDelete(orbitKey: key, eventId: pair.eventId));
      pairs.remove(key);
    } else {
      final anchor = seriesAnchorDay(item, today);
      final needsReplace =
          !mapping.weekly ||
          mapping.weekdayMask != item.weekdayMask ||
          mapping.startMinute != item.startMinute ||
          mapping.anchorDay != anchor;
      if (needsReplace) {
        pushes.add(
          PushReplace(
            orbitKey: key,
            oldEventId: pair.eventId,
            write: write,
          ),
        );
      } else {
        pushes.add(
          PushUpdate(orbitKey: key, eventId: pair.eventId, write: write),
        );
      }
      pairs[key] = pair.copyWith(os: osNew, cs: csWrite);
    }
  } else {
    if (mapping.weekly) {
      // Calendar holds a series where Orbit has a single -> recreate.
      pushes.add(
        PushReplace(
          orbitKey: key,
          oldEventId: pair.eventId,
          write: writeForEvent(evt!),
        ),
      );
    } else {
      pushes.add(
        PushUpdate(
          orbitKey: key,
          eventId: pair.eventId,
          write: writeForEvent(evt!),
        ),
      );
    }
    pairs[key] = pair.copyWith(os: osNew, cs: csWrite);
  }

  return counts.copyWith(
    sent: counts.sent + 1,
    conflicts: conflict ? counts.conflicts + 1 : counts.conflicts,
  );
}
