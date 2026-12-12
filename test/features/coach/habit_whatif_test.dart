import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/features/coach/domain/habit_whatif.dart';
import 'package:orbit/features/habits/engine/habit_engine.dart';

/// Fixed "today": a Wednesday.
const today = '2026-03-11';

/// A daily check habit whose start day comes from its first log.
HabitInfo dailyHabit() => const HabitInfo(
  id: 1,
  kind: 'check',
  scheduleMask: 127,
  createdAtMs: null,
);

/// Logs for [fromDay]..[toDay]: done every day except every 5th, which is
/// simply missing (an honest ~80% completion history).
Map<String, int> historyLogs(String fromDay, String toDay) {
  final logs = <String, int>{};
  var index = 0;
  for (var day = fromDay; day.compareTo(toDay) <= 0; day = addDays(day, 1)) {
    index++;
    if (index % 5 != 0) logs[day] = 1;
  }
  return logs;
}

void main() {
  group('habitWhatIfIntendedWeekdays', () {
    test('picks Mon/Wed/Fri first, then the rest of the week', () {
      expect(habitWhatIfIntendedWeekdays(1), {1});
      expect(habitWhatIfIntendedWeekdays(3), {1, 3, 5});
      expect(habitWhatIfIntendedWeekdays(7), {1, 2, 3, 4, 5, 6, 7});
    });
  });

  group('computeHabitWhatIf', () {
    final logs = historyLogs('2026-01-05', '2026-03-10');

    test('returns null without any countable history', () {
      expect(
        computeHabitWhatIf(
          habit: const HabitInfo(id: 1, kind: 'check', scheduleMask: 127),
          logsByDay: const {},
          todayDay: today,
          daysPerWeek: 3,
          weeks: 8,
        ),
        isNull,
      );
    });

    test('past line ends at today and matches habitStrength', () {
      final result = computeHabitWhatIf(
        habit: dailyHabit(),
        logsByDay: logs,
        todayDay: today,
        daysPerWeek: 3,
        weeks: 8,
      )!;
      expect(result.past, hasLength(habitStrengthWindowDays));
      final strength = habitStrength(dailyHabit(), logs, today);
      expect(result.strengthNow, strength);
      expect(result.past.last, closeTo(strength!.toDouble(), 0.5));
      expect(result.endDay, '2026-05-06'); // today + 8 weeks
    });

    test('change schedule: every scheduled day done, streak holds', () {
      final result = computeHabitWhatIf(
        habit: dailyHabit(),
        logsByDay: logs,
        todayDay: today,
        daysPerWeek: 3,
        weeks: 8,
      )!;
      expect(result.change.completion, 1.0);
      expect(result.change.streakHolds, isTrue);
      expect(result.change.series, hasLength(8 * 7 + 1));
      expect(result.change.series.first, result.past.last);
    });

    test('keep schedule on a daily habit: ~N/7 completion, streak breaks', () {
      final result = computeHabitWhatIf(
        habit: dailyHabit(),
        logsByDay: logs,
        todayDay: today,
        daysPerWeek: 3,
        weeks: 8,
      )!;
      // 3 intended days per 7-day cycle over 56 days ≈ 3/7.
      expect(result.keep.completion, closeTo(3 / 7, 0.03));
      expect(result.keep.streakHolds, isFalse);
      expect(
        (result.keep.completion! * 100).round(),
        inInclusiveRange(40, 45),
      );
    });

    test('keep schedule with 7 days matches change: full completion', () {
      final result = computeHabitWhatIf(
        habit: dailyHabit(),
        logsByDay: logs,
        todayDay: today,
        daysPerWeek: 7,
        weeks: 8,
      )!;
      expect(result.keep.completion, 1.0);
      expect(result.keep.streakHolds, isTrue);
    });

    test('reducing days lifts the projected strength vs keeping daily', () {
      final result = computeHabitWhatIf(
        habit: dailyHabit(),
        logsByDay: logs,
        todayDay: today,
        daysPerWeek: 3,
        weeks: 8,
      )!;
      // An ~80% habit doing only 3 of 7 scheduled days should fade; moving
      // to a 3-day schedule keeps every counted day done.
      expect(result.change.endStrength, isNotNull);
      expect(result.keep.endStrength, isNotNull);
      expect(result.change.endStrength!, greaterThan(result.keep.endStrength!));
    });

    test('a part-week habit schedule keeps only its own days', () {
      // Mon/Wed/Fri habit (mask bits 1+4+16 = 21) at 3 intended days:
      // Mon/Wed/Fri are exactly the intended set -> keep = 100%, holds.
      final habit = const HabitInfo(
        id: 2,
        kind: 'check',
        scheduleMask: 21,
        createdAtMs: null,
      );
      final result = computeHabitWhatIf(
        habit: habit,
        logsByDay: logs,
        todayDay: today,
        daysPerWeek: 3,
        weeks: 4,
      )!;
      expect(result.keep.completion, 1.0);
      expect(result.keep.streakHolds, isTrue);
    });
  });
}
