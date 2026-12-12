import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/features/focus/domain/focus_stats.dart';

void main() {
  const todayKey = '2026-01-14'; // a Wednesday

  /// An instant on Kathmandu day [dayKey]: UTC midnight lands at 05:45 KTM
  /// the same calendar day.
  int atDay(String dayKey, {int hourUtc = 0}) {
    final parts = dayKey.split('-');
    return DateTime.utc(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
      hourUtc,
    ).millisecondsSinceEpoch;
  }

  FocusSession session(
    String dayKey, {
    int minutes = 30,
    int? habitId,
    int? plannedMin = 30,
    String mode = 'timer',
    int completed = 1,
    bool running = false,
  }) {
    final start = atDay(dayKey);
    return FocusSession(
      id: 0,
      startedAt: start,
      endedAt: running ? null : start + minutes * 60000,
      plannedMin: plannedMin,
      mode: mode,
      habitId: habitId,
      completed: completed,
    );
  }

  group('totals', () {
    test('today / week / month / year / total minutes', () {
      final sessions = [
        session(todayKey, minutes: 30), // today, this week, month, year
        session('2026-01-12', minutes: 20), // same Mon-start week
        session('2025-12-31', minutes: 15), // last year
        session('2025-06-10', minutes: 45), // this year? no - 2025
        session('2024-06-10', minutes: 60), // older year
      ];

      final t = FocusStatsEngine.totals(sessions, todayKey, DateTime.monday);
      expect(t.todayMinutes, 30);
      expect(t.weekMinutes, 50); // Jan 12 + Jan 14 (Mon-start week)
      expect(t.monthMinutes, 50); // Jan 12 + Jan 14; Dec 31 is last year
      expect(t.totalMinutes, 170);
      expect(t.sessionsThisWeek, 2);
      expect(t.streakDays, greaterThanOrEqualTo(0));
    });

    test('average session minutes over finished rows only', () {
      final sessions = [
        session(todayKey, minutes: 30),
        session('2026-01-13', minutes: 60),
        session('2026-01-12', minutes: 30, running: true),
      ];
      expect(FocusStatsEngine.averageSessionMinutes(sessions), 45);
      expect(FocusStatsEngine.averageSessionMinutes(const []), 0);
    });
  });

  group('streak', () {
    test('consecutive days ending today', () {
      final sessions = [
        session(todayKey, minutes: 30),
        session('2026-01-13', minutes: 30),
        session('2026-01-12', minutes: 30),
        session('2026-01-10', minutes: 30), // gap on the 11th
      ];
      expect(FocusStatsEngine.streakDays(sessions, todayKey), 3);
    });

    test('today without focus still counts yesterday streak', () {
      final sessions = [
        session('2026-01-13', minutes: 30),
        session('2026-01-12', minutes: 30),
      ];
      expect(FocusStatsEngine.streakDays(sessions, todayKey), 2);
    });

    test('a day under one focused minute does not extend the streak', () {
      final sessions = [
        session(todayKey, minutes: 30),
        session('2026-01-13', minutes: 0), // 0-minute row: endedAt == startedAt
      ];
      expect(FocusStatsEngine.streakDays(sessions, todayKey), 1);
    });
  });

  group('week bars follow Week starts', () {
    test('Monday start: bars run Mon-Sun', () {
      final bars = FocusStatsEngine.weekBars(const [], todayKey, DateTime.monday);
      expect(bars.map((b) => b.key).toList(), [
        '2026-01-12',
        '2026-01-13',
        '2026-01-14',
        '2026-01-15',
        '2026-01-16',
        '2026-01-17',
        '2026-01-18',
      ]);
      expect(bars[2].isCurrent, isTrue);
      expect(bars.where((b) => b.isCurrent), hasLength(1));
    });

    test('Sunday start: bars run Sun-Sat and Sunday belongs to the new week',
        () {
      final sessions = [session('2026-01-11', minutes: 45)]; // a Sunday
      final bars = FocusStatsEngine.weekBars(
        sessions,
        todayKey,
        DateTime.sunday,
      );
      expect(bars.first.key, '2026-01-11');
      expect(bars.first.minutes, 45);
      expect(bars.last.key, '2026-01-17');

      // Under Monday start that same Sunday is last week's bar.
      final monBars = FocusStatsEngine.weekBars(
        sessions,
        todayKey,
        DateTime.monday,
      );
      expect(monBars.first.key, '2026-01-12');
      expect(monBars.every((b) => b.minutes == 0), isTrue);
      // And it is not counted in this week's minutes either.
      expect(
        FocusStatsEngine.minutesInWeek(sessions, todayKey, DateTime.monday),
        0,
      );
      expect(
        FocusStatsEngine.minutesInWeek(sessions, todayKey, DateTime.sunday),
        45,
      );
    });

    test('Saturday start shifts the window too', () {
      final bars = FocusStatsEngine.weekBars(const [], todayKey, DateTime.saturday);
      expect(bars.first.key, '2026-01-10'); // Sat Jan 10
      expect(bars.last.key, '2026-01-16'); // Fri Jan 16
    });
  });

  group('month bars', () {
    test('W1..Wn cover the month clipped to Monday-start weeks', () {
      // Feb 2026 starts on a Sunday: weeks are Jan26-Feb1 ... Feb23-Mar1.
      const feb = '2026-02-15';
      final sessions = [
        session('2026-02-01', minutes: 30), // W1 (clipped to Feb 1)
        session('2026-02-15', minutes: 45), // W3
        session('2026-02-28', minutes: 15), // W5 (clipped to Feb 28)
        session('2026-01-31', minutes: 60), // January: excluded
      ];

      final bars = FocusStatsEngine.monthBars(sessions, feb);
      expect(bars.map((b) => b.key).toList(), ['W1', 'W2', 'W3', 'W4', 'W5']);
      expect(bars[0].minutes, 30);
      expect(bars[2].minutes, 45);
      expect(bars[4].minutes, 15);
      expect(
        bars.fold<int>(0, (sum, b) => sum + b.minutes),
        FocusStatsEngine.minutesInMonth(sessions, feb),
      );
      expect(bars[2].isCurrent, isTrue);
      expect(bars.where((b) => b.isCurrent), hasLength(1));
    });
  });

  group('year bars', () {
    test('twelve months, current month flagged', () {
      final sessions = [
        session('2026-01-10', minutes: 60),
        session('2026-02-10', minutes: 30),
        session('2025-12-10', minutes: 90), // last year: excluded
      ];
      final bars = FocusStatsEngine.yearBars(sessions, todayKey);
      expect(bars, hasLength(12));
      expect(bars.first.key, '2026-01');
      expect(bars.first.minutes, 60);
      expect(bars[1].minutes, 30);
      expect(bars[0].isCurrent, isTrue); // todayKey is in January
      expect(bars.where((b) => b.isCurrent), hasLength(1));
    });
  });

  group('minutes by habit', () {
    test('aggregates finished sessions per habit, skips null and running', () {
      final sessions = [
        session(todayKey, minutes: 30, habitId: 10),
        session('2026-01-13', minutes: 15, habitId: 10),
        session('2026-01-12', minutes: 20, habitId: 20),
        session('2026-01-11', minutes: 25), // no habit
        session('2026-01-10', minutes: 40, habitId: 10, running: true),
      ];
      final byHabit = FocusStatsEngine.minutesByHabit(sessions);
      expect(byHabit, {10: 45, 20: 20});
    });
  });

  group('heatmap', () {
    test('returns 90 levels ending today, thresholds 0/30/60/120', () {
      final sessions = [
        session(todayKey, minutes: 45), // level 2
        session('2026-01-13', minutes: 130), // level 4
        session('2026-01-12', minutes: 20), // level 1
        session('2026-01-11', minutes: 75), // level 3
      ];
      final levels = FocusStatsEngine.heatmapLevels(sessions, todayKey);
      expect(levels, hasLength(90));
      expect(levels.last, 2); // today
      expect(levels[levels.length - 2], 4); // yesterday
      expect(levels[levels.length - 3], 1);
      expect(levels[levels.length - 4], 3);
      expect(levels.first, 0);
      expect(levels.every((l) => l >= 0 && l <= 4), isTrue);
    });

    test('empty history is all zeros', () {
      final levels = FocusStatsEngine.heatmapLevels(const [], todayKey);
      expect(levels, hasLength(90));
      expect(levels.every((l) => l == 0), isTrue);
    });
  });

  group('snapshot deltas', () {
    test('previousWeekMinutes / previousMonthMinutes / firstSessionMonth', () {
      final sessions = [
        session(todayKey, minutes: 30), // Wed Jan 14, this week+month
        session('2026-01-12', minutes: 20), // Mon Jan 12, same week
        session('2026-01-05', minutes: 45), // previous Mon-start week, same month
        session('2025-12-20', minutes: 60), // previous month (December)
      ];
      final snap = FocusStatsEngine.snapshot(
        sessions,
        todayKey: todayKey,
        firstWeekday: DateTime.monday,
      );
      expect(snap.previousWeekMinutes, 45); // Jan 5-11 week
      expect(snap.previousMonthMinutes, 60); // December
      expect(snap.firstSessionMonth, '2025-12');
    });

    test('empty sessions give zero deltas and null first month', () {
      final snap = FocusStatsEngine.snapshot(
        const [],
        todayKey: todayKey,
        firstWeekday: DateTime.monday,
      );
      expect(snap.previousWeekMinutes, 0);
      expect(snap.previousMonthMinutes, 0);
      expect(snap.firstSessionMonth, isNull);
    });

    test('minutesInDayRange is inclusive and skips running rows', () {
      final sessions = [
        session('2026-01-10', minutes: 30),
        session('2026-01-12', minutes: 20),
        session('2026-01-14', minutes: 10, running: true),
        session('2026-01-15', minutes: 40), // after the range
      ];
      expect(
        FocusStatsEngine.minutesInDayRange(sessions, '2026-01-10', '2026-01-14'),
        50,
      );
    });
  });
}
