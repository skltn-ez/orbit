import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/time/kathmandu_day.dart';
import 'package:orbit/features/habits/engine/habit_engine.dart';

/// Steps habits (docs/phase8/SPEC.md, DECISION: partial days count in the
/// statistics, the streak needs a full day).
///
/// Table-driven on purpose: every case is a day value against a target, so a
/// change to the credit rule breaks a row instead of a wall of asserts.
void main() {
  const today = '2026-03-11'; // Wednesday

  /// A four-step habit created long before the window, every day scheduled.
  HabitInfo stepsHabit({int target = 4, int mask = 127}) => HabitInfo(
    id: 1,
    kind: 'count',
    target: target,
    scheduleMask: mask,
    createdAtMs: DateTime.utc(2026, 1, 1).millisecondsSinceEpoch,
    hasSteps: true,
  );

  /// The same habit without the steps flag — a plain count habit.
  HabitInfo countHabit({int target = 4, int mask = 127}) => HabitInfo(
    id: 1,
    kind: 'count',
    target: target,
    scheduleMask: mask,
    createdAtMs: DateTime.utc(2026, 1, 1).millisecondsSinceEpoch,
  );

  group('habitDayCredit', () {
    final cases = <({String label, int value, double credit})>[
      (label: 'nothing checked', value: 0, credit: 0),
      (label: '1 of 4', value: 1, credit: 0.25),
      (label: '2 of 4', value: 2, credit: 0.5),
      (label: '3 of 4', value: 3, credit: 0.75),
      (label: '4 of 4 (done)', value: 4, credit: 1),
      (label: 'over the target clamps', value: 6, credit: 1),
    ];
    for (final c in cases) {
      test('${c.label} -> ${c.credit}', () {
        expect(habitDayCredit(stepsHabit(), c.value), closeTo(c.credit, 1e-9));
      });
    }

    test('a plain count habit earns nothing until it is done', () {
      expect(habitDayCredit(countHabit(), 2), 0);
      expect(habitDayCredit(countHabit(), 4), 1);
    });

    test('a check habit earns nothing until it is done', () {
      final check = HabitInfo(
        id: 2,
        kind: 'check',
        scheduleMask: 127,
        createdAtMs: DateTime.utc(2026, 1, 1).millisecondsSinceEpoch,
      );
      expect(habitDayCredit(check, 0), 0);
      expect(habitDayCredit(check, 1), 1);
    });
  });

  group('steps completion rate', () {
    test('one half day in a one-day window is 0.5', () {
      expect(
        completionRate(
          stepsHabit(),
          {'2026-03-10': 2},
          '2026-03-10',
          '2026-03-10',
          today,
        ),
        closeTo(0.5, 1e-9),
      );
    });

    test('two half days are worth one full day', () {
      // 2026-03-09 and 2026-03-10 at 2 of 4 -> 0.5 + 0.5 over 2 days = 0.5.
      expect(
        completionRate(
          stepsHabit(),
          {'2026-03-09': 2, '2026-03-10': 2},
          '2026-03-09',
          '2026-03-10',
          today,
        ),
        closeTo(0.5, 1e-9),
      );
    });

    test('a full day and a half day over two days is 0.75', () {
      expect(
        completionRate(
          stepsHabit(),
          {'2026-03-09': 4, '2026-03-10': 2},
          '2026-03-09',
          '2026-03-10',
          today,
        ),
        closeTo(0.75, 1e-9),
      );
    });

    test('unlogged days still count as zero-credit scheduled days', () {
      expect(
        completionRate(
          stepsHabit(),
          {'2026-03-10': 2},
          '2026-03-09',
          '2026-03-10',
          today,
        ),
        closeTo(0.25, 1e-9),
      );
    });

    test('a pending today with 2 of 4 is out of both numbers', () {
      // Today (2026-03-11) is half done and still pending: the window holds
      // one scheduled day (yesterday, full) and scores 1.0.
      expect(
        completionRate(
          stepsHabit(),
          {'2026-03-10': 4, '2026-03-11': 2},
          '2026-03-10',
          '2026-03-11',
          today,
        ),
        closeTo(1.0, 1e-9),
      );
    });

    test('today counts as soon as the last step is checked', () {
      expect(
        completionRate(
          stepsHabit(),
          {'2026-03-10': 2, '2026-03-11': 4},
          '2026-03-10',
          '2026-03-11',
          today,
        ),
        closeTo(0.75, 1e-9),
      );
    });

    test('zero scheduled days in the window stays null', () {
      expect(
        completionRate(
          stepsHabit(mask: 0),
          {'2026-03-10': 2},
          '2026-03-10',
          '2026-03-10',
          today,
        ),
        isNull,
      );
    });

    test('plain count habits keep the all-or-nothing rate', () {
      // 2 of 4 is not done, so the day counts as a scheduled day not done.
      expect(
        completionRate(
          countHabit(),
          {'2026-03-10': 2},
          '2026-03-10',
          '2026-03-10',
          today,
        ),
        0,
      );
    });
  });

  group('steps strength and streaks', () {
    test('strength is credit-weighted, not all-or-nothing', () {
      final logs = {'2026-03-09': 2, '2026-03-10': 2};
      final steps = habitStrength(stepsHabit(), logs, today);
      expect(steps, isNotNull);
      // Two half days beat two fully-missed days.
      expect(steps, greaterThan(0));
      // …and a steps habit scores exactly like a plain count habit on the
      // same numbers: both use min(value/target, 1).
      expect(steps, habitStrength(countHabit(), logs, today));
      // Nothing logged at all is still zero.
      expect(habitStrength(stepsHabit(), const {}, today), 0);
    });

    test('a half day does not extend the streak', () {
      final streaks = habitStreaks(
        stepsHabit(),
        {'2026-03-09': 4, '2026-03-10': 2},
        today,
      );
      // 03-10 is half done, so the streak anchored there is 0 — a half day
      // never extends it. The 03-09 full day is still the best run.
      expect(streaks.current, 0);
      expect(streaks.best, 1);
    });

    test('pending today does not break a full streak', () {
      // 03-09 and 03-10 full, today 2 of 4 -> still a 2-day streak.
      final streaks = habitStreaks(
        stepsHabit(),
        {'2026-03-09': 4, '2026-03-10': 4, '2026-03-11': 2},
        today,
      );
      expect(streaks.current, 2);
    });

    test('checking the last step today extends the streak', () {
      final streaks = habitStreaks(
        stepsHabit(),
        {'2026-03-09': 4, '2026-03-10': 4, '2026-03-11': 4},
        today,
      );
      expect(streaks.current, 3);
      expect(streaks.best, 3);
    });

    test('heatmap keeps 1 / 2 / 3 for partial and done', () {
      final cells = habitHeatmap(
        stepsHabit(),
        {'2026-03-08': 1, '2026-03-09': 2, '2026-03-10': 4},
        today,
        weeks: 2,
      );
      final byDay = {
        for (final c in cells)
          if (c.day.compareTo('2026-03-08') >= 0) c.day: c.intensity,
      };
      expect(byDay['2026-03-08'], 1); // 1 of 4 = under half
      expect(byDay['2026-03-09'], 2); // 2 of 4 = half
      expect(byDay['2026-03-10'], 3); // 4 of 4 = done
      expect(byDay['2026-03-11'], 0); // scheduled, nothing checked
    });
  });

  group('Kathmandu midnight boundary', () {
    test('a log written just after NPT midnight belongs to the new day', () {
      // 2026-03-10 18:16 UTC = 2026-03-11 00:01 NPT.
      final instant = DateTime.utc(2026, 3, 10, 18, 16);
      final day = KathmanduDay.dayKey(instant);
      expect(day, '2026-03-11');
      // The window ending "today" therefore includes the 11th, not the 10th.
      expect(
        completionRate(
          stepsHabit(),
          {'2026-03-11': 4},
          day,
          day,
          day,
        ),
        1,
      );
    });

    test('a log just before NPT midnight belongs to the previous day', () {
      final instant = DateTime.utc(2026, 3, 10, 18, 14);
      final day = KathmanduDay.dayKey(instant);
      expect(day, '2026-03-10');
    });
  });
}
