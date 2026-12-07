import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/features/habits/engine/habit_engine.dart';

/// Engine tests use plain day keys — no clock needed. Reference week:
/// Mon 2026-03-09 .. Sun 2026-03-15; "today" defaults to Sat 2026-03-14.
void main() {
  const today = '2026-03-14'; // Saturday

  HabitInfo habit({
    String kind = 'check',
    int? target,
    int mask = 127,
    int? createdAtMs,
    int? archivedAtMs,
  }) => HabitInfo(
    id: 1,
    kind: kind,
    target: target,
    scheduleMask: mask,
    createdAtMs: createdAtMs,
    archivedAtMs: archivedAtMs,
  );

  // createdAtMs for 2026-03-01 00:00 UTC (well before the test week).
  final createdMs = DateTime.utc(2026, 3, 1).millisecondsSinceEpoch;

  Map<String, int> logs(List<String> doneDays, {int value = 1}) =>
      {for (final d in doneDays) d: value};

  group('habitDayDone', () {
    test('check: >=1 done, 0 not', () {
      final h = habit(kind: 'check');
      expect(habitDayDone(h, 1), isTrue);
      expect(habitDayDone(h, 5), isTrue);
      expect(habitDayDone(h, 0), isFalse);
    });

    test('count/duration: at/above target done, below not, no target never', () {
      final count = habit(kind: 'count', target: 8);
      expect(habitDayDone(count, 7), isFalse);
      expect(habitDayDone(count, 8), isTrue);
      expect(habitDayDone(count, 12), isTrue);
      final noTarget = habit(kind: 'count');
      expect(habitDayDone(noTarget, 999), isFalse);
      final duration = habit(kind: 'duration', target: 30);
      expect(habitDayDone(duration, 29), isFalse);
      expect(habitDayDone(duration, 30), isTrue);
    });
  });

  group('isScheduledDay', () {
    test('mask bits Mon=1..Sun=64', () {
      const mask = 1 | 4 | 16; // Mon, Wed, Fri
      final h = habit(mask: mask);
      expect(isScheduledDay(h, '2026-03-09'), isTrue); // Mon
      expect(isScheduledDay(h, '2026-03-11'), isTrue); // Wed
      expect(isScheduledDay(h, '2026-03-13'), isTrue); // Fri
      expect(isScheduledDay(h, '2026-03-14'), isFalse); // Sat
      expect(isScheduledDay(h, '2026-03-15'), isFalse); // Sun
      expect(isScheduledDay(h, '2026-03-10'), isFalse); // Tue
    });

    test('127 = every day, single-day mask works', () {
      expect(isScheduledDay(habit(mask: 127), '2026-03-14'), isTrue);
      final satOnly = habit(mask: 32);
      expect(isScheduledDay(satOnly, '2026-03-14'), isTrue);
      expect(isScheduledDay(satOnly, '2026-03-13'), isFalse);
    });
  });

  group('habitStreaks', () {
    test('SPEC worked example: Mon/Wed/Fri, logs Mon+Fri, streak on Sat = 1', () {
      final h = habit(mask: 1 | 4 | 16, createdAtMs: createdMs);
      final streaks = habitStreaks(
        h,
        logs(['2026-03-09', '2026-03-13']),
        today,
      );
      expect(streaks.current, 1);
      expect(streaks.best, 1);
    });

    test('empty logs -> 0/0', () {
      final h = habit(createdAtMs: createdMs);
      expect(habitStreaks(h, const {}, today), (current: 0, best: 0));
    });

    test('single done day -> current 1 best 1', () {
      final h = habit(createdAtMs: createdMs);
      final streaks = habitStreaks(h, logs(['2026-03-13']), today);
      expect(streaks.current, 1);
      expect(streaks.best, 1);
    });

    test('daily habit, all days done incl today -> streak counts today', () {
      final h = habit(createdAtMs: createdMs);
      final days = [
        for (var i = 1; i <= 13; i++)
          '2026-03-${i.toString().padLeft(2, '0')}',
        '2026-03-14',
      ];
      final streaks = habitStreaks(h, logs(days), today);
      expect(streaks.current, 14);
      expect(streaks.best, 14);
    });

    test('today scheduled but NOT done does not break streak', () {
      final h = habit(createdAtMs: createdMs);
      // Done 03-01..03-13, today 03-14 pending.
      final days = [
        for (var i = 1; i <= 13; i++)
          '2026-03-${i.toString().padLeft(2, '0')}',
      ];
      final streaks = habitStreaks(h, logs(days), today);
      expect(streaks.current, 13);
      expect(streaks.best, 13);
    });

    test('missed yesterday -> current 0 even though earlier days done', () {
      final h = habit(createdAtMs: createdMs);
      final days = [
        for (var i = 1; i <= 12; i++)
          '2026-03-${i.toString().padLeft(2, '0')}',
      ];
      final streaks = habitStreaks(h, logs(days), today);
      expect(streaks.current, 0);
      // Best still sees the earlier 12-day run.
      expect(streaks.best, 12);
    });

    test('unscheduled days bridge the streak across weeks', () {
      final h = habit(mask: 1 | 4 | 16, createdAtMs: createdMs);
      final streaks = habitStreaks(
        h,
        logs([
          '2026-03-02', '2026-03-04', '2026-03-06', // Mon/Wed/Fri wk1
          '2026-03-09', '2026-03-11', '2026-03-13', // Mon/Wed/Fri wk2
        ]),
        today,
      );
      expect(streaks.current, 6);
      expect(streaks.best, 6);
    });

    test('log on unscheduled day does not count', () {
      final h = habit(mask: 32, createdAtMs: createdMs); // Saturdays only
      final streaks = habitStreaks(
        h,
        logs(['2026-03-13', '2026-03-14']), // Fri + Sat
        today,
      );
      // Only Sat 03-14 counts (today, scheduled, done) -> 1.
      expect(streaks.current, 1);
      expect(streaks.best, 1);
    });

    test('start day = earliest of createdAt day and first log day', () {
      // createdAt 03-13 but logs reach back to 03-09 -> earliest evidence
      // wins, so the whole logged run counts.
      final h = habit(
        createdAtMs: DateTime.utc(2026, 3, 13, 1).millisecondsSinceEpoch,
      );
      final streaks = habitStreaks(
        h,
        logs(['2026-03-09', '2026-03-10', '2026-03-11', '2026-03-12', '2026-03-13']),
        today,
      );
      expect(streaks.current, 5);
      expect(streaks.best, 5);
    });

    test('createdAt bounds the window when no earlier logs exist', () {
      // Created Fri 03-13; only that day logged -> streak 1, and days
      // before creation cannot contribute even if scheduled.
      final h = habit(
        createdAtMs: DateTime.utc(2026, 3, 13, 1).millisecondsSinceEpoch,
      );
      final streaks = habitStreaks(h, logs(['2026-03-13']), today);
      expect(streaks.current, 1);
      expect(streaks.best, 1);
    });

    test('archived habit still computes its own stats', () {
      final h = habit(
        createdAtMs: createdMs,
        archivedAtMs: DateTime.utc(2026, 3, 12).millisecondsSinceEpoch,
      );
      final streaks = habitStreaks(h, logs(['2026-03-13']), today);
      expect(streaks.current, 1);
      expect(streaks.best, 1);
    });

    test('best > current after a break', () {
      final h = habit(createdAtMs: createdMs);
      // 5-day run, then gap, then 2-day run ending yesterday.
      final days = [
        '2026-03-05', '2026-03-06', '2026-03-07', '2026-03-08', '2026-03-09',
        '2026-03-12', '2026-03-13',
      ];
      final streaks = habitStreaks(h, logs(days), today);
      expect(streaks.current, 2);
      expect(streaks.best, 5);
    });

    test('count habit below target does not extend streak', () {
      final h = habit(kind: 'count', target: 8, createdAtMs: createdMs);
      final streaks = habitStreaks(
        h,
        {
          '2026-03-12': 8, // done
          '2026-03-13': 7, // below target -> not done
        },
        today,
      );
      expect(streaks.current, 0);
      expect(streaks.best, 1);
    });
  });

  group('completionRate', () {
    test('fraction of scheduled days done in range', () {
      final h = habit(createdAtMs: createdMs);
      final rate = completionRate(
        h,
        logs(['2026-03-08', '2026-03-10', '2026-03-12']),
        '2026-03-08',
        '2026-03-14',
        today,
      );
      // Scheduled days 03-08..03-13 = 6 (pending today excluded);
      // done = 3.
      expect(rate, 0.5);
    });

    test('today done counts; today pending is left out of both numbers', () {
      final h = habit(createdAtMs: createdMs);
      final pending = completionRate(
        h,
        logs(['2026-03-13']),
        '2026-03-13',
        '2026-03-14',
        today, // 03-14 not logged -> excluded entirely
      );
      expect(pending, 1.0); // only 03-13 counts: 1 scheduled, 1 done

      final doneToday = completionRate(
        h,
        logs(['2026-03-13', '2026-03-14']),
        '2026-03-13',
        '2026-03-14',
        today, // 03-14 done -> counts in both numbers
      );
      expect(doneToday, 1.0); // 2 scheduled, 2 done

      // Pending today with nothing else scheduled -> still null.
      final onlyToday = completionRate(
        habit(mask: 64, createdAtMs: createdMs), // Sundays only; today is Sat
        const {},
        '2026-03-14',
        '2026-03-14',
        today,
      );
      expect(onlyToday, isNull);
    });

    test('future days in range are ignored', () {
      final h = habit(createdAtMs: createdMs);
      final rate = completionRate(
        h,
        logs(['2026-03-14']),
        '2026-03-14',
        '2026-03-20', // extends into the future
        today,
      );
      // Only 03-14 counts (1 scheduled, 1 done) -> 1.0.
      expect(rate, 1.0);
    });

    test('zero scheduled days in range -> null', () {
      final h = habit(mask: 64, createdAtMs: createdMs); // Sundays only
      final rate = completionRate(
        h,
        const {},
        '2026-03-09', // Mon
        '2026-03-14', // Sat — no Sunday inside
        today,
      );
      expect(rate, isNull);
    });

    test('unscheduled days and pre-creation days do not count', () {
      final h = habit(mask: 1 | 16, createdAtMs: createdMs); // Mon+Fri
      final rate = completionRate(
        h,
        logs(['2026-03-09', '2026-03-13']),
        '2026-03-07', // Sat — before creation window? no, created 03-01
        '2026-03-15',
        today,
      );
      // Scheduled in range & <= today: Mon 03-09, Fri 03-13 -> 2/2.
      expect(rate, 1.0);
    });
  });

  group('habitHeatmap', () {
    test('weeks=1 returns Mon..today cells', () {
      final h = habit(mask: 1 | 4 | 16, createdAtMs: createdMs);
      final cells = habitHeatmap(
        h,
        logs(['2026-03-09', '2026-03-13']),
        today,
        weeks: 1,
      );
      // This week Mon 03-09 .. Sat 03-14 = 6 cells.
      expect(cells, hasLength(6));
      expect(cells.first.day, '2026-03-09');
      expect(cells.last.day, '2026-03-14');
      expect(cells.map((c) => c.day), [
        '2026-03-09', '2026-03-10', '2026-03-11',
        '2026-03-12', '2026-03-13', '2026-03-14',
      ]);
    });

    test('intensity: null unscheduled, 0 scheduled-not-done, 3 done', () {
      final h = habit(mask: 1 | 16, createdAtMs: createdMs); // Mon+Fri
      final cells = habitHeatmap(
        h,
        logs(['2026-03-09']),
        today,
        weeks: 1,
      );
      final byDay = {for (final c in cells) c.day: c.intensity};
      expect(byDay['2026-03-09'], 3); // Mon done
      expect(byDay['2026-03-13'], 0); // Fri scheduled, not done
      expect(byDay['2026-03-10'], isNull); // Tue unscheduled
      expect(byDay['2026-03-14'], isNull); // Sat unscheduled
    });

    test('count habit partial intensities', () {
      final h = habit(kind: 'count', target: 10, mask: 127, createdAtMs: createdMs);
      final cells = habitHeatmap(
        h,
        {
          '2026-03-12': 4, // 0.4 -> 1
          '2026-03-13': 7, // 0.7 -> 2
          '2026-03-14': 10, // done -> 3
        },
        today,
        weeks: 1,
      );
      final byDay = {for (final c in cells) c.day: c.intensity};
      expect(byDay['2026-03-12'], 1);
      expect(byDay['2026-03-13'], 2);
      expect(byDay['2026-03-14'], 3);
    });

    test('days before habit creation are null', () {
      // No logs: start day = creation day (2026-03-12 UTC -> NPT same day).
      final h = habit(
        createdAtMs: DateTime.utc(2026, 3, 12).millisecondsSinceEpoch,
      );
      final cells = habitHeatmap(h, const {}, today, weeks: 1);
      final byDay = {for (final c in cells) c.day: c.intensity};
      expect(byDay['2026-03-09'], isNull);
      expect(byDay['2026-03-10'], isNull);
      expect(byDay['2026-03-11'], isNull);
      expect(byDay['2026-03-12'], 0); // scheduled, not done
      expect(byDay['2026-03-13'], 0);
      expect(byDay['2026-03-14'], 0);
    });

    test('weeks=2 spans two Mon-Sun weeks plus current partial', () {
      final h = habit(mask: 127, createdAtMs: createdMs);
      final cells = habitHeatmap(h, const {}, today, weeks: 2);
      // Mon 03-02 .. Sat 03-14 = 13 cells.
      expect(cells, hasLength(13));
      expect(cells.first.day, '2026-03-02');
      expect(cells.last.day, '2026-03-14');
    });
  });

  group('computeHabitStats', () {
    test('bundles streaks, today flags and completion windows', () {
      final h = habit(createdAtMs: createdMs);
      final stats = computeHabitStats(
        h,
        logs([
          '2026-03-08', '2026-03-09', '2026-03-10', '2026-03-11',
          '2026-03-12', '2026-03-13',
        ]),
        today,
      );
      expect(stats.currentStreak, 6);
      expect(stats.bestStreak, 6);
      expect(stats.todayScheduled, isTrue);
      expect(stats.todayDone, isFalse); // today not logged yet
      // Pending today is excluded: 6 scheduled days (03-08..03-13), all done.
      expect(stats.completion7d, 1.0);
      expect(stats.completion30d, isNotNull);
    });

    test('todayDone true when today logged', () {
      final h = habit(createdAtMs: createdMs);
      final stats = computeHabitStats(
        h,
        logs(['2026-03-14']),
        today,
      );
      expect(stats.todayDone, isTrue);
      expect(stats.currentStreak, 1);
    });

    test('unscheduled today -> todayScheduled false, todayDone false', () {
      final h = habit(mask: 1 | 4 | 16, createdAtMs: createdMs); // M/W/F
      final stats = computeHabitStats(h, const {}, today);
      expect(stats.todayScheduled, isFalse);
      expect(stats.todayDone, isFalse);
    });
  });

  group('timezone boundaries (createdAtMs is an instant)', () {
    test('createdAt UTC 18:16 = NPT 00:01 next day -> start day is NPT date', () {
      // 2026-03-10 18:16 UTC -> 2026-03-11 00:01 NPT. With no logs the start
      // day is the NPT creation day, so 03-10 cells are "before start".
      final h = habit(
        createdAtMs: DateTime.utc(2026, 3, 10, 18, 16).millisecondsSinceEpoch,
      );
      final cells = habitHeatmap(h, const {}, '2026-03-12', weeks: 1);
      final byDay = {for (final c in cells) c.day: c.intensity};
      expect(byDay['2026-03-10'], isNull); // before NPT creation day
      expect(byDay['2026-03-11'], 0); // first NPT day, scheduled not done
      expect(byDay['2026-03-12'], 0);
    });

    test('createdAt UTC 18:14 = NPT 23:59 same day -> 03-10 is a valid day', () {
      // 2026-03-10 18:14 UTC -> 2026-03-10 23:59 NPT. Logs on 03-10 count.
      final h = habit(
        createdAtMs: DateTime.utc(2026, 3, 10, 18, 14).millisecondsSinceEpoch,
      );
      final streaks = habitStreaks(
        h,
        logs(['2026-03-10', '2026-03-11']),
        '2026-03-11',
      );
      expect(streaks.current, 2);
      expect(streaks.best, 2);
    });
  });

  group('day-key helpers', () {
    test('addDays crosses month/year boundaries', () {
      expect(addDays('2026-03-14', -14), '2026-02-28');
      expect(addDays('2026-12-31', 1), '2027-01-01');
      expect(addDays('2028-02-28', 1), '2028-02-29'); // leap day
      expect(addDays('2026-03-01', -1), '2026-02-28');
    });

    test('mondayOfWeek', () {
      expect(mondayOfWeek('2026-03-14'), '2026-03-09'); // Sat -> Mon
      expect(mondayOfWeek('2026-03-09'), '2026-03-09'); // Mon stays
      expect(mondayOfWeek('2026-03-15'), '2026-03-09'); // Sun -> Mon
    });

    test('weekdayOf Mon=1..Sun=7', () {
      expect(weekdayOf('2026-03-09'), 1);
      expect(weekdayOf('2026-03-14'), 6);
      expect(weekdayOf('2026-03-15'), 7);
    });
  });
}
