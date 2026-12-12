/// Plain-data view of one finished (or running) focus session, plus the
/// shared minutes formatter. Kept free of drift/Flutter imports so the
/// Insights engine and Coach context can use it without pulling in the
/// database layer.
library;

import '../../../core/time/kathmandu_day.dart';

/// The fields of a `focus_sessions` row the stats and Coach code need.
class FocusSessionInfo {
  const FocusSessionInfo({
    required this.startedAtMs,
    this.endedAtMs,
    this.habitId,
  });

  /// UTC milliseconds when the block started.
  final int startedAtMs;

  /// UTC milliseconds when the block ended; null while still running.
  final int? endedAtMs;

  /// The habit the session was linked to, if any.
  final int? habitId;
}

/// `45` -> `45m`, `250` -> `4h 10m`, `60` -> `1h`. The one formatter every
/// Focus surface (stats screen, Coach card, coach context) shares.
String formatFocusMinutes(int minutes) {
  if (minutes < 60) return '${minutes}m';
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  return rest == 0 ? '${hours}h' : '${hours}h ${rest}m';
}

/// The Kathmandu day key a session's minutes count toward — the day
/// containing `startedAt`, same attribution as the stats engine.
String focusSessionDayKey(FocusSessionInfo session) =>
    KathmanduDay.dayKey(
      DateTime.fromMillisecondsSinceEpoch(session.startedAtMs),
    );

/// Focused minutes inside the inclusive 'YYYY-MM-DD' range
/// [fromDay]..[toDay]. Only finished sessions count.
int focusMinutesInRange(
  List<FocusSessionInfo> sessions,
  String fromDay,
  String toDay,
) {
  var totalMs = 0;
  for (final s in sessions) {
    if (s.endedAtMs == null) continue;
    final day = focusSessionDayKey(s);
    if (day.compareTo(fromDay) >= 0 && day.compareTo(toDay) <= 0) {
      totalMs += s.endedAtMs! - s.startedAtMs;
    }
  }
  return totalMs ~/ 60000;
}

/// Focused minutes per habit id inside [fromDay]..[toDay] (habitId null
/// rows — free sessions — are skipped).
Map<int, int> focusMinutesByHabitInRange(
  List<FocusSessionInfo> sessions,
  String fromDay,
  String toDay,
) {
  final msByHabit = <int, int>{};
  for (final s in sessions) {
    if (s.habitId == null || s.endedAtMs == null) continue;
    final day = focusSessionDayKey(s);
    if (day.compareTo(fromDay) >= 0 && day.compareTo(toDay) <= 0) {
      msByHabit[s.habitId!] =
          (msByHabit[s.habitId!] ?? 0) + (s.endedAtMs! - s.startedAtMs);
    }
  }
  return {
    for (final e in msByHabit.entries) e.key: e.value ~/ 60000,
  };
}
