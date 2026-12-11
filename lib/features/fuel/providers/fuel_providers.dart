import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/kathmandu_day.dart';
import '../../fuel/data/fuel_repository.dart';
import '../../profile/data/profile_repository.dart';
import '../engine/fuel_engine.dart';

export '../engine/fuel_engine.dart'
    show
        FoodEntryInfo,
        WeightEntryInfo,
        KcalDayStats,
        WeightPoint,
        addDays,
        formatWeightKg,
        maxWeightKg,
        minWeightKg,
        parseWeightKg;

FoodEntryInfo _foodInfo(FoodEntry e) => FoodEntryInfo(
  day: e.day,
  meal: e.meal,
  name: e.name,
  kcal: e.kcal,
  proteinG: e.proteinG,
  carbsG: e.carbsG,
  fatG: e.fatG,
);

WeightEntryInfo _weightInfo(WeightEntry e) =>
    WeightEntryInfo(day: e.day, weightGrams: e.weightGrams);

/// Combines two watch streams "latest of each": emits [combine] whenever
/// either stream emits, once both have produced a value. Same pattern as
/// `habit_providers._combineLatest` — drift watch streams never complete,
/// so `Stream.asyncExpand` would stall (DECISIONS #18).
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

/// Trailing 7-day mean per weigh-in, aligned to [series]: for each point,
/// the mean of the weigh-ins whose day falls in the [days] calendar days
/// ending on it. Days without a weigh-in are skipped, never counted as zero
/// (DECISIONS #22). Null only for an empty window, which cannot happen for
/// a valid point.
List<double?> calendarAverageGrams(List<WeightPoint> series, {int days = 7}) {
  return [
    for (final p in series)
      () {
        final from = addDays(p.day, -(days - 1));
        var sum = 0;
        var n = 0;
        for (final q in series) {
          if (q.day.compareTo(from) >= 0 && q.day.compareTo(p.day) <= 0) {
            sum += q.weightGrams;
            n++;
          }
        }
        return n == 0 ? null : sum / n;
      }(),
  ];
}

/// The single-row profile (body stats + daily targets).
final profileProvider = StreamProvider<ProfileData?>(
  (ref) => ref.watch(profileRepositoryProvider).watchProfile(),
);

/// Everything the Fuel tab needs for one selected day.
class FuelDay {
  const FuelDay({
    required this.entries,
    required this.eatenKcal,
    required this.kcalTarget,
    required this.proteinTargetG,
    required this.weight,
  });

  /// That day's food entries, newest first.
  final List<FoodEntry> entries;

  /// Sum of kcal for the day.
  final int eatenKcal;

  /// Daily calorie target (null = unset).
  final int? kcalTarget;

  /// Daily protein target in grams (null = unset).
  final int? proteinTargetG;

  /// That day's weigh-in, or null.
  final WeightEntry? weight;
}

/// Food entries + profile + weigh-ins combined for [day].
final fuelDayProvider = StreamProvider.family<FuelDay, String>((ref, day) {
  final fuel = ref.watch(fuelRepositoryProvider);
  final profile = ref.watch(profileRepositoryProvider);
  return _combineLatest(
    fuel.watchFoodEntries(day: day),
    _combineLatest(
      profile.watchProfile(),
      fuel.watchWeightEntries(),
      (p, weights) => (profile: p, weights: weights),
    ),
    (entries, aux) {
      final p = aux.profile;
      final stats = kcalForDay(
        [for (final e in entries) _foodInfo(e)],
        day,
        targetKcal: p?.kcalTarget,
      );
      WeightEntry? weight;
      for (final w in aux.weights) {
        if (w.day == day) {
          weight = w;
          break;
        }
      }
      return FuelDay(
        entries: entries,
        eatenKcal: stats.eaten,
        kcalTarget: stats.target,
        proteinTargetG: p?.proteinTargetG,
        weight: weight,
      );
    },
  );
});

/// One day of the 7-day strip.
class FuelStripDay {
  const FuelStripDay({
    required this.day,
    required this.hasEntries,
    required this.onTarget,
  });

  final String day;

  /// True when at least one food entry exists for [day].
  final bool hasEntries;

  /// Whether the day is within the ±10% window of the kcal target. Null
  /// when no target is set or the day has no entries.
  final bool? onTarget;
}

/// Trailing-window stats for the kcal card strip: 7-day average and
/// on-target day counts over 7 and 30 days, relative to today.
class FuelWeekStats {
  const FuelWeekStats({
    required this.averageKcal7d,
    required this.onTargetDays7d,
    required this.onTargetDays30d,
    required this.strip7d,
  });

  /// The last 7 days, oldest first, ending today.
  final List<FuelStripDay> strip7d;

  /// Mean kcal over days that had entries in the last 7 days; null when
  /// none.
  final double? averageKcal7d;

  /// Days within ±10% of target in the last 7 / 30 days (0 when no target).
  final int onTargetDays7d;
  final int onTargetDays30d;
}

final fuelWeekStatsProvider = StreamProvider<FuelWeekStats>((ref) {
  final fuel = ref.watch(fuelRepositoryProvider);
  final profile = ref.watch(profileRepositoryProvider);
  final clock = ref.watch(clockProvider);
  return _combineLatest(
    fuel.watchFoodEntries(),
    profile.watchProfile(),
    (entries, p) {
      final today = KathmanduDay.dayKey(clock());
      final infos = [for (final e in entries) _foodInfo(e)];
      final target = p?.kcalTarget;
      final strip = [
        for (var i = 6; i >= 0; i--) () {
          final day = addDays(today, -i);
          final has = infos.any((e) => e.day == day);
          return FuelStripDay(
            day: day,
            hasEntries: has,
            onTarget: target == null || !has
                ? null
                : onTargetDays(infos, target, day, day, today) == 1,
          );
        }(),
      ];
      return FuelWeekStats(
        strip7d: strip,
        averageKcal7d: averageKcal(infos, addDays(today, -6), today, today),
        onTargetDays7d: target == null
            ? 0
            : onTargetDays(infos, target, addDays(today, -6), today, today),
        onTargetDays30d: target == null
            ? 0
            : onTargetDays(
                infos,
                target,
                addDays(today, -29),
                today,
                today,
              ),
      );
    },
  );
});

/// Weight trend bundle for the weight card + history screen.
class WeightDashboard {
  const WeightDashboard({
    required this.latest,
    required this.change7dGrams,
    required this.change30dGrams,
    required this.series30d,
    required this.min30dGrams,
    required this.max30dGrams,
  });

  final WeightEntryInfo? latest;
  final int? change7dGrams;
  final int? change30dGrams;

  /// Daily weigh-ins over the last 30 days, ascending.
  final List<WeightPoint> series30d;
  final int? min30dGrams;
  final int? max30dGrams;
}

final weightDashboardProvider = StreamProvider<WeightDashboard>((ref) {
  final fuel = ref.watch(fuelRepositoryProvider);
  final clock = ref.watch(clockProvider);
  return fuel.watchWeightEntries().map((entries) {
    final infos = [for (final e in entries) _weightInfo(e)];
    final today = KathmanduDay.dayKey(clock());
    final series = weightSeries(infos, addDays(today, -29), today);
    final mm = minMaxGrams(series);
    return WeightDashboard(
      latest: latestWeight(infos),
      change7dGrams: weightChangeGrams(infos, today, 7),
      change30dGrams: weightChangeGrams(infos, today, 30),
      series30d: series,
      min30dGrams: mm.minGrams,
      max30dGrams: mm.maxGrams,
    );
  });
});

/// Raw weigh-ins, newest day first (weight history screen).
final allWeightEntriesProvider = StreamProvider<List<WeightEntry>>(
  (ref) => ref.watch(fuelRepositoryProvider).watchWeightEntries(),
);

/// Up to 8 distinct recent food entries for one-tap re-add. Distinct by
/// (meal, name, kcal); input is newest-first so the first occurrence of
/// each key wins.
final recentFoodsProvider = StreamProvider<List<FoodEntry>>((ref) {
  final fuel = ref.watch(fuelRepositoryProvider);
  return fuel.watchFoodEntries().map((entries) {
    final seen = <String>{};
    final result = <FoodEntry>[];
    for (final e in entries) {
      final key = '${e.meal}|${e.name}|${e.kcal}';
      if (seen.add(key)) result.add(e);
      if (result.length == 8) break;
    }
    return result;
  });
});
