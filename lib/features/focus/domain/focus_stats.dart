import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/time/kathmandu_day.dart';
import 'package:orbit/core/time/week_start.dart';

/// One bar in a Week/Month/Year focus chart.
///
/// [key] is the stable identifier the UI labels from: a 'YYYY-MM-DD' day key
/// for week bars, 'W1'..'Wn' for month bars and a 'YYYY-MM' month key for
/// year bars. [isCurrent] marks the bar containing today (for highlighting).
class FocusBar {
  final String key;
  final int minutes;
  final bool isCurrent;

  const FocusBar({
    required this.key,
    required this.minutes,
    required this.isCurrent,
  });
}

/// The numbers behind the Focus stats tiles and streak row.
class FocusTotals {
  final int todayMinutes;
  final int weekMinutes;
  final int monthMinutes;
  final int totalMinutes;
  final int sessionsThisWeek;
  final double averageSessionMinutes;
  final int streakDays;

  const FocusTotals({
    required this.todayMinutes,
    required this.weekMinutes,
    required this.monthMinutes,
    required this.totalMinutes,
    required this.sessionsThisWeek,
    required this.averageSessionMinutes,
    required this.streakDays,
  });
}

/// Everything the Focus stats screen needs, computed in one pass.
class FocusStatsSnapshot {
  final FocusTotals totals;
  final List<FocusBar> weekBars;
  final List<FocusBar> monthBars;
  final List<FocusBar> yearBars;
  final Map<int, int> minutesByHabit;
  final List<int> heatmapLevels;

  /// Focused minutes in the 7 days before the current week (Week delta).
  final int previousWeekMinutes;

  /// Focused minutes in the calendar month before the current one
  /// (Month delta).
  final int previousMonthMinutes;

  /// 'YYYY-MM' of the earliest finished session, or null when there is
  /// none (Year "since you started" line).
  final String? firstSessionMonth;

  const FocusStatsSnapshot({
    required this.totals,
    required this.weekBars,
    required this.monthBars,
    required this.yearBars,
    required this.minutesByHabit,
    required this.heatmapLevels,
    required this.previousWeekMinutes,
    required this.previousMonthMinutes,
    required this.firstSessionMonth,
  });
}

/// Pure focus statistics over finished `focus_sessions` rows.
///
/// Every "day" is a Kathmandu 'YYYY-MM-DD' key and a session's minutes are
/// attributed to the day containing its `startedAt` — the same day the
/// Done-by-Focus habit tick sums. Only rows with `endedAt != null` count;
/// `endedAt - startedAt` is the focused time by construction.
abstract final class FocusStatsEngine {
  /// A day counts toward the streak once it has at least one focused minute.
  static const streakMinMs = 60 * 1000;

  /// Heatmap intensity thresholds in focused minutes for levels 1-4
  /// (level 0 is a day with no focus): <30, <60, <120, >=120.
  static const heatmapThresholds = [30, 60, 120];

  static String _dayKeyOf(FocusSession s) =>
      KathmanduDay.dayKey(DateTime.fromMillisecondsSinceEpoch(s.startedAt));

  static String _addDays(String dayKey, int n) {
    final d = KathmanduDay.fromDayKey(dayKey)!;
    final shifted = DateTime(d.year, d.month, d.day + n);
    final m = shifted.month.toString().padLeft(2, '0');
    final day = shifted.day.toString().padLeft(2, '0');
    return '${shifted.year}-$m-$day';
  }

  /// Focused milliseconds per Kathmandu day key (only finished sessions).
  static Map<String, int> _msByDay(List<FocusSession> sessions) {
    final map = <String, int>{};
    for (final s in sessions) {
      if (s.endedAt == null) continue;
      final key = _dayKeyOf(s);
      map[key] = (map[key] ?? 0) + (s.endedAt! - s.startedAt);
    }
    return map;
  }

  /// Focused minutes per Kathmandu day key.
  static Map<String, int> minutesByDayKey(List<FocusSession> sessions) {
    final ms = _msByDay(sessions);
    return {for (final e in ms.entries) e.key: e.value ~/ 60000};
  }

  /// Total focused minutes across all finished sessions.
  static int totalMinutes(List<FocusSession> sessions) {
    var ms = 0;
    for (final s in sessions) {
      if (s.endedAt != null) ms += s.endedAt! - s.startedAt;
    }
    return ms ~/ 60000;
  }

  /// Focused minutes on one Kathmandu day.
  static int minutesOnDay(List<FocusSession> sessions, String dayKey) {
    var ms = 0;
    for (final s in sessions) {
      if (s.endedAt != null && _dayKeyOf(s) == dayKey) {
        ms += s.endedAt! - s.startedAt;
      }
    }
    return ms ~/ 60000;
  }

  /// Focused minutes inside the week containing [todayKey]. [firstWeekday]
  /// is a `DateTime.weekday` value (Mon=1 … Sun=7) — pass
  /// `weekStartWeekdayProvider`'s value so the user's "Week starts" choice
  /// is honoured.
  static int minutesInWeek(
    List<FocusSession> sessions,
    String todayKey,
    int firstWeekday,
  ) {
    final start = startOfWeekKey(todayKey, firstWeekday);
    var total = 0;
    for (var i = 0; i < 7; i++) {
      total += minutesOnDay(sessions, _addDays(start, i));
    }
    return total;
  }

  /// Focused minutes on every day in the inclusive 'YYYY-MM-DD' range
  /// [fromDay]..[toDay]. Only finished sessions count.
  static int minutesInDayRange(
    List<FocusSession> sessions,
    String fromDay,
    String toDay,
  ) {
    var totalMs = 0;
    for (final s in sessions) {
      if (s.endedAt == null) continue;
      final day = _dayKeyOf(s);
      if (day.compareTo(fromDay) >= 0 && day.compareTo(toDay) <= 0) {
        totalMs += s.endedAt! - s.startedAt;
      }
    }
    return totalMs ~/ 60000;
  }

  /// Focused minutes inside the calendar month containing [todayKey].
  static int minutesInMonth(List<FocusSession> sessions, String todayKey) =>
      _minutesInMonthKey(sessions, todayKey.substring(0, 7));

  /// Finished sessions whose startedAt falls inside the current week.
  static int sessionsInWeek(
    List<FocusSession> sessions,
    String todayKey,
    int firstWeekday,
  ) {
    final start = startOfWeekKey(todayKey, firstWeekday);
    final end = _addDays(start, 7);
    var count = 0;
    for (final s in sessions) {
      if (s.endedAt == null) continue;
      final day = _dayKeyOf(s);
      if (day.compareTo(start) >= 0 && day.compareTo(end) < 0) count++;
    }
    return count;
  }

  /// Mean focused minutes per finished session (0 when there are none).
  static double averageSessionMinutes(List<FocusSession> sessions) {
    var ms = 0;
    var count = 0;
    for (final s in sessions) {
      if (s.endedAt == null) continue;
      ms += s.endedAt! - s.startedAt;
      count++;
    }
    if (count == 0) return 0;
    return ms / 60000 / count;
  }

  /// Consecutive days with at least [streakMinMs] of focus, counted back
  /// from today — or from yesterday when today has no focus yet.
  static int streakDays(List<FocusSession> sessions, String todayKey) {
    final byDayMs = _msByDay(sessions);
    bool hasFocus(String dayKey) =>
        (byDayMs[dayKey] ?? 0) >= streakMinMs;

    var day = todayKey;
    if (!hasFocus(day)) day = _addDays(day, -1);

    var streak = 0;
    while (hasFocus(day)) {
      streak++;
      day = _addDays(day, -1);
    }
    return streak;
  }

  /// The seven bars of the week containing [todayKey], in the user's
  /// "Week starts" order ([firstWeekday], Mon=1 … Sun=7). [FocusBar.key] is
  /// the bar's day key so the UI can label weekdays itself.
  static List<FocusBar> weekBars(
    List<FocusSession> sessions,
    String todayKey,
    int firstWeekday,
  ) {
    final start = startOfWeekKey(todayKey, firstWeekday);
    return [
      for (var i = 0; i < 7; i++)
        FocusBar(
          key: _addDays(start, i),
          minutes: minutesOnDay(sessions, _addDays(start, i)),
          isCurrent: _addDays(start, i) == todayKey,
        ),
    ];
  }

  /// Calendar-week (Monday-start) bars covering the month containing
  /// [todayKey]: 'W1'..'Wn', each summing only the days that fall inside the
  /// month, so the bars add up to [minutesInMonth].
  static List<FocusBar> monthBars(List<FocusSession> sessions, String todayKey) {
    final month = todayKey.substring(0, 7); // 'YYYY-MM'
    final year = int.parse(month.substring(0, 4));
    final monthNum = int.parse(month.substring(5, 7));
    final first = '$month-01';
    final lastDay = DateTime(year, monthNum + 1, 0).day;
    final last = '$month-${lastDay.toString().padLeft(2, '0')}';

    final bars = <FocusBar>[];
    var weekStart = startOfWeekKey(first, DateTime.monday);
    var index = 1;
    while (weekStart.compareTo(last) <= 0) {
      final weekEnd = _addDays(weekStart, 6);
      // Clip the week to the month so adjacent-month days are excluded.
      final from = weekStart.compareTo(first) > 0 ? weekStart : first;
      final to = weekEnd.compareTo(last) < 0 ? weekEnd : last;
      var minutes = 0;
      var day = from;
      while (day.compareTo(to) <= 0) {
        minutes += minutesOnDay(sessions, day);
        day = _addDays(day, 1);
      }
      bars.add(
        FocusBar(
          key: 'W$index',
          minutes: minutes,
          isCurrent:
              todayKey.compareTo(from) >= 0 && todayKey.compareTo(to) <= 0,
        ),
      );
      weekStart = _addDays(weekStart, 7);
      index++;
    }
    return bars;
  }

  /// The twelve months of [todayKey]'s year, oldest first. [FocusBar.key]
  /// is the 'YYYY-MM' month key.
  static List<FocusBar> yearBars(List<FocusSession> sessions, String todayKey) {
    final year = todayKey.substring(0, 4);
    final currentMonth = todayKey.substring(0, 7);
    return [
      for (var m = 1; m <= 12; m++)
        FocusBar(
          key: '$year-${m.toString().padLeft(2, '0')}',
          minutes: _minutesInMonthKey(sessions, '$year-${m.toString().padLeft(2, '0')}'),
          isCurrent: '$year-${m.toString().padLeft(2, '0')}' == currentMonth,
        ),
    ];
  }

  static int _minutesInMonthKey(List<FocusSession> sessions, String monthKey) {
    var ms = 0;
    for (final s in sessions) {
      if (s.endedAt == null) continue;
      if (_dayKeyOf(s).substring(0, 7) == monthKey) {
        ms += s.endedAt! - s.startedAt;
      }
    }
    return ms ~/ 60000;
  }

  /// Focused minutes per habit id (habitId null rows are skipped).
  static Map<int, int> minutesByHabit(List<FocusSession> sessions) {
    final map = <int, int>{};
    for (final s in sessions) {
      if (s.habitId == null || s.endedAt == null) continue;
      final minutes = (s.endedAt! - s.startedAt) ~/ 60000;
      map[s.habitId!] = (map[s.habitId!] ?? 0) + minutes;
    }
    return map;
  }

  /// 90 daily intensity levels, oldest first, ending on [todayKey].
  /// Level 0 = no focus; 1-4 follow [heatmapThresholds].
  static List<int> heatmapLevels(List<FocusSession> sessions, String todayKey) {
    final byDay = minutesByDayKey(sessions);
    return [
      for (var i = 89; i >= 0; i--)
        _level(byDay[_addDays(todayKey, -i)] ?? 0),
    ];
  }

  static int _level(int minutes) {
    if (minutes <= 0) return 0;
    for (var i = 0; i < heatmapThresholds.length; i++) {
      if (minutes < heatmapThresholds[i]) return i + 1;
    }
    return heatmapThresholds.length + 1;
  }

  /// Tile numbers + streak in one call.
  static FocusTotals totals(
    List<FocusSession> sessions,
    String todayKey,
    int firstWeekday,
  ) {
    return FocusTotals(
      todayMinutes: minutesOnDay(sessions, todayKey),
      weekMinutes: minutesInWeek(sessions, todayKey, firstWeekday),
      monthMinutes: minutesInMonth(sessions, todayKey),
      totalMinutes: totalMinutes(sessions),
      sessionsThisWeek: sessionsInWeek(sessions, todayKey, firstWeekday),
      averageSessionMinutes: averageSessionMinutes(sessions),
      streakDays: streakDays(sessions, todayKey),
    );
  }

  /// One-shot computation for the stats screen.
  static FocusStatsSnapshot snapshot(
    List<FocusSession> sessions, {
    required String todayKey,
    required int firstWeekday,
  }) {
    final weekStart = startOfWeekKey(todayKey, firstWeekday);
    final (prevMonthFrom, prevMonthTo) = _previousMonthRange(todayKey);

    String? firstMonth;
    var earliest = 1 << 62;
    for (final s in sessions) {
      if (s.endedAt == null) continue;
      if (s.startedAt < earliest) earliest = s.startedAt;
    }
    if (earliest != 1 << 62) {
      firstMonth = KathmanduDay.monthKey(
        DateTime.fromMillisecondsSinceEpoch(earliest),
      );
    }

    return FocusStatsSnapshot(
      totals: totals(sessions, todayKey, firstWeekday),
      weekBars: weekBars(sessions, todayKey, firstWeekday),
      monthBars: monthBars(sessions, todayKey),
      yearBars: yearBars(sessions, todayKey),
      minutesByHabit: minutesByHabit(sessions),
      heatmapLevels: heatmapLevels(sessions, todayKey),
      previousWeekMinutes: minutesInDayRange(
        sessions,
        _addDays(weekStart, -7),
        _addDays(weekStart, -1),
      ),
      previousMonthMinutes: minutesInDayRange(
        sessions,
        prevMonthFrom,
        prevMonthTo,
      ),
      firstSessionMonth: firstMonth,
    );
  }

  /// The first and last 'YYYY-MM-DD' keys of the calendar month before the
  /// one containing [todayKey].
  static (String, String) _previousMonthRange(String todayKey) {
    final month = todayKey.substring(0, 7); // 'YYYY-MM'
    final year = int.parse(month.substring(0, 4));
    final monthNum = int.parse(month.substring(5, 7));
    // DateTime normalises month 0 to December of the previous year.
    final prev = DateTime(year, monthNum - 1);
    final lastDay = DateTime(prev.year, prev.month + 1, 0).day;
    String key(int y, int m, int d) =>
        '$y-${m.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';
    return (
      key(prev.year, prev.month, 1),
      key(prev.year, prev.month, lastDay),
    );
  }
}
