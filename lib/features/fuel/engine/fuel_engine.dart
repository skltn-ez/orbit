/// Pure-Dart fuel engine — calorie totals, averages, on-target days and
/// weight trend helpers.
///
/// No Flutter imports, no drift/DB imports. Inputs are plain [FoodEntryInfo]
/// / [WeightEntryInfo] values; callers adapt drift rows. All day math uses
/// 'YYYY-MM-DD' day keys in Asia/Kathmandu (see docs/phase3/SPEC.md).
library;

import '../../../core/time/kathmandu_day.dart';

/// Snapshot of the food-entry fields the engine needs.
class FoodEntryInfo {
  const FoodEntryInfo({
    required this.day,
    required this.meal,
    required this.name,
    required this.kcal,
    this.proteinG,
    this.carbsG,
    this.fatG,
  });

  /// 'YYYY-MM-DD' in Kathmandu time.
  final String day;

  /// 'breakfast' | 'lunch' | 'snack' | 'dinner'.
  final String meal;
  final String name;

  /// Calories, integer.
  final int kcal;
  final double? proteinG;
  final double? carbsG;
  final double? fatG;
}

/// Snapshot of one weigh-in.
class WeightEntryInfo {
  const WeightEntryInfo({required this.day, required this.weightGrams});

  /// 'YYYY-MM-DD' in Kathmandu time.
  final String day;

  /// Grams (integer — no float drift).
  final int weightGrams;
}

/// Per-day calorie rollup for the kcal card.
class KcalDayStats {
  const KcalDayStats({
    required this.eaten,
    required this.target,
    required this.remaining,
  });

  /// Sum of kcal logged that day.
  final int eaten;

  /// Daily target, or null when unset.
  final int? target;

  /// target - eaten; negative means over. Null when no target.
  final int? remaining;
}

/// One point of a weight series.
class WeightPoint {
  const WeightPoint({required this.day, required this.weightGrams});

  final String day;
  final int weightGrams;
}

// ---------------------------------------------------------------------------
// Day-key helpers (same conventions as the habits engine)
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

/// Inclusive day walk from [fromDay] to [toDay]. Empty when from > to.
Iterable<String> dayRange(String fromDay, String toDay) sync* {
  for (var d = fromDay; d.compareTo(toDay) <= 0; d = addDays(d, 1)) {
    yield d;
  }
}

// ---------------------------------------------------------------------------
// Calories
// ---------------------------------------------------------------------------

/// Calorie rollup for one day. [targetKcal] is the profile target (null =
/// no target set — remaining is then null too).
KcalDayStats kcalForDay(
  List<FoodEntryInfo> entries,
  String day, {
  int? targetKcal,
}) {
  var eaten = 0;
  for (final e in entries) {
    if (e.day == day) eaten += e.kcal;
  }
  return KcalDayStats(
    eaten: eaten,
    target: targetKcal,
    remaining: targetKcal == null ? null : targetKcal - eaten,
  );
}

/// Mean kcal per logged day in [fromDay]..[toDay] (inclusive). Only days
/// that actually have entries count — unlogged days are NOT zero. Days
/// after [todayDay] are ignored. Returns null when no day in range has
/// entries.
double? averageKcal(
  List<FoodEntryInfo> entries,
  String fromDay,
  String toDay,
  String todayDay,
) {
  final byDay = <String, int>{};
  for (final e in entries) {
    if (e.day.compareTo(todayDay) > 0) continue;
    if (e.day.compareTo(fromDay) < 0 || e.day.compareTo(toDay) > 0) continue;
    byDay[e.day] = (byDay[e.day] ?? 0) + e.kcal;
  }
  if (byDay.isEmpty) return null;
  var sum = 0;
  for (final v in byDay.values) {
    sum += v;
  }
  return sum / byDay.length;
}

/// How many days in [fromDay]..[toDay] (≤ today) had entries within
/// ±10% of [targetKcal]. Boundary is inclusive: exactly 10% over or under
/// counts as on target.
int onTargetDays(
  List<FoodEntryInfo> entries,
  int targetKcal,
  String fromDay,
  String toDay,
  String todayDay,
) {
  final byDay = <String, int>{};
  for (final e in entries) {
    if (e.day.compareTo(todayDay) > 0) continue;
    if (e.day.compareTo(fromDay) < 0 || e.day.compareTo(toDay) > 0) continue;
    byDay[e.day] = (byDay[e.day] ?? 0) + e.kcal;
  }
  final tolerance = targetKcal * 0.10;
  var count = 0;
  for (final kcal in byDay.values) {
    if ((kcal - targetKcal).abs() <= tolerance) count++;
  }
  return count;
}

// ---------------------------------------------------------------------------
// Weight
// ---------------------------------------------------------------------------

/// Most recent weigh-in overall, or null when there are none.
WeightEntryInfo? latestWeight(List<WeightEntryInfo> entries) {
  WeightEntryInfo? best;
  for (final e in entries) {
    if (best == null || e.day.compareTo(best.day) > 0) best = e;
  }
  return best;
}

/// Most recent weigh-in on or before [day], or null.
WeightEntryInfo? weightOnOrBefore(List<WeightEntryInfo> entries, String day) {
  WeightEntryInfo? best;
  for (final e in entries) {
    if (e.day.compareTo(day) > 0) continue;
    if (best == null || e.day.compareTo(best.day) > 0) best = e;
  }
  return best;
}

/// Half-window (in days) for the "near that day" weigh-in lookup used by
/// [weightChangeGrams]. Documented in SPEC: ±3 days.
const int weightNearWindowDays = 3;

/// Weight change in grams: latest weigh-in minus the weigh-in nearest to
/// `todayDay - daysAgo` within ±[weightNearWindowDays] days. Nearest day
/// distance wins; ties go to the earlier day. Null when either side is
/// missing. Positive = gained weight.
int? weightChangeGrams(
  List<WeightEntryInfo> entries,
  String todayDay,
  int daysAgo,
) {
  final latest = latestWeight(entries);
  if (latest == null) return null;
  final refDay = addDays(todayDay, -daysAgo);

  WeightEntryInfo? nearest;
  var nearestDist = weightNearWindowDays + 1;
  for (final e in entries) {
    final dist = _dayDistance(e.day, refDay);
    if (dist > weightNearWindowDays) continue;
    if (dist < nearestDist ||
        (dist == nearestDist &&
            nearest != null &&
            e.day.compareTo(nearest.day) < 0)) {
      nearest = e;
      nearestDist = dist;
    }
  }
  if (nearest == null) return null;
  return latest.weightGrams - nearest.weightGrams;
}

int _dayDistance(String a, String b) {
  final da = _dateOf(a);
  final db = _dateOf(b);
  return (DateTime(da.year, da.month, da.day)
              .difference(DateTime(db.year, db.month, db.day))
              .inDays)
          .abs();
}

/// Weigh-ins in [fromDay]..[toDay] inclusive, sorted by day ascending.
List<WeightPoint> weightSeries(
  List<WeightEntryInfo> entries,
  String fromDay,
  String toDay,
) {
  final points = [
    for (final e in entries)
      if (e.day.compareTo(fromDay) >= 0 && e.day.compareTo(toDay) <= 0)
        WeightPoint(day: e.day, weightGrams: e.weightGrams),
  ]..sort((a, b) => a.day.compareTo(b.day));
  return points;
}

/// Trailing [window]-point moving average aligned to [series] (same
/// length). Each value averages up to [window] points ending at that
/// index — early points average fewer. Null only when the series is
/// empty at that position (never happens for valid indices; kept nullable
/// for chart convenience).
List<double?> movingAverageGrams(List<WeightPoint> series, {int window = 7}) {
  return [
    for (var i = 0; i < series.length; i++)
      () {
        final start = i - window + 1 < 0 ? 0 : i - window + 1;
        var sum = 0;
        for (var j = start; j <= i; j++) {
          sum += series[j].weightGrams;
        }
        return sum / (i - start + 1);
      }(),
  ];
}

/// Min and max weight in grams over [series]; both null when empty.
({int? minGrams, int? maxGrams}) minMaxGrams(List<WeightPoint> series) {
  if (series.isEmpty) return (minGrams: null, maxGrams: null);
  var min = series.first.weightGrams;
  var max = series.first.weightGrams;
  for (final p in series) {
    if (p.weightGrams < min) min = p.weightGrams;
    if (p.weightGrams > max) max = p.weightGrams;
  }
  return (minGrams: min, maxGrams: max);
}

// ---------------------------------------------------------------------------
// kg <-> grams display/parsing helpers (UI boundary, still pure Dart)
// ---------------------------------------------------------------------------

/// Valid weight range in kg (inclusive), per SPEC.
const double minWeightKg = 20.0;
const double maxWeightKg = 300.0;

/// Parses user input like "72.4" or "72,4" into grams. Returns null when
/// the text is not a number or outside [minWeightKg]..[maxWeightKg].
int? parseWeightKg(String text) {
  final normalized = text.trim().replaceAll(',', '.');
  final kg = double.tryParse(normalized);
  if (kg == null || kg < minWeightKg || kg > maxWeightKg) return null;
  return (kg * 1000).round();
}

/// Formats grams as kg with one decimal: 72400 -> "72.4".
String formatWeightKg(int grams) => (grams / 1000).toStringAsFixed(1);
