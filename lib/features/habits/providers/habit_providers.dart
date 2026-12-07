import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/kathmandu_day.dart';
import '../../habits/data/habit_repository.dart';
import '../engine/habit_engine.dart';

export '../engine/habit_engine.dart'
    show HabitInfo, HabitLogInfo, HabitStats, HeatmapCell;

HabitInfo _toInfo(Habit habit) => HabitInfo(
  id: habit.id,
  kind: habit.kind,
  target: habit.target,
  scheduleMask: habit.scheduleMask,
  createdAtMs: habit.createdAt,
  archivedAtMs: habit.archivedAt,
);

Map<String, int> _logsByDay(List<HabitLog> logs) =>
    {for (final log in logs) log.day: log.value};

Habit? _findHabit(List<Habit> habits, int id) {
  for (final habit in habits) {
    if (habit.id == id) return habit;
  }
  return null;
}

/// Stats for one habit (works for archived habits too — their own stats
/// stay computable). Null while the habit does not exist.
final habitStatsProvider = StreamProvider.family<HabitStats?, int>((
  ref,
  habitId,
) {
  final repo = ref.watch(habitRepositoryProvider);
  final clock = ref.watch(clockProvider);
  return repo.watchHabits(includeArchived: true).asyncExpand((habits) {
    final habit = _findHabit(habits, habitId);
    if (habit == null) return Stream<HabitStats?>.value(null);
    final info = _toInfo(habit);
    return repo.watchHabitLogs(habitId).map(
      (logs) => computeHabitStats(
        info,
        _logsByDay(logs),
        KathmanduDay.dayKey(clock()),
      ),
    );
  });
});

/// Heatmap cells for one habit over the last [weeks] weeks.
final habitHeatmapProvider =
    StreamProvider.family<List<HeatmapCell>, ({int habitId, int weeks})>((
      ref,
      params,
    ) {
      final repo = ref.watch(habitRepositoryProvider);
      final clock = ref.watch(clockProvider);
      return repo.watchHabits(includeArchived: true).asyncExpand((habits) {
        final habit = _findHabit(habits, params.habitId);
        if (habit == null) return Stream<List<HeatmapCell>>.value(const []);
        final info = _toInfo(habit);
        return repo.watchHabitLogs(params.habitId).map(
          (logs) => habitHeatmap(
            info,
            _logsByDay(logs),
            KathmanduDay.dayKey(clock()),
            weeks: params.weeks,
          ),
        );
      });
    });

/// "X of Y done" for active habits scheduled today.
class TodayHabitsSummary {
  const TodayHabitsSummary({required this.scheduled, required this.done});

  /// Active habits whose schedule includes today.
  final int scheduled;

  /// Of those, how many already met their target today.
  final int done;
}

final todayHabitsSummaryProvider = StreamProvider<TodayHabitsSummary>((
  ref,
) {
  final repo = ref.watch(habitRepositoryProvider);
  final clock = ref.watch(clockProvider);
  return repo.watchHabits().asyncExpand((habits) {
    final today = KathmanduDay.dayKey(clock());
    final scheduled = [
      for (final habit in habits)
        if (isScheduledDay(_toInfo(habit), today)) habit,
    ];
    if (scheduled.isEmpty) {
      return Stream<TodayHabitsSummary>.value(
        const TodayHabitsSummary(scheduled: 0, done: 0),
      );
    }
    return repo.watchLogsForDay(today).map((logs) {
      final doneIds = <int>{};
      for (final log in logs) {
        for (final habit in scheduled) {
          if (habit.id == log.habitId &&
              habitDayDone(_toInfo(habit), log.value)) {
            doneIds.add(habit.id);
          }
        }
      }
      return TodayHabitsSummary(
        scheduled: scheduled.length,
        done: doneIds.length,
      );
    });
  });
});
