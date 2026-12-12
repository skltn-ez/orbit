/// Pure-Dart Plan engine — turns weekly items and one-off events into
/// dated occurrences, finds the next thing today, and flags overlaps.
///
/// No Flutter imports, no drift/DB imports, no `DateTime.now()`: "today"
/// is always a 'YYYY-MM-DD' day key supplied by the caller, and a time of
/// day is integer minutes since midnight in Asia/Kathmandu (0 … 1440).
/// Day-key math is reused from the habits engine, never re-written here.
/// See docs/phase5/SPEC.md.
library;

import '../../../core/time/week_start.dart' show startOfWeekKey;
import '../../habits/engine/habit_engine.dart' show addDays, weekdayOf;

/// The kinds a plan entry can be. `classSession`/`training` render in the
/// design's `train` blue; `other`/`exam` are quieter.
enum PlanKind { classSession, training, other, exam }

/// Where an occurrence came from — a weekly row or a one-off row.
enum PlanSource { weekly, oneOff }

/// Maps a stored kind string ('class' | 'training' | 'other' | 'exam')
/// onto [PlanKind]. Unknown values fall back to [PlanKind.other] so a
/// future kind added by a migration can never crash an installed app.
PlanKind planKindFromString(String value) => switch (value) {
  'class' => PlanKind.classSession,
  'training' => PlanKind.training,
  'exam' => PlanKind.exam,
  _ => PlanKind.other,
};

/// Snapshot of a `plan_items` row (weekly recurring entry).
class PlanItemInfo {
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

  final int id;
  final String name;

  /// Stored kind string — see [planKindFromString].
  final String kind;

  /// Weekday bitmask: Mon=1, Tue=2, Wed=4, Thu=8, Fri=16, Sat=32, Sun=64.
  final int weekdayMask;

  /// Minutes since midnight, Kathmandu. Half-open block
  /// `[startMinute, endMinute)`.
  final int startMinute;
  final int endMinute;

  final String? location;
  final String? note;

  /// Optional inclusive 'YYYY-MM-DD' window (e.g. a semester). Null = no
  /// bound on that side.
  final String? validFrom;
  final String? validUntil;

  /// UTC ms when archived (null = active). Archived items never produce
  /// occurrences; past ones keep their name in history.
  final int? archivedAtMs;

  final int sortOrder;

  PlanKind get planKind => planKindFromString(kind);
}

/// Snapshot of a `plan_events` row (one-off entry).
class PlanEventInfo {
  const PlanEventInfo({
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

  /// Stored kind string ('class' | 'training' | 'other' | 'exam').
  final String kind;

  /// 'YYYY-MM-DD' Kathmandu day key.
  final String day;

  final int startMinute;
  final int endMinute;

  final String? location;
  final String? note;

  PlanKind get planKind => planKindFromString(kind);
}

/// One entry on one concrete date — the unit the UI renders.
class PlanOccurrence {
  const PlanOccurrence({
    required this.day,
    required this.source,
    required this.sourceId,
    required this.name,
    required this.kind,
    required this.startMinute,
    required this.endMinute,
    this.location,
    this.note,
  });

  final String day;
  final PlanSource source;
  final int sourceId;
  final String name;
  final PlanKind kind;
  final int startMinute;
  final int endMinute;
  final String? location;
  final String? note;

  /// Length in minutes (always > 0 for well-formed rows).
  int get durationMinutes => endMinute - startMinute;

  @override
  String toString() =>
      'PlanOccurrence($day ${formatMinutes(startMinute)}-'
      '${formatMinutes(endMinute)} $name)';
}

/// Two occurrences on the same day whose half-open blocks intersect.
class PlanConflict {
  const PlanConflict(this.a, this.b);

  final PlanOccurrence a;
  final PlanOccurrence b;

  @override
  String toString() => 'PlanConflict($a, $b)';
}

// ---------------------------------------------------------------------------
// Day helpers (only what the habits/fuel helpers don't already give us)
// ---------------------------------------------------------------------------

/// The seven day keys of the week containing [dayKey], starting on the
/// Week starts day ([firstWeekday], Mon=1 by default).
List<String> weekDayKeys(String dayKey, {int firstWeekday = 1}) {
  final start = startOfWeekKey(dayKey, firstWeekday);
  return [for (var i = 0; i < 7; i++) addDays(start, i)];
}

/// "9:05" -> "09:05"; 1440 -> "24:00".
String formatMinutes(int minutes) {
  final h = minutes ~/ 60;
  final m = minutes % 60;
  return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
}

/// Minutes since midnight for a wall-clock hour/minute (no date math).
int minutesOfDayOf(int hour, int minute) => hour * 60 + minute;

// ---------------------------------------------------------------------------
// Public API
// ---------------------------------------------------------------------------

/// Does [item] run on [day]?
///
/// Requires the weekday bit, the optional inclusive [PlanItemInfo.validFrom]
/// / [PlanItemInfo.validUntil] window, and a non-archived row. Day keys are
/// zero-padded 'YYYY-MM-DD', so plain string comparison is chronological.
bool planItemActiveOn(PlanItemInfo item, String day) {
  if (item.archivedAtMs != null) return false;
  final bit = 1 << (weekdayOf(day) - 1);
  if (item.weekdayMask & bit == 0) return false;
  final from = item.validFrom;
  if (from != null && day.compareTo(from) < 0) return false;
  final until = item.validUntil;
  if (until != null && day.compareTo(until) > 0) return false;
  return true;
}

/// Every occurrence on [day], sorted by start time, then longer first,
/// then name, then source id.
List<PlanOccurrence> occurrencesForDay(
  List<PlanItemInfo> items,
  List<PlanEventInfo> events,
  String day,
) {
  final result = <PlanOccurrence>[
    for (final item in items)
      if (planItemActiveOn(item, day))
        PlanOccurrence(
          day: day,
          source: PlanSource.weekly,
          sourceId: item.id,
          name: item.name,
          kind: item.planKind,
          startMinute: item.startMinute,
          endMinute: item.endMinute,
          location: item.location,
          note: item.note,
        ),
    for (final event in events)
      if (event.day == day)
        PlanOccurrence(
          day: day,
          source: PlanSource.oneOff,
          sourceId: event.id,
          name: event.name,
          kind: event.planKind,
          startMinute: event.startMinute,
          endMinute: event.endMinute,
          location: event.location,
          note: event.note,
        ),
  ];
  result.sort(compareOccurrences);
  return result;
}

/// The seven day occurrences for the week containing [dayInWeek],
/// flattened in Week starts day order.
List<PlanOccurrence> occurrencesForWeek(
  List<PlanItemInfo> items,
  List<PlanEventInfo> events,
  String dayInWeek, {
  int firstWeekday = 1,
}) {
  return [
    for (final day in weekDayKeys(dayInWeek, firstWeekday: firstWeekday))
      ...occurrencesForDay(items, events, day),
  ];
}

/// The first occurrence of [day] that starts strictly after [minuteOfDay],
/// or null when the day is over. Never looks at another day.
PlanOccurrence? nextUp(
  List<PlanItemInfo> items,
  List<PlanEventInfo> events,
  String day,
  int minuteOfDay,
) {
  final today = occurrencesForDay(items, events, day);
  for (final occurrence in today) {
    if (occurrence.startMinute > minuteOfDay) return occurrence;
  }
  return null;
}

/// True for a full-day block (00:00–24:00). These render as a compact
/// strip, never as a timeline block, and never count as "next up" or
/// conflicts.
bool isPlanAllDay(PlanOccurrence occurrence) =>
    occurrence.startMinute == 0 && occurrence.endMinute == 1440;

/// All overlapping pairs among [occurrences] (same day by construction of
/// [occurrencesForDay]). Blocks compare half-open: 10:00-11:00 and
/// 11:00-12:00 do NOT conflict. Full-day strips never conflict — they
/// would overlap everything.
List<PlanConflict> planConflicts(List<PlanOccurrence> occurrences) {
  final sorted = [
    for (final o in occurrences)
      if (!isPlanAllDay(o)) o,
  ]..sort(compareOccurrences);
  final conflicts = <PlanConflict>[];
  for (var i = 0; i < sorted.length; i++) {
    for (var j = i + 1; j < sorted.length; j++) {
      final a = sorted[i];
      final b = sorted[j];
      if (a.day != b.day) continue;
      if (a.startMinute < b.endMinute && b.startMinute < a.endMinute) {
        conflicts.add(PlanConflict(a, b));
      }
    }
  }
  return conflicts;
}

/// Canonical occurrence order: start, then longer first, then name, then
/// the source id so the order is stable for identical rows.
int compareOccurrences(PlanOccurrence a, PlanOccurrence b) {
  final byStart = a.startMinute.compareTo(b.startMinute);
  if (byStart != 0) return byStart;
  final byEnd = b.endMinute.compareTo(a.endMinute);
  if (byEnd != 0) return byEnd;
  final byName = a.name.compareTo(b.name);
  if (byName != 0) return byName;
  final bySource = a.source.index.compareTo(b.source.index);
  if (bySource != 0) return bySource;
  return a.sourceId.compareTo(b.sourceId);
}
