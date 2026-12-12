/// Pure-Dart what-if engine for the `habit_whatif` Coach card
/// (docs/redesign/REDESIGN-SPEC.md section 5 — "Cards with parameters").
///
/// Answers "what if I only did N days a week?" entirely on the phone: the
/// model picks the card and its knobs, every number comes from the habit's
/// real logs through the same weighting rule as [habitStrength].
///
/// Two schedules are simulated over the horizon:
///
/// - `change`: the habit moves to N intended weekdays — days outside the
///   new schedule are dropped, so every scheduled day counts as done.
/// - `keep`: the habit keeps its current schedule, but only the N intended
///   weekdays are done — the other scheduled days count as misses.
///
/// Intended weekdays are the first N of [habitWhatIfDayOrder] each week
/// (Mon, Wed, Fri first — the order from the redesign mockup).
library;

import 'dart:math' as math;

import '../../../core/time/kathmandu_day.dart';
import '../../habits/engine/habit_engine.dart';

/// Weekday pick order for "N days a week", as `DateTime.weekday` values
/// (Mon=1 … Sun=7): Mon, Wed, Fri, Tue, Sat, Sun, Thu.
const List<int> habitWhatIfDayOrder = [1, 3, 5, 2, 4, 6, 7];

/// The first [days] entries of [habitWhatIfDayOrder] as a weekday set.
Set<int> habitWhatIfIntendedWeekdays(int days) =>
    habitWhatIfDayOrder.take(days).toSet();

/// One simulated schedule's outcome over the horizon.
class HabitWhatIfScenario {
  const HabitWhatIfScenario({
    required this.endStrength,
    required this.completion,
    required this.streakHolds,
    required this.series,
  });

  /// Projected strength (0..100) on [HabitWhatIfResult.endDay].
  final int? endStrength;

  /// Fraction (0..1) of scheduled days done across the horizon; null when
  /// the horizon holds no scheduled days.
  final double? completion;

  /// True when the simulated schedule produces no missed scheduled day —
  /// the streak survives. False means at least one miss breaks it.
  final bool streakHolds;

  /// Daily strength from today through the horizon (index 0 = today),
  /// null where the window holds no scheduled days yet.
  final List<double?> series;
}

/// Everything the what-if card draws, for both schedule choices at once —
/// the card's controls only pick which scenario is in front.
class HabitWhatIfResult {
  const HabitWhatIfResult({
    required this.strengthNow,
    required this.past,
    required this.change,
    required this.keep,
    required this.endDay,
  });

  /// The habit's current strength (same rule as `habitStrength`).
  final int? strengthNow;

  /// Daily strength over the trailing [habitStrengthWindowDays] window,
  /// ending today — the solid "past" line of the chart.
  final List<double?> past;

  /// Simulated "move to N days a week" (scheduled days dropped).
  final HabitWhatIfScenario change;

  /// Simulated "keep the schedule, only do N days" (other days miss).
  final HabitWhatIfScenario keep;

  /// Last simulated day ('YYYY-MM-DD').
  final String endDay;
}

/// Which schedule a future day is judged under.
enum _WhatIfSchedule { observed, change, keep }

int _daysBetween(String fromDay, String toDay) {
  final a = KathmanduDay.fromDayKey(fromDay)!;
  final b = KathmanduDay.fromDayKey(toDay)!;
  return DateTime.utc(
    b.year,
    b.month,
    b.day,
  ).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
}

/// The day's credit for strength, mirroring the private `_strengthValue`
/// in the habits engine: 1 when done, partial credit for count/duration
/// and steps habits, 0 otherwise.
double _observedValue(
  HabitInfo habit,
  Map<String, int> logsByDay,
  String day,
  bool done,
) {
  if (done) return 1;
  if (habit.hasSteps) return habitDayCredit(habit, logsByDay[day] ?? 0);
  final value = logsByDay[day];
  if (value == null || value <= 0) return 0;
  if (habit.kind == 'check') return 0;
  final target = habit.target;
  if (target == null || target <= 0) return 0;
  final fraction = value / target;
  return fraction > 1 ? 1 : fraction;
}

/// Strength (0..100, unrounded) as of [asOfDay], using the same
/// half-life weighting as [habitStrength] over the trailing
/// [habitStrengthWindowDays] window.
///
/// Days up to [todayDay] are judged on the real logs; days after it are
/// judged under [schedule] — the two simulated futures, or observed-only
/// when computing the past line. A pending today never counts.
double? _strengthAt(
  HabitInfo habit,
  Map<String, int> logsByDay,
  String startDay,
  String todayDay,
  String asOfDay,
  _WhatIfSchedule schedule,
  Set<int> intendedWeekdays,
) {
  final windowStart = addDays(asOfDay, -(habitStrengthWindowDays - 1));
  final from = startDay.compareTo(windowStart) > 0 ? startDay : windowStart;

  var weightSum = 0.0;
  var weightedSum = 0.0;
  for (var day = from; day.compareTo(asOfDay) <= 0; day = addDays(day, 1)) {
    final double value;
    if (day.compareTo(todayDay) <= 0) {
      // Observed history: the habit's real schedule and logs.
      if (!isScheduledDay(habit, day)) continue;
      final logged = logsByDay[day];
      final done = logged != null && habitDayDone(habit, logged);
      // A pending today is out of the window: it neither helps nor hurts.
      if (day == todayDay && !done) continue;
      value = _observedValue(habit, logsByDay, day, done);
    } else {
      // Simulated future.
      switch (schedule) {
        case _WhatIfSchedule.change:
          // Only intended days stay scheduled; each is assumed done.
          if (!intendedWeekdays.contains(weekdayOf(day)) ||
              isPausedDay(habit, day)) {
            continue;
          }
          value = 1;
        case _WhatIfSchedule.keep:
          // The real schedule stands; intended days are done, the rest miss.
          if (!isScheduledDay(habit, day)) continue;
          value = intendedWeekdays.contains(weekdayOf(day)) ? 1 : 0;
        case _WhatIfSchedule.observed:
          continue; // no simulated days in an observed-only window
      }
    }
    final age = _daysBetween(day, asOfDay);
    final weight = math.pow(0.5, age / habitStrengthHalfLifeDays).toDouble();
    weightSum += weight;
    weightedSum += weight * value;
  }
  if (weightSum == 0) return null;
  return 100 * weightedSum / weightSum;
}

/// Scheduled/done counts across the horizon (today+1 … endDay) under one
/// schedule — the completion % and streak verdict share this walk.
({int scheduled, int done}) _horizonCounts(
  HabitInfo habit,
  String todayDay,
  String endDay,
  _WhatIfSchedule schedule,
  Set<int> intendedWeekdays,
) {
  var scheduled = 0;
  var done = 0;
  for (var day = addDays(todayDay, 1); day.compareTo(endDay) <= 0; day = addDays(day, 1)) {
    switch (schedule) {
      case _WhatIfSchedule.change:
        if (intendedWeekdays.contains(weekdayOf(day)) &&
            !isPausedDay(habit, day)) {
          scheduled++;
          done++;
        }
      case _WhatIfSchedule.keep:
        if (isScheduledDay(habit, day)) {
          scheduled++;
          if (intendedWeekdays.contains(weekdayOf(day))) done++;
        }
      case _WhatIfSchedule.observed:
        break;
    }
  }
  return (scheduled: scheduled, done: done);
}

HabitWhatIfScenario _scenario(
  HabitInfo habit,
  Map<String, int> logsByDay,
  String startDay,
  String todayDay,
  String endDay,
  _WhatIfSchedule schedule,
  Set<int> intendedWeekdays,
) {
  final series = <double?>[
    for (var day = todayDay; day.compareTo(endDay) <= 0; day = addDays(day, 1))
      _strengthAt(
        habit,
        logsByDay,
        startDay,
        todayDay,
        day,
        schedule,
        intendedWeekdays,
      ),
  ];
  final counts = _horizonCounts(
    habit,
    todayDay,
    endDay,
    schedule,
    intendedWeekdays,
  );
  return HabitWhatIfScenario(
    endStrength: series.last?.round(),
    completion: counts.scheduled == 0
        ? null
        : counts.done / counts.scheduled,
    // No missed scheduled day means the streak is never broken; a habit
    // with no scheduled days in the horizon trivially holds.
    streakHolds: counts.done == counts.scheduled,
    series: series,
  );
}

/// Computes both what-if scenarios for [habit] at [daysPerWeek] intended
/// days over [weeks] weeks, ending [weeks]*7 days after [todayDay].
///
/// Returns null when the habit has no countable history yet (no start day,
/// or the start day is still in the future) — the card shows an honest
/// note instead of a made-up projection.
HabitWhatIfResult? computeHabitWhatIf({
  required HabitInfo habit,
  required Map<String, int> logsByDay,
  required String todayDay,
  required int daysPerWeek,
  required int weeks,
}) {
  final startDay = habitStartDay(habit, logsByDay);
  if (startDay == null || startDay.compareTo(todayDay) > 0) return null;

  final intended = habitWhatIfIntendedWeekdays(daysPerWeek);
  final endDay = addDays(todayDay, weeks * 7);
  final windowStart = addDays(todayDay, -(habitStrengthWindowDays - 1));

  final past = <double?>[
    for (var day = windowStart; day.compareTo(todayDay) <= 0; day = addDays(day, 1))
      _strengthAt(
        habit,
        logsByDay,
        startDay,
        todayDay,
        day,
        _WhatIfSchedule.observed,
        intended,
      ),
  ];

  return HabitWhatIfResult(
    strengthNow: habitStrength(habit, logsByDay, todayDay),
    past: past,
    change: _scenario(
      habit,
      logsByDay,
      startDay,
      todayDay,
      endDay,
      _WhatIfSchedule.change,
      intended,
    ),
    keep: _scenario(
      habit,
      logsByDay,
      startDay,
      todayDay,
      endDay,
      _WhatIfSchedule.keep,
      intended,
    ),
    endDay: endDay,
  );
}
