/// Pure-Dart habits engine — streaks, completion rates, strength and
/// heatmaps.
///
/// No Flutter imports, no drift/DB imports. Inputs are plain [HabitInfo] /
/// [HabitLogInfo] values; callers adapt drift rows. All day math uses
/// 'YYYY-MM-DD' day keys in Asia/Kathmandu (see docs/phase2/SPEC.md and
/// docs/phase2/STRENGTH.md).
library;

import 'dart:math' as math;

import '../../../core/time/kathmandu_day.dart';
import '../../../core/time/week_start.dart';

/// Snapshot of the habit fields the engine needs.
class HabitInfo {
  const HabitInfo({
    required this.id,
    required this.kind,
    required this.scheduleMask,
    this.target,
    this.createdAtMs,
    this.archivedAtMs,
    this.hasSteps = false,
    this.pausedFrom,
    this.pausedUntil,
  });

  final int id;

  /// 'check' | 'count' | 'duration'.
  final String kind;

  /// Goal amount for count/duration; null for check.
  final int? target;

  /// Weekday bitmask: Mon=1, Tue=2, Wed=4, Thu=8, Fri=16, Sat=32, Sun=64.
  final int scheduleMask;

  /// UTC ms when the habit was created (null = unknown).
  final int? createdAtMs;

  /// UTC ms when archived (null = active). Archived habits still compute
  /// their own stats; aggregates must exclude them.
  final int? archivedAtMs;

  /// True for a "steps" habit — `kind` is still 'count' and [target] is the
  /// number of active steps (docs/phase8/SPEC.md). Steps habits are the only
  /// ones that earn partial credit for completion %; a plain count habit keeps
  /// its all-or-nothing completion rate.
  final bool hasSteps;

  /// Pause window as Kathmandu 'YYYY-MM-DD' day keys, both inclusive.
  /// Null = not paused. A paused day never counts (DECISIONS #36).
  final String? pausedFrom;
  final String? pausedUntil;
}

/// One day's logged value for a habit.
class HabitLogInfo {
  const HabitLogInfo({required this.day, required this.value});

  /// 'YYYY-MM-DD' in Kathmandu time.
  final String day;
  final int value;
}

/// One heatmap cell. [intensity] is null for unscheduled or future days
/// (UI should dim those); otherwise 0..3 per the SPEC thresholds.
class HeatmapCell {
  const HeatmapCell({required this.day, required this.intensity});

  final String day;
  final int? intensity;
}

/// Stats bundle returned by [computeHabitStats].
class HabitStats {
  const HabitStats({
    required this.currentStreak,
    required this.bestStreak,
    required this.todayDone,
    required this.todayScheduled,
    required this.completion7d,
    required this.completion30d,
    required this.strength,
  });

  final int currentStreak;
  final int bestStreak;

  /// Today is a scheduled day AND its target was met.
  final bool todayDone;

  /// Today falls on the habit's schedule at all.
  final bool todayScheduled;

  /// Fraction (0..1) of scheduled days done in the last 7 / 30 days,
  /// counting today. Null when the window holds no scheduled days.
  final double? completion7d;
  final double? completion30d;

  /// Decayed completion score 0..100 over the last
  /// [habitStrengthWindowDays] scheduled days; null when nothing counts.
  final int? strength;
}

// ---------------------------------------------------------------------------
// Day-key helpers (calendar math only — immune to device time zones/DST)
// ---------------------------------------------------------------------------

DateTime _dateOf(String dayKey) => KathmanduDay.fromDayKey(dayKey)!;

String _keyOf(DateTime d) {
  final m = d.month.toString().padLeft(2, '0');
  final day = d.day.toString().padLeft(2, '0');
  return '${d.year}-$m-$day';
}

/// Adds [n] calendar days to a 'YYYY-MM-DD' key (n may be negative).
String addDays(String dayKey, int n) {
  final d = _dateOf(dayKey);
  return _keyOf(DateTime(d.year, d.month, d.day + n));
}

/// Weekday of a day key: Mon=1 … Sun=7 (DateTime.weekday convention).
int weekdayOf(String dayKey) => _dateOf(dayKey).weekday;

/// Monday of the week containing [dayKey].
String mondayOfWeek(String dayKey) => addDays(dayKey, -(weekdayOf(dayKey) - 1));

// ---------------------------------------------------------------------------
// Public API
// ---------------------------------------------------------------------------

/// Is [value] enough for [habit] on a given day?
/// check -> value >= 1; count/duration -> value >= target (no target = never).
bool habitDayDone(HabitInfo habit, int value) {
  if (habit.kind == 'check') return value >= 1;
  final target = habit.target;
  if (target == null) return false;
  return value >= target;
}

/// The day's credit, 0..1, for completion % and strength.
///
/// A steps habit earns `min(value / target, 1)` (2 of 4 = 0.5); every other
/// kind is credited only when the day is actually done (DECISION: partial
/// days count in the statistics, the streak needs a full day).
double habitDayCredit(HabitInfo habit, int value) {
  if (habitDayDone(habit, value)) return 1;
  if (!habit.hasSteps) return 0;
  final target = habit.target;
  if (target == null || target <= 0 || value <= 0) return 0;
  final fraction = value / target;
  return fraction > 1 ? 1 : fraction;
}

/// Is [dayKey] inside the habit pause window? Paused days do not count (DECISIONS #36).
bool isPausedDay(HabitInfo habit, String dayKey) {
  final from = habit.pausedFrom;
  final until = habit.pausedUntil;
  if (from == null && until == null) return false;
  if (from != null && dayKey.compareTo(from) < 0) return false;
  if (until != null && dayKey.compareTo(until) > 0) return false;
  return true;
}

/// Is [dayKey] a scheduled day for [habit]?
bool isScheduledDay(HabitInfo habit, String dayKey) {
  final bit = 1 << (weekdayOf(dayKey) - 1);
  return (habit.scheduleMask & bit) != 0 && !isPausedDay(habit, dayKey);
}

/// First day the habit can count: earliest of its creation day and its
/// first log day. Null when neither exists (brand-new habit, no logs).
///
/// The one place this rule lives (DECISIONS #14) — other features (e.g. the
/// insights engine) clamp their windows with this instead of re-deriving it.
String? habitStartDay(HabitInfo habit, Map<String, int> logsByDay) {
  String? start;
  final createdMs = habit.createdAtMs;
  if (createdMs != null) {
    start = KathmanduDay.dayKey(
      DateTime.fromMillisecondsSinceEpoch(createdMs, isUtc: true),
    );
  }
  if (logsByDay.isNotEmpty) {
    final firstLog = logsByDay.keys.reduce(
      (a, b) => a.compareTo(b) <= 0 ? a : b,
    );
    if (start == null || firstLog.compareTo(start) < 0) start = firstLog;
  }
  return start;
}

/// Whether [dayKey] counts as done for streak/rate purposes: it must be on
/// or after the start day, scheduled, logged, and meet the target.
bool _countsDone(
  HabitInfo habit,
  Map<String, int> logsByDay,
  String? startDay,
  String dayKey,
  String todayDay,
) {
  if (dayKey.compareTo(todayDay) > 0) return false;
  if (startDay != null && dayKey.compareTo(startDay) < 0) return false;
  if (!isScheduledDay(habit, dayKey) || isPausedDay(habit, dayKey)) {
    return false;
  }
  final value = logsByDay[dayKey];
  if (value == null) return false;
  return habitDayDone(habit, value);
}

/// Current and best streaks in scheduled days.
///
/// Anchor: today if it is scheduled and done; otherwise the most recent
/// scheduled day before today. Days after the anchor that were scheduled
/// but not yet done (i.e. today pending) do not break the streak.
({int current, int best}) habitStreaks(
  HabitInfo habit,
  Map<String, int> logsByDay,
  String todayDay,
) {
  final startDay = habitStartDay(habit, logsByDay);
  if (startDay == null || startDay.compareTo(todayDay) > 0) {
    return (current: 0, best: 0);
  }

  bool done(String day) =>
      _countsDone(habit, logsByDay, startDay, day, todayDay);

  // Best streak: longest run of done scheduled days in [startDay, today].
  var best = 0;
  var run = 0;
  for (var d = startDay; d.compareTo(todayDay) <= 0; d = addDays(d, 1)) {
    if (!isScheduledDay(habit, d)) continue;
    if (done(d)) {
      run++;
      if (run > best) best = run;
    } else {
      run = 0;
    }
  }

  // Current streak: anchor on the reference scheduled day, then count back
  // over consecutive done scheduled days.
  String? anchor;
  if (isScheduledDay(habit, todayDay) && done(todayDay)) {
    anchor = todayDay;
  } else {
    var d = addDays(todayDay, -1);
    while (d.compareTo(startDay) >= 0) {
      if (isScheduledDay(habit, d)) {
        anchor = d;
        break;
      }
      d = addDays(d, -1);
    }
  }

  var current = 0;
  if (anchor != null) {
    var d = anchor;
    while (d.compareTo(startDay) >= 0) {
      if (isScheduledDay(habit, d)) {
        if (!done(d)) break;
        current++;
      }
      // Unscheduled days are skipped — they neither count nor break.
      d = addDays(d, -1);
    }
  }

  return (current: current, best: best);
}

/// Scheduled and done day counts in [fromDay]..[toDay] inclusive.
///
/// Future days are ignored, days before the habit's start day never count,
/// and today counts only when already done — a pending today is left out of
/// both numbers (DECISIONS #16). The counters behind [completionRate],
/// shared with the insights engine so aggregates reuse the same rule.
({int scheduled, int done}) habitCompletionCounts(
  HabitInfo habit,
  Map<String, int> logsByDay,
  String fromDay,
  String toDay,
  String todayDay,
) {
  final startDay = habitStartDay(habit, logsByDay);
  var scheduled = 0;
  var doneCount = 0;
  for (var d = fromDay; d.compareTo(toDay) <= 0; d = addDays(d, 1)) {
    if (d.compareTo(todayDay) > 0) break;
    if (startDay != null && d.compareTo(startDay) < 0) continue;
    if (!isScheduledDay(habit, d)) continue;
    final isDone = _countsDone(habit, logsByDay, startDay, d, todayDay);
    if (d == todayDay && !isDone) continue; // today pending: out of both
    scheduled++;
    if (isDone) doneCount++;
  }
  return (scheduled: scheduled, done: doneCount);
}

/// Fraction (0..1) of scheduled days done in [fromDay]..[toDay] inclusive.
/// Future days are ignored, and today counts only when already done — a
/// pending today is left out of both numbers. Null when the range holds
/// zero scheduled days.
double? completionRate(
  HabitInfo habit,
  Map<String, int> logsByDay,
  String fromDay,
  String toDay,
  String todayDay,
) {
  // Steps habits are credit-based: 2 of 4 today is half a day, and two half
  // days are worth one full day. Everything else stays all-or-nothing.
  if (habit.hasSteps) {
    return _stepsCompletionRate(habit, logsByDay, fromDay, toDay, todayDay);
  }
  final counts = habitCompletionCounts(
    habit,
    logsByDay,
    fromDay,
    toDay,
    todayDay,
  );
  if (counts.scheduled == 0) return null;
  return counts.done / counts.scheduled;
}

/// [completionRate] for a steps habit: the sum of daily credits over the
/// scheduled days in the window, with the same window rules as
/// [habitCompletionCounts] (future days ignored, days before the start day
/// skipped, a pending today out of both numbers — DECISIONS #16).
double? _stepsCompletionRate(
  HabitInfo habit,
  Map<String, int> logsByDay,
  String fromDay,
  String toDay,
  String todayDay,
) {
  final startDay = habitStartDay(habit, logsByDay);
  var scheduled = 0;
  var credit = 0.0;
  for (var d = fromDay; d.compareTo(toDay) <= 0; d = addDays(d, 1)) {
    if (d.compareTo(todayDay) > 0) break;
    if (startDay != null && d.compareTo(startDay) < 0) continue;
    if (!isScheduledDay(habit, d)) continue;
    final dayCredit = habitDayCredit(habit, logsByDay[d] ?? 0);
    if (d == todayDay && dayCredit < 1) continue; // today pending: out of both
    scheduled++;
    credit += dayCredit;
  }
  if (scheduled == 0) return null;
  return credit / scheduled;
}

/// Heatmap cells aligned to weeks, ending today.
///
/// Covers the `weeks` most recent weeks: complete past weeks plus the
/// current week up to and including today. [firstWeekday] is the user's
/// Week starts choice (DateTime.weekday, Mon=1 default). Intensity per
/// SPEC: null = unscheduled/future/before habit start; 0 = scheduled not
/// done; 1..2 = partial (count/duration); 3 = done.
List<HeatmapCell> habitHeatmap(
  HabitInfo habit,
  Map<String, int> logsByDay,
  String todayDay, {
  int weeks = 12,
  int firstWeekday = 1,
}) {
  final startDay = habitStartDay(habit, logsByDay);
  final thisWeekStart = startOfWeekKey(todayDay, firstWeekday);
  final firstDay = addDays(thisWeekStart, -(weeks - 1) * 7);

  int? intensityFor(String day) {
    if (day.compareTo(todayDay) > 0) return null;
    if (startDay != null && day.compareTo(startDay) < 0) return null;
    if (!isScheduledDay(habit, day)) return null;
    final value = logsByDay[day];
    if (value == null || value <= 0) return 0;
    if (habitDayDone(habit, value)) return 3;
    final target = habit.target;
    if (habit.kind == 'check' || target == null || target <= 0) return 0;
    final fraction = value / target;
    return fraction < 0.5 ? 1 : 2;
  }

  return [
    for (var d = firstDay; d.compareTo(todayDay) <= 0; d = addDays(d, 1))
      HeatmapCell(day: d, intensity: intensityFor(d)),
  ];
}

/// How far back [habitStrength] looks, today included.
const int habitStrengthWindowDays = 90;

/// A day's weight halves every this many days: `0.5 ^ (age / 12)`.
const int habitStrengthHalfLifeDays = 12;

/// Whole calendar days from [fromDay] to [toDay] (negative when earlier).
int _daysBetween(String fromDay, String toDay) {
  final a = _dateOf(fromDay);
  final b = _dateOf(toDay);
  return DateTime.utc(
    b.year,
    b.month,
    b.day,
  ).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
}

/// The day's value for strength: 1 when done, partial credit for
/// count/duration, 0 otherwise.
double _strengthValue(
  HabitInfo habit,
  Map<String, int> logsByDay,
  String day,
  bool done,
) {
  if (done) return 1;
  // Steps habits share the completion rule: min(value / target, 1).
  if (habit.hasSteps) return habitDayCredit(habit, logsByDay[day] ?? 0);
  final value = logsByDay[day];
  if (value == null || value <= 0) return 0;
  if (habit.kind == 'check') return 0;
  final target = habit.target;
  if (target == null || target <= 0) return 0;
  final fraction = value / target;
  return fraction > 1 ? 1 : fraction;
}

/// Habit strength: a 0..100 score that rewards consistency without resetting
/// to zero on one bad day. Recent days matter more ([habitStrengthHalfLifeDays]),
/// partial count/duration days earn partial credit, and a pending today is
/// left out of the window entirely. Null when no day counts.
///
/// Rule: docs/phase2/STRENGTH.md.
int? habitStrength(
  HabitInfo habit,
  Map<String, int> logsByDay,
  String todayDay,
) {
  final startDay = habitStartDay(habit, logsByDay);
  if (startDay == null || startDay.compareTo(todayDay) > 0) return null;

  final windowStart = addDays(todayDay, -(habitStrengthWindowDays - 1));
  final from = startDay.compareTo(windowStart) > 0 ? startDay : windowStart;

  var weightSum = 0.0;
  var weightedSum = 0.0;
  for (var day = from; day.compareTo(todayDay) <= 0; day = addDays(day, 1)) {
    if (!isScheduledDay(habit, day)) continue;
    final done = _countsDone(habit, logsByDay, startDay, day, todayDay);
    // A pending today is out of the window: it neither helps nor hurts.
    if (day == todayDay && !done) continue;
    final age = _daysBetween(day, todayDay);
    final weight = math.pow(0.5, age / habitStrengthHalfLifeDays).toDouble();
    weightSum += weight;
    weightedSum += weight * _strengthValue(habit, logsByDay, day, done);
  }
  if (weightSum == 0) return null;
  return (100 * weightedSum / weightSum).round();
}

/// Convenience bundle: streaks + today flags + 7d/30d completion + strength.
HabitStats computeHabitStats(
  HabitInfo habit,
  Map<String, int> logsByDay,
  String todayDay,
) {
  final streaks = habitStreaks(habit, logsByDay, todayDay);
  final todayValue = logsByDay[todayDay];
  return HabitStats(
    currentStreak: streaks.current,
    bestStreak: streaks.best,
    todayDone:
        isScheduledDay(habit, todayDay) &&
        todayValue != null &&
        habitDayDone(habit, todayValue),
    todayScheduled: isScheduledDay(habit, todayDay),
    completion7d: completionRate(
      habit,
      logsByDay,
      addDays(todayDay, -6),
      todayDay,
      todayDay,
    ),
    completion30d: completionRate(
      habit,
      logsByDay,
      addDays(todayDay, -29),
      todayDay,
      todayDay,
    ),
    strength: habitStrength(habit, logsByDay, todayDay),
  );
}
