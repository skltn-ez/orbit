import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart';
import '../../../core/time/day_key.dart';
import '../../../core/time/kathmandu_day.dart';
import '../../../core/widgets/dash_strip.dart';
import '../../habits/data/habit_repository.dart';
import '../../habits/engine/habit_engine.dart';
import '../../habits/data/steps_repository.dart';
import '../../habits/providers/habit_steps_providers.dart';

/// The strip's time window on the Today habit cards. In memory only: it
/// resets to Week when the app restarts.
enum HabitStripView { week, month, year }

/// Week/Month/Year for every habit card on Today. Default Week.
final habitStripViewProvider = StateProvider<HabitStripView>(
  (ref) => HabitStripView.week,
);

/// Number of dashes per view: Week 7 days, Month 30 days, Year 12 months.
int dashCountFor(HabitStripView view) => switch (view) {
  HabitStripView.week => 7,
  HabitStripView.month => 30,
  HabitStripView.year => 12,
};

/// One dash of a habit card.
class HabitStripDay {
  const HabitStripDay({
    required this.day,
    required this.state,
    required this.editable,
    required this.value,
    this.logId,
  });

  /// 'YYYY-MM-DD'. For the Year view: the first day of that month.
  final String day;

  final DashState state;

  /// Week view only: the day can be edited from the inline row (on or after
  /// the habit's start, not in the future, not paused, scheduled).
  final bool editable;

  /// The day's logged value (0 = nothing logged).
  final int value;

  /// The habit_logs row for this day, if one exists (week and month views).
  final int? logId;
}

/// The strip for one habit: one [HabitStripDay] per dash, oldest first.
class HabitStripRow {
  const HabitStripRow({
    required this.habitId,
    required this.view,
    required this.days,
  });

  final int habitId;
  final HabitStripView view;
  final List<HabitStripDay> days;

  /// Index of today's dash (the last one in every view).
  int get todayIndex => days.length - 1;

  List<DashState> get states => [for (final d in days) d.state];

  List<bool> get tappable => [for (final d in days) d.editable];
}

/// Strip rows for every active habit, plus the selected view.
class HabitStripData {
  const HabitStripData({required this.view, required this.rows});

  final HabitStripView view;

  /// Keyed by habit id.
  final Map<int, HabitStripRow> rows;
}

/// Builds one habit's strip for [view], ending on [today].
///
/// Rules (the engine decides every "done" and "scheduled" question; this
/// only maps the answers onto dashes):
/// * Week and Month: one dash per day. Scheduled and done = done; logged but
///   not done (count/duration below target, steps partly ticked) = partial;
///   otherwise empty. Unscheduled, paused, before the start day and future
///   days are muted.
/// * Year: one dash per month, the last one is the current month. A month is
///   scored with [completionRate] over its days up to today (a pending today
///   is left out, DECISIONS #16): 100% = done, 50% or more = partial, a month
///   with no scheduled days = muted, anything else = empty.
///   Steps habits use their partial credit in that rate.
HabitStripRow buildHabitStripRow({
  required HabitInfo habit,
  required Map<String, int> logsByDay,
  required Map<String, int> logIds,
  required HabitStripView view,
  required String today,
}) {
  final startDay = habitStartDay(habit, logsByDay);

  if (view == HabitStripView.year) {
    final days = <HabitStripDay>[];
    for (var back = 11; back >= 0; back--) {
      final first = _monthStartKey(today, back);
      final last = _monthEndKey(first);
      final upTo = last.compareTo(today) > 0 ? today : last;
      final rate = completionRate(habit, logsByDay, first, upTo, today);
      final DashState state;
      if (rate == null) {
        state = DashState.muted;
      } else if (rate >= 1) {
        state = DashState.done;
      } else if (rate >= 0.5) {
        state = DashState.partial;
      } else {
        state = DashState.empty;
      }
      days.add(
        HabitStripDay(day: first, state: state, editable: false, value: 0),
      );
    }
    return HabitStripRow(habitId: habit.id, view: view, days: days);
  }

  final count = dashCountFor(view);
  final days = <HabitStripDay>[];
  for (var back = count - 1; back >= 0; back--) {
    final day = addDays(today, -back);
    final value = logsByDay[day] ?? 0;
    final scheduled = isScheduledDay(habit, day);
    final paused = isPausedDay(habit, day);
    final beforeStart = startDay == null || day.compareTo(startDay) < 0;
    final inactive = !scheduled || paused || beforeStart;

    final DashState state;
    if (day.compareTo(today) > 0 || inactive) {
      state = DashState.muted;
    } else if (habitDayDone(habit, value)) {
      state = DashState.done;
    } else if (value > 0) {
      state = DashState.partial;
    } else {
      state = DashState.empty;
    }

    days.add(
      HabitStripDay(
        day: day,
        state: state,
        editable: !inactive && day.compareTo(today) <= 0,
        value: value,
        logId: logIds[day],
      ),
    );
  }
  return HabitStripRow(habitId: habit.id, view: view, days: days);
}

/// 'YYYY-MM-01' for the month [monthsBack] months before the month of [today].
String _monthStartKey(String today, int monthsBack) {
  final wall = KathmanduDay.fromDayKey(today)!;
  final index = wall.year * 12 + (wall.month - 1) - monthsBack;
  final year = index ~/ 12;
  final month = index % 12 + 1;
  return '$year-${month.toString().padLeft(2, '0')}-01';
}

/// The last day of the month that contains [monthStart] ('YYYY-MM-DD').
String _monthEndKey(String monthStart) {
  final wall = KathmanduDay.fromDayKey(monthStart)!;
  final lastDay = DateTime(wall.year, wall.month + 1, 0).day;
  return '${wall.year}-${wall.month.toString().padLeft(2, '0')}-'
      '${lastDay.toString().padLeft(2, '0')}';
}

/// Strip data for every active habit, for the selected view. Follows the
/// day key, so the strips roll over at midnight.
final habitStripDataProvider = StreamProvider<HabitStripData>((ref) {
  final view = ref.watch(habitStripViewProvider);
  final today = ref.watch(dayKeyProvider);
  final repo = ref.watch(habitRepositoryProvider);
  final stepsRepo = ref.watch(stepsRepositoryProvider);
  return combineLatest3(
    repo.watchHabits(),
    repo.watchAllHabitLogs(),
    stepsRepo.watchAllSteps(),
    (habits, logs, steps) {
      final withSteps = {for (final step in steps) step.habitId};
      final logsByHabit = <int, List<HabitLog>>{};
      for (final log in logs) {
        logsByHabit.putIfAbsent(log.habitId, () => []).add(log);
      }
      final rows = <int, HabitStripRow>{};
      for (final habit in habits) {
        final habitLogs = logsByHabit[habit.id] ?? const <HabitLog>[];
        rows[habit.id] = buildHabitStripRow(
          habit: HabitInfo(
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
          logsByDay: {for (final log in habitLogs) log.day: log.value},
          logIds: {for (final log in habitLogs) log.day: log.id},
          view: view,
          today: today,
        );
      }
      return HabitStripData(view: view, rows: rows);
    },
  );
});
