import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/time/day_key.dart';
import '../../../core/utils/grouped_int.dart';
import '../../habits/data/habit_repository.dart';
import '../../habits/data/steps_repository.dart';
import '../../habits/engine/habit_engine.dart';
import '../../fuel/providers/fuel_providers.dart' show fuelDayProvider;
import '../../habits/providers/habit_steps_providers.dart';
import '../../wallet/data/wallet_repository.dart';

/// How one day in the hero's 7-day strip is filled.
enum HeroDayState {
  /// Every scheduled habit was done (or a steps habit met its checklist).
  done,

  /// Some of the scheduled habits were done.
  partial,

  /// Nothing done, or nothing was scheduled that day.
  none,
}

/// One strip cell: the day key, its 2-letter weekday label and its fill.
class HeroDay {
  const HeroDay({required this.day, required this.label, required this.state});

  /// 'YYYY-MM-DD' in Kathmandu time.
  final String day;

  /// 'Mo' … 'Su'.
  final String label;

  final HeroDayState state;
}

/// Everything the lilac hero block shows: today's habit counts, the best
/// current streak among the active habits, and the last 7 days.
class TodayHero {
  const TodayHero({
    required this.scheduled,
    required this.done,
    required this.bestStreak,
    required this.days,
  });

  /// Active habits whose schedule includes today.
  final int scheduled;

  /// Of those, how many already met their target today.
  final int done;

  /// Best CURRENT streak among the active habits (0 = hide the flame).
  final int bestStreak;

  /// Last 7 days, ending today (7 cells).
  final List<HeroDay> days;

  int get remaining => scheduled - done;

  /// Sentence-case line next to the hero number.
  String get caption {
    if (remaining <= 0) return 'all done';
    if (remaining == 1) return 'one to go';
    return '$remaining to go';
  }
}

const List<String> _shortWeekdays = ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su'];

/// Habits count as done only when the day is scheduled and the log meets the
/// target — the same rule the streak engine uses.
TodayHero computeTodayHero({
  required List<HabitInfo> habits,
  required Map<int, Map<String, int>> logsByHabit,
  required String today,
}) {
  var scheduled = 0;
  var done = 0;
  var best = 0;

  for (final habit in habits) {
    final logs = logsByHabit[habit.id] ?? const <String, int>{};
    if (isScheduledDay(habit, today)) {
      scheduled++;
      if (habitDayDone(habit, logs[today] ?? 0)) done++;
    }
    final streak = habitStreaks(habit, logs, today).current;
    if (streak > best) best = streak;
  }

  final days = <HeroDay>[];
  for (var offset = 6; offset >= 0; offset--) {
    final day = addDays(today, -offset);
    var dayScheduled = 0;
    var dayDone = 0;
    for (final habit in habits) {
      final logs = logsByHabit[habit.id] ?? const <String, int>{};
      final start = habitStartDay(habit, logs);
      // Days before the habit existed are not "missed" days.
      if (start != null && day.compareTo(start) < 0) continue;
      if (!isScheduledDay(habit, day)) continue;
      dayScheduled++;
      if (habitDayDone(habit, logs[day] ?? 0)) dayDone++;
    }
    var state = HeroDayState.none;
    if (dayScheduled > 0) {
      if (dayDone >= dayScheduled) {
        state = HeroDayState.done;
      } else if (dayDone > 0 || day == today) {
        // A pending today is still in play — it never reads as a missed
        // day. Only a finished day with nothing done stays empty.
        state = HeroDayState.partial;
      }
    }
    days.add(
      HeroDay(
        day: day,
        label: _shortWeekdays[weekdayOf(day) - 1],
        state: state,
      ),
    );
  }

  return TodayHero(
    scheduled: scheduled,
    done: done,
    bestStreak: best,
    days: days,
  );
}

/// Today's Fuel at a glance: the number line and its caption.
///
/// Nothing logged is never shown as a zero — the block says "Log food"
/// instead.
class TodayFuel {
  const TodayFuel({
    required this.eatenKcal,
    required this.kcalLeft,
    required this.hasEntries,
  });

  final int eatenKcal;

  /// Target minus eaten (floored at 0); null when no target is set.
  final int? kcalLeft;

  /// Whether anything was logged today.
  final bool hasEntries;

  /// Big number line of the block.
  String get number {
    if (!hasEntries) return 'Log food';
    return formatGroupedInt(kcalLeft ?? eatenKcal);
  }

  /// Whether [number] is a word rather than a figure (row-title size).
  bool get numberIsWord => !hasEntries;

  /// Caption under the number.
  String get caption {
    if (!hasEntries) return 'Nothing logged yet';
    return kcalLeft == null ? 'kcal today' : 'kcal left today';
  }
}

/// Today's food entries + calorie target, lifted from the Fuel tab's own
/// provider so both screens read the same numbers.
final todayFuelProvider = Provider<AsyncValue<TodayFuel>>((ref) {
  final today = ref.watch(dayKeyProvider);
  return ref.watch(fuelDayProvider(today)).whenData((day) {
    final target = day.kcalTarget;
    var left = target == null ? null : target - day.eatenKcal;
    if (left != null && left < 0) left = 0;
    return TodayFuel(
      eatenKcal: day.eatenKcal,
      kcalLeft: left,
      hasEntries: day.entries.isNotEmpty,
    );
  });
});

/// Money spent today (expenses only), in integer paisa.
class TodaySpend {
  const TodaySpend(this.expensePaisa);

  final int expensePaisa;
}

final todaySpendProvider = StreamProvider<TodaySpend>((ref) {
  final today = ref.watch(dayKeyProvider);
  return ref
      .watch(walletRepositoryProvider)
      .watchTransactions(day: today, kind: 'expense')
      .map((rows) {
        var sum = 0;
        for (final row in rows) {
          sum += row.amountPaisa;
        }
        return TodaySpend(sum);
      });
});

/// Today's hero numbers, streaks and strip. One stream, one rebuild.
final todayHeroProvider = StreamProvider<TodayHero>((ref) {
  final repo = ref.watch(habitRepositoryProvider);
  final today = ref.watch(dayKeyProvider);
  return combineLatest3(
    repo.watchHabits(),
    repo.watchAllHabitLogs(),
    ref.watch(stepsRepositoryProvider).watchAllSteps(),
    (habits, logs, steps) {
      final withSteps = {for (final step in steps) step.habitId};
      final logsByHabit = <int, Map<String, int>>{};
      for (final log in logs) {
        (logsByHabit[log.habitId] ??= <String, int>{})[log.day] = log.value;
      }
      return computeTodayHero(
        habits: [
          for (final habit in habits)
            HabitInfo(
              id: habit.id,
              kind: habit.kind,
              target: habit.target,
              scheduleMask: habit.scheduleMask,
              createdAtMs: habit.createdAt,
              archivedAtMs: habit.archivedAt,
              hasSteps: withSteps.contains(habit.id),
              pausedFrom: habit.pausedFrom,
              pausedUntil: habit.pausedUntil,
            ),
        ],
        logsByHabit: logsByHabit,
        today: today,
      );
    },
  );
});
