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
    bool hasSteps = false,
    String? pausedFrom,
    String? pausedUntil,
  }) => HabitInfo(
    id: 1,
    kind: kind,
    target: target,
    scheduleMask: mask,
    createdAtMs: createdAtMs,
    archivedAtMs: archivedAtMs,
    hasSteps: hasSteps,
    pausedFrom: pausedFrom,
    pausedUntil: pausedUntil,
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

    test('firstWeekday shifts the week grid (Sun start)', () {
      final h = habit(mask: 127, createdAtMs: createdMs);
      final cells = habitHeatmap(
        h,
        const {},
        today,
        weeks: 1,
        firstWeekday: DateTime.sunday,
      );
      // Sun-start week of Sat 2026-03-14: Sun 03-08 .. Sat 03-14.
      expect(cells, hasLength(7));
      expect(cells.first.day, '2026-03-08');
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
      // Today is pending, so it leaves the window: 6 of the 13 counted days
      // are done -> 55, not close to 100.
      expect(stats.strength, 55);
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

  group('habitStrength', () {
    // "today" is still Sat 2026-03-14; dayAgo(0) == today.
    String dayAgo(int age) => addDays(today, -age);

    int createdOn(String day) =>
        DateTime.parse('${day}T00:00:00Z').millisecondsSinceEpoch;

    /// Every age in [ages] logged with [value].
    Map<String, int> logsFor(Iterable<int> ages, {int value = 1}) =>
        {for (final age in ages) dayAgo(age): value};

    Iterable<int> agesBelow(int n) => [for (var age = 0; age < n; age++) age];

    test('table: all rule cases', () {
      final cases =
          <
            ({
              String name,
              HabitInfo habit,
              Map<String, int> logs,
              int? expected,
            })
          >[
            (
              name: 'every scheduled day done -> 100',
              habit: habit(createdAtMs: createdOn(dayAgo(13))),
              logs: logsFor(agesBelow(14)),
              expected: 100,
            ),
            (
              name: 'no logs -> 0 (window still counts the days)',
              habit: habit(createdAtMs: createdOn(dayAgo(13))),
              logs: const {},
              expected: 0,
            ),
            (
              name: 'brand-new habit (no start day, no logs) -> null',
              habit: habit(),
              logs: const {},
              expected: null,
            ),
            (
              name: 'no scheduled days in the window -> null',
              habit: habit(mask: 0, createdAtMs: createdOn(dayAgo(13))),
              logs: const {},
              expected: null,
            ),
            (
              name: 'pending today is left out -> still 100',
              habit: habit(createdAtMs: createdOn(dayAgo(13))),
              logs: logsFor([for (var age = 1; age < 14; age++) age]),
              expected: 100,
            ),
            (
              name: 'done today counts, pending today does not',
              habit: habit(createdAtMs: createdOn(dayAgo(11))),
              logs: logsFor([0, 1, 2, ...agesBelow(12).where((a) => a > 3)]),
              expected: 91,
            ),
            (
              name: 'pending today: same 12 days minus today -> 89',
              habit: habit(createdAtMs: createdOn(dayAgo(11))),
              logs: logsFor([1, 2, ...agesBelow(12).where((a) => a > 3)]),
              expected: 89,
            ),
            (
              name: 'unscheduled days are skipped (M/W/F habit) -> 100',
              habit: habit(mask: 1 | 4 | 16, createdAtMs: createdOn(dayAgo(13))),
              // Scheduled ages + a stray log on an unscheduled Thursday.
              logs: {...logsFor([1, 3, 5, 8, 10, 12]), dayAgo(2): 5},
              expected: 100,
            ),
            (
              name: 'count habit: every day 4 of 8 -> 50 (partial credit)',
              habit: habit(
                kind: 'count',
                target: 8,
                createdAtMs: createdOn(dayAgo(19)),
              ),
              logs: logsFor(agesBelow(20), value: 4),
              expected: 50,
            ),
            (
              name: 'a miss yesterday cannot wipe out 29 good days -> 94',
              habit: habit(createdAtMs: createdOn(dayAgo(29))),
              logs: logsFor(agesBelow(30).where((a) => a != 1)),
              expected: 94,
            ),
            (
              name: 'a miss 60 days ago barely matters -> 100',
              habit: habit(createdAtMs: createdOn(dayAgo(89))),
              logs: logsFor(agesBelow(90).where((a) => a != 60)),
              expected: 100,
            ),
            (
              name: 'window edge: a perfect 90-day run (age 89 in) -> 100',
              habit: habit(createdAtMs: createdOn(dayAgo(89))),
              logs: logsFor(agesBelow(90)),
              expected: 100,
            ),
            (
              name: 'window edge: history older than 90 days is trimmed -> '
                  '100 (an untrimmed window would give 99)',
              habit: habit(createdAtMs: createdOn(dayAgo(199))),
              logs: logsFor(agesBelow(90)),
              expected: 100,
            ),
            (
              name: 'window edge: a dead window cannot be lifted by old days '
                  '-> 0',
              habit: habit(createdAtMs: createdOn(dayAgo(199))),
              logs: logsFor([for (var age = 90; age < 200; age++) age]),
              expected: 0,
            ),
            (
              name: 'archived habit is still computable -> 94',
              habit: habit(
                createdAtMs: createdOn(dayAgo(29)),
                archivedAtMs: createdOn(dayAgo(2)),
              ),
              logs: logsFor(agesBelow(30).where((a) => a != 1)),
              expected: 94,
            ),
          ];

      for (final c in cases) {
        expect(
          habitStrength(c.habit, c.logs, today),
          c.expected,
          reason: c.name,
        );
      }
    });

    test('one miss yesterday resets the streak but not strength', () {
      // 30 counted days, all done except yesterday (today itself is done).
      final h = habit(createdAtMs: createdOn(dayAgo(29)));
      final dayLogs = logsFor(agesBelow(30).where((a) => a != 1));
      final streaks = habitStreaks(h, dayLogs, today);
      expect(streaks.current, 1); // the streak restarted today
      expect(streaks.best, 28); // the run before yesterday's miss
      expect(habitStrength(h, dayLogs, today), 94);
    });

    test('worked example from docs/phase2/STRENGTH.md -> 87', () {
      // "Water": count habit, target 8, daily, started 15 days ago.
      final water = habit(
        kind: 'count',
        target: 8,
        createdAtMs: createdOn(dayAgo(14)),
      );
      final waterLogs = <String, int>{
        ...logsFor(agesBelow(15), value: 8),
        dayAgo(0): 8,
        dayAgo(1): 4, // half a target
        dayAgo(3): 0, // logged 0 = missed
      };
      expect(habitStrength(water, waterLogs, today), 87);
    });

    test('a habit that has not started yet -> null', () {
      final future = habit(
        createdAtMs: DateTime.utc(2026, 4, 1).millisecondsSinceEpoch,
      );
      expect(habitStrength(future, const {}, '2026-03-14'), isNull);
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

  group('habit pause', () {
    test('isPausedDay respects both bounds, inclusive', () {
      final h = habit(pausedFrom: '2026-03-11', pausedUntil: '2026-03-13');
      expect(isPausedDay(h, '2026-03-10'), isFalse);
      expect(isPausedDay(h, '2026-03-11'), isTrue);
      expect(isPausedDay(h, '2026-03-12'), isTrue);
      expect(isPausedDay(h, '2026-03-13'), isTrue);
      expect(isPausedDay(h, '2026-03-14'), isFalse);
      expect(isPausedDay(habit(), '2026-03-12'), isFalse);
    });

    test('open-ended bounds', () {
      final fromOnly = habit(pausedFrom: '2026-03-11');
      expect(isPausedDay(fromOnly, '2026-03-20'), isTrue);
      expect(isPausedDay(fromOnly, '2026-03-10'), isFalse);
      final untilOnly = habit(pausedUntil: '2026-03-10');
      expect(isPausedDay(untilOnly, '2026-03-01'), isTrue);
      expect(isPausedDay(untilOnly, '2026-03-11'), isFalse);
    });

    test('a pause mid-streak preserves the streak', () {
      final h = habit(
        createdAtMs: createdMs,
        pausedFrom: '2026-03-11',
        pausedUntil: '2026-03-12',
      );
      final streaks = habitStreaks(
        h,
        logs(['2026-03-09', '2026-03-10', '2026-03-13', '2026-03-14']),
        today,
      );
      expect(streaks.current, 4);
      expect(streaks.best, 4);
    });

    test('missing after a pause still breaks the streak', () {
      final h = habit(
        createdAtMs: createdMs,
        pausedFrom: '2026-03-11',
        pausedUntil: '2026-03-12',
      );
      final streaks = habitStreaks(
        h,
        logs(['2026-03-09', '2026-03-10', '2026-03-14']),
        today,
      );
      // 03-13 was scheduled, not paused, and missed: streak restarts at 1.
      expect(streaks.current, 1);
    });

    test('paused days excluded from completion counts', () {
      final h = habit(
        createdAtMs: createdMs,
        pausedFrom: '2026-03-11',
        pausedUntil: '2026-03-12',
      );
      final allDays =
          logs(['2026-03-09', '2026-03-10', '2026-03-13', '2026-03-14']);
      final counts =
          habitCompletionCounts(h, allDays, '2026-03-09', today, today);
      // 6 days in range, 2 paused -> 4 scheduled, all 4 done.
      expect(counts.scheduled, 4);
      expect(counts.done, 4);
      expect(completionRate(h, allDays, '2026-03-09', today, today), 1.0);
    });

    test('a log on a paused day earns nothing', () {
      final h = habit(
        createdAtMs: createdMs,
        pausedFrom: '2026-03-11',
        pausedUntil: '2026-03-12',
      );
      final withPausedLog = habitStreaks(
        h,
        logs(['2026-03-09', '2026-03-10', '2026-03-11', '2026-03-12']),
        today,
      );
      expect(withPausedLog.current, 0);
      expect(withPausedLog.best, 2);
      final heat = habitHeatmap(
        h,
        logs(['2026-03-09', '2026-03-10', '2026-03-11']),
        today,
        weeks: 2,
      );
      final pausedCells = [
        for (final c in heat)
          if (c.day == '2026-03-11' || c.day == '2026-03-12') c.intensity,
      ];
      expect(pausedCells, [isNull, isNull]);
    });

    test('isPausedDay/isScheduledDay table', () {
      // (pausedFrom, pausedUntil, day, expectedPaused, expectedScheduled)
      const cases = [
        // No pause: schedule rules alone.
        (null, null, '2026-03-09', false, true), // Mon, mask 127
        (null, null, '2026-03-14', false, true), // Sat
        // Bounded pause covers its days whatever the mask says.
        ('2026-03-10', '2026-03-12', '2026-03-09', false, true),
        ('2026-03-10', '2026-03-12', '2026-03-10', true, false),
        ('2026-03-10', '2026-03-12', '2026-03-12', true, false),
        ('2026-03-10', '2026-03-12', '2026-03-13', false, true),
        // Open-ended on either side.
        ('2026-03-13', null, '2026-03-20', true, false),
        ('2026-03-13', null, '2026-03-12', false, true),
        (null, '2026-03-10', '2026-03-01', true, false),
        (null, '2026-03-10', '2026-03-11', false, true),
        // Pause in the future changes nothing yet.
        ('2026-03-16', '2026-03-20', '2026-03-14', false, true),
        // Pause ending today / yesterday.
        ('2026-03-10', '2026-03-14', '2026-03-14', true, false),
        ('2026-03-10', '2026-03-13', '2026-03-14', false, true),
      ];
      for (final (from, until, day, paused, scheduled) in cases) {
        final h = habit(pausedFrom: from, pausedUntil: until);
        expect(
          isPausedDay(h, day),
          paused,
          reason: 'isPausedDay($from..$until, $day)',
        );
        expect(
          isScheduledDay(h, day),
          scheduled,
          reason: 'isScheduledDay($from..$until, $day)',
        );
      }
    });

    test('paused days are excluded from strength', () {
      // Habit starts 03-09 so the window holds only the test days.
      final startMs = DateTime.utc(2026, 3, 9).millisecondsSinceEpoch;
      final h = habit(
        createdAtMs: startMs,
        pausedFrom: '2026-03-11',
        pausedUntil: '2026-03-13',
      );
      // Done every scheduled day except the three paused ones (no logs
      // there at all — a pause must not punish the misses).
      final strength = habitStrength(
        h,
        logs(['2026-03-09', '2026-03-10', '2026-03-14']),
        today,
      );
      expect(strength, 100);
      // Same logs without the pause: the missed days drag strength down.
      final unpaused = habitStrength(
        habit(createdAtMs: startMs),
        logs(['2026-03-09', '2026-03-10', '2026-03-14']),
        today,
      );
      expect(unpaused, lessThan(100));
    });

    test('a pause covering every scheduled day leaves stats empty', () {
      final h = habit(
        createdAtMs: createdMs,
        pausedFrom: '2026-03-01',
        pausedUntil: '2026-03-31',
      );
      final stats = computeHabitStats(h, logs(['2026-03-10']), today);
      expect(stats.todayScheduled, isFalse);
      expect(stats.todayDone, isFalse);
      expect(stats.strength, isNull);
      expect(stats.completion7d, isNull);
      expect(stats.currentStreak, 0);
      expect(stats.bestStreak, 0);
    });

    test('pause ending today keeps the streak anchored on yesterday', () {
      final h = habit(
        createdAtMs: createdMs,
        pausedFrom: '2026-03-12',
        pausedUntil: today, // pause runs through today
      );
      final stats = computeHabitStats(
        h,
        logs(['2026-03-09', '2026-03-10', '2026-03-11']),
        today,
      );
      expect(stats.todayScheduled, isFalse);
      expect(stats.currentStreak, 3);
    });

    test('a future pause does not change today', () {
      final h = habit(
        createdAtMs: createdMs,
        pausedFrom: '2026-03-16',
        pausedUntil: '2026-03-20',
      );
      final stats = computeHabitStats(h, logs([today]), today);
      expect(stats.todayScheduled, isTrue);
      expect(stats.todayDone, isTrue);
      expect(stats.currentStreak, greaterThan(0));
    });

    test('steps habits skip paused days in their credit rate', () {
      final h = habit(
        kind: 'count',
        target: 4,
        hasSteps: true,
        createdAtMs: createdMs,
        pausedFrom: '2026-03-11',
        pausedUntil: '2026-03-12',
      );
      // Half credit on a paused day must not enter the rate at all.
      final rate = completionRate(
        h,
        {
          '2026-03-09': 4, // full
          '2026-03-10': 4, // full
          '2026-03-11': 1, // paused: would be 0.25 credit
          '2026-03-13': 4, // full
        },
        '2026-03-09',
        today,
        today,
      );
      expect(rate, 1.0);
    });

    test('pause composes with a non-daily schedule', () {
      // Mon/Wed/Fri only; pause covers Mon-Wed of the test week.
      final h = habit(
        mask: 1 | 4 | 16,
        createdAtMs: createdMs,
        pausedFrom: '2026-03-09',
        pausedUntil: '2026-03-11',
      );
      // Mon 09 and Wed 11 are paused; Fri 13 is the only scheduled day.
      expect(isScheduledDay(h, '2026-03-09'), isFalse);
      expect(isScheduledDay(h, '2026-03-11'), isFalse);
      expect(isScheduledDay(h, '2026-03-13'), isTrue);
      final streaks = habitStreaks(h, logs(['2026-03-13']), today);
      expect(streaks.current, 1);
      expect(streaks.best, 1);
    });

    test('open-ended pause swallows today and everything after', () {
      final h = habit(
        createdAtMs: createdMs,
        pausedFrom: '2026-03-10', // no until
      );
      final stats = computeHabitStats(
        h,
        logs(['2026-03-09', '2026-03-10', '2026-03-11']),
        today,
      );
      expect(stats.todayScheduled, isFalse);
      // Only 03-09 (before the pause) can count.
      expect(stats.currentStreak, 1);
      expect(stats.bestStreak, 1);
    });
  });

}
