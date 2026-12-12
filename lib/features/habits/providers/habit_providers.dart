import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/day_key.dart';
import '../../../core/time/kathmandu_day.dart';
import '../../../core/prefs/prefs_providers.dart';
import '../../habits/data/habit_repository.dart';
import '../../habits/data/steps_repository.dart';
import '../engine/habit_engine.dart';
import 'habit_steps_providers.dart';

export '../engine/habit_engine.dart'
    show HabitInfo, HabitLogInfo, HabitStats, HeatmapCell;

HabitInfo _toInfo(Habit habit, {bool hasSteps = false}) => HabitInfo(
  id: habit.id,
  kind: habit.kind,
  target: habit.target,
  scheduleMask: habit.scheduleMask,
  createdAtMs: habit.createdAt,
  archivedAtMs: habit.archivedAt,
  hasSteps: hasSteps,
  pausedFrom: habit.pausedFrom,
  pausedUntil: habit.pausedUntil,
);

Map<String, int> _logsByDay(List<HabitLog> logs) => {
  for (final log in logs) log.day: log.value,
};

Habit? _findHabit(List<Habit> habits, int id) {
  for (final habit in habits) {
    if (habit.id == id) return habit;
  }
  return null;
}

/// Combines two watch streams "latest of each": emits [combine] whenever
/// either stream emits, once both have produced a value.
///
/// `Stream.asyncExpand` cannot be used here — it only consumes the next
/// outer event after the inner stream completes, and drift watch streams
/// never complete, so habit inserts/edits would never propagate.
Stream<R> _combineLatest<A, B, R>(
  Stream<A> streamA,
  Stream<B> streamB,
  R Function(A a, B b) combine,
) {
  late StreamController<R> controller;
  late StreamSubscription<A> subA;
  late StreamSubscription<B> subB;
  A? valueA;
  B? valueB;
  var hasA = false;
  var hasB = false;

  void tryEmit() {
    if (hasA && hasB) {
      controller.add(combine(valueA as A, valueB as B));
    }
  }

  controller = StreamController<R>(
    onListen: () {
      subA = streamA.listen((v) {
        valueA = v;
        hasA = true;
        tryEmit();
      });
      subB = streamB.listen((v) {
        valueB = v;
        hasB = true;
        tryEmit();
      });
    },
    onCancel: () async {
      await subA.cancel();
      await subB.cancel();
    },
  );
  return controller.stream;
}

/// All habits including archived (for detail/manage screens).
final allHabitsProvider = StreamProvider<List<Habit>>(
  (ref) =>
      ref.watch(habitRepositoryProvider).watchHabits(includeArchived: true),
);

/// All logs for one habit (for the detail screen's heatmap sheet lookups).
final habitLogsProvider = StreamProvider.family<List<HabitLog>, int>(
  (ref, habitId) => ref.watch(habitRepositoryProvider).watchHabitLogs(habitId),
);

/// Stats for one habit (works for archived habits too — their own stats
/// stay computable). Null while the habit does not exist.
final habitStatsProvider = StreamProvider.family<HabitStats?, int>((
  ref,
  habitId,
) {
  final repo = ref.watch(habitRepositoryProvider);
  // Follows the day key, so a row stops showing yesterday's tick at midnight.
  final today = ref.watch(dayKeyProvider);
  final stepsRepo = ref.watch(stepsRepositoryProvider);
  return combineLatest3(
    repo.watchHabits(includeArchived: true),
    repo.watchHabitLogs(habitId),
    stepsRepo.watchSteps(habitId),
    (habits, logs, steps) {
      final habit = _findHabit(habits, habitId);
      if (habit == null) return null;
      return computeHabitStats(
        _toInfo(habit, hasSteps: steps.isNotEmpty),
        _logsByDay(logs),
        today,
      );
    },
  );
});

/// Heatmap cells for one habit over the last [weeks] weeks.
final habitHeatmapProvider =
    StreamProvider.family<List<HeatmapCell>, ({int habitId, int weeks})>((
      ref,
      params,
    ) {
      final repo = ref.watch(habitRepositoryProvider);
      final clock = ref.watch(clockProvider);
      final stepsRepo = ref.watch(stepsRepositoryProvider);
      final firstWeekday = ref.watch(weekStartWeekdayProvider);
      return combineLatest3(
        repo.watchHabits(includeArchived: true),
        repo.watchHabitLogs(params.habitId),
        stepsRepo.watchSteps(params.habitId),
        (habits, logs, steps) {
          final habit = _findHabit(habits, params.habitId);
          if (habit == null) return const <HeatmapCell>[];
          return habitHeatmap(
            _toInfo(habit, hasSteps: steps.isNotEmpty),
            _logsByDay(logs),
            KathmanduDay.dayKey(clock()),
            weeks: params.weeks,
            firstWeekday: firstWeekday,
          );
        },
      );
    });

/// Everything the Today tab needs in one stream: active habits split into
/// scheduled-today vs not, plus today's logs keyed by habit id.
class TodayHabitBoard {
  const TodayHabitBoard({
    required this.scheduled,
    required this.unscheduled,
    required this.logsByHabit,
    this.habitIdsWithSteps = const <int>{},
    this.paused = const <Habit>[],
  });

  /// Active habits scheduled today, in sortOrder order.
  final List<Habit> scheduled;

  /// Active habits NOT scheduled today (collapsed section).
  final List<Habit> unscheduled;

  /// Active habits paused today (collapsed section, DECISIONS #36).
  final List<Habit> paused;

  /// Today's logs keyed by habit id.
  final Map<int, HabitLog> logsByHabit;

  /// Habits that render as a step checklist ("2/4") instead of a counter.
  final Set<int> habitIdsWithSteps;
}

final todayHabitBoardProvider = StreamProvider<TodayHabitBoard>((ref) {
  final repo = ref.watch(habitRepositoryProvider);
  // Tick-derived, so the board rolls to the new day at midnight.
  final today = ref.watch(dayKeyProvider);
  return combineLatest3(
    repo.watchHabits(),
    repo.watchLogsForDay(today),
    ref.watch(stepsRepositoryProvider).watchAllSteps(),
    (habits, logs, steps) {
      final withSteps = {for (final step in steps) step.habitId};
      final scheduled = <Habit>[];
      final unscheduled = <Habit>[];
      final paused = <Habit>[];
      for (final habit in habits) {
        final info = _toInfo(habit);
        if (isPausedDay(info, today)) {
          paused.add(habit);
        } else if (isScheduledDay(info, today)) {
          scheduled.add(habit);
        } else {
          unscheduled.add(habit);
        }
      }
      return TodayHabitBoard(
        scheduled: scheduled,
        unscheduled: unscheduled,
        logsByHabit: {for (final log in logs) log.habitId: log},
        habitIdsWithSteps: withSteps,
        paused: paused,
      );
    },
  );
});

/// "X of Y done" for active habits scheduled today.
class TodayHabitsSummary {
  const TodayHabitsSummary({required this.scheduled, required this.done});

  /// Active habits whose schedule includes today.
  final int scheduled;

  /// Of those, how many already met their target today.
  final int done;
}

final todayHabitsSummaryProvider = StreamProvider<TodayHabitsSummary>((ref) {
  final repo = ref.watch(habitRepositoryProvider);
  final clock = ref.watch(clockProvider);
  final today = KathmanduDay.dayKey(clock());
  return _combineLatest(repo.watchHabits(), repo.watchLogsForDay(today), (
    habits,
    logs,
  ) {
    final scheduled = [
      for (final habit in habits)
        if (isScheduledDay(_toInfo(habit), today)) habit,
    ];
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
