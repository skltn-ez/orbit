import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/time/kathmandu_day.dart';

class FocusDayTotal {
  final String day;
  final int minutes;

  FocusDayTotal({required this.day, required this.minutes});
}

class FocusStatsEngine {
  static int getTotalMinutes(List<FocusSession> sessions) {
    return sessions.fold(0, (sum, s) {
      if (s.endedAt == null) return sum;
      return sum + ((s.endedAt! - s.startedAt) ~/ (60 * 1000));
    });
  }

  static int getStreakDays(List<FocusSession> sessions, DateTime today) {
    final daysWithFocus = <String>{};
    for (final s in sessions) {
      if (s.endedAt != null && (s.endedAt! - s.startedAt) >= 60 * 1000) {
        daysWithFocus.add(KathmanduDay.dayKey(DateTime.fromMillisecondsSinceEpoch(s.startedAt)));
      }
    }

    var streak = 0;
    var current = today;

    while (true) {
      final key = KathmanduDay.dayKey(current);
      if (daysWithFocus.contains(key)) {
        streak++;
        current = current.subtract(const Duration(days: 1));
      } else {
        // If today has no focus, we might still have a streak from yesterday
        if (streak == 0 && current == today) {
          current = current.subtract(const Duration(days: 1));
          final prevKey = KathmanduDay.dayKey(current);
          if (daysWithFocus.contains(prevKey)) {
            streak++;
            current = current.subtract(const Duration(days: 1));
            continue;
          }
        }
        break;
      }
    }
    return streak;
  }

  static Map<int, int> getMinutesByHabit(List<FocusSession> sessions) {
    final map = <int, int>{};
    for (final s in sessions) {
      if (s.habitId != null && s.endedAt != null) {
        final min = (s.endedAt! - s.startedAt) ~/ (60 * 1000);
        map[s.habitId!] = (map[s.habitId!] ?? 0) + min;
      }
    }
    return map;
  }

  static List<int> getHeatmapLevels(List<FocusSession> sessions, DateTime today) {
    final dailyMins = <String, int>{};
    for (final s in sessions) {
      if (s.endedAt != null) {
        final key = KathmanduDay.dayKey(DateTime.fromMillisecondsSinceEpoch(s.startedAt));
        final min = (s.endedAt! - s.startedAt) ~/ (60 * 1000);
        dailyMins[key] = (dailyMins[key] ?? 0) + min;
      }
    }

    final levels = <int>[];
    for (var i = 89; i >= 0; i--) {
      final day = today.subtract(Duration(days: i));
      final key = KathmanduDay.dayKey(day);
      final mins = dailyMins[key] ?? 0;

      if (mins == 0) {
        levels.add(0);
      } else if (mins < 25) {
        levels.add(1);
      } else if (mins < 60) {
        levels.add(2);
      } else {
        levels.add(3);
      }
    }
    return levels;
  }
}
