import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/features/fuel/data/fuel_repository.dart';
import 'package:orbit/features/fuel/engine/fuel_engine.dart' show WeightPoint;
import 'package:orbit/features/fuel/providers/fuel_providers.dart';
import 'package:orbit/features/profile/data/profile_repository.dart';

/// Fixed instant: 2026-03-10 18:16 UTC = 2026-03-11 00:01 NPT (Wednesday).
void main() {
  final fixedInstant = DateTime.utc(2026, 3, 10, 18, 16);
  const today = '2026-03-11';

  late AppDatabase db;
  late ProviderContainer container;
  late FuelRepository fuel;
  late ProfileRepository profile;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(() => fixedInstant),
      ],
    );
    fuel = container.read(fuelRepositoryProvider);
    profile = container.read(profileRepositoryProvider);
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  test('profileProvider emits null then the saved row', () async {
    final sub = container.listen(profileProvider, (_, _) {});
    addTearDown(sub.close);
    expect(container.read(profileProvider).value, isNull);

    await profile.saveProfile(kcalTarget: 2000, name: 'Skltn');
    await pumpEventQueue();
    final p = container.read(profileProvider).value!;
    expect(p.kcalTarget, 2000);
    expect(p.name, 'Skltn');
  });

  test('fuelDayProvider combines entries, target and weigh-in', () async {
    final sub = container.listen(fuelDayProvider(today), (_, _) {});
    addTearDown(sub.close);

    await profile.saveProfile(kcalTarget: 2000);
    await fuel.addFoodEntry(
      day: today,
      meal: 'breakfast',
      name: 'Poha',
      kcal: 350,
    );
    await fuel.addFoodEntry(
      day: today,
      meal: 'lunch',
      name: 'Dal bhat',
      kcal: 650,
    );
    await fuel.addFoodEntry(
      day: '2026-03-10',
      meal: 'dinner',
      name: 'Old',
      kcal: 999,
    );
    await fuel.upsertWeightEntry(day: today, weightGrams: 72400);
    await pumpEventQueue();

    final day = container.read(fuelDayProvider(today)).value!;
    expect(day.entries, hasLength(2));
    expect(day.entries.first.name, 'Dal bhat'); // newest id first
    expect(day.eatenKcal, 1000);
    expect(day.kcalTarget, 2000);
    expect(day.weight!.weightGrams, 72400);
  });

  test('fuelDayProvider updates when a new entry lands', () async {
    final sub = container.listen(fuelDayProvider(today), (_, _) {});
    addTearDown(sub.close);
    await pumpEventQueue();
    expect(container.read(fuelDayProvider(today)).value!.eatenKcal, 0);

    await fuel.addFoodEntry(
      day: today,
      meal: 'snack',
      name: 'Chips',
      kcal: 300,
    );
    await pumpEventQueue();
    expect(container.read(fuelDayProvider(today)).value!.eatenKcal, 300);
  });

  test('fuelWeekStatsProvider computes avg and on-target days', () async {
    final sub = container.listen(fuelWeekStatsProvider, (_, _) {});
    addTearDown(sub.close);
    await profile.saveProfile(kcalTarget: 2000);
    // Mon 03-09: 2000 (on target), Tue 03-10: 1000 (not), Wed 03-11: 2100
    // (on target, +5%). Two logged days -> avg 1700.
    await fuel.addFoodEntry(
      day: '2026-03-09',
      meal: 'lunch',
      name: 'A',
      kcal: 2000,
    );
    await fuel.addFoodEntry(
      day: '2026-03-10',
      meal: 'lunch',
      name: 'B',
      kcal: 1000,
    );
    await fuel.addFoodEntry(
      day: today,
      meal: 'lunch',
      name: 'C',
      kcal: 2100,
    );
    await pumpEventQueue();

    final stats = container.read(fuelWeekStatsProvider).value!;
    expect(stats.averageKcal7d, 1700.0);
    expect(stats.onTargetDays7d, 2);
    expect(stats.onTargetDays30d, 2);
  });

  test('fuelWeekStatsProvider strip: on target, off target, unlogged', () async {
    final sub = container.listen(fuelWeekStatsProvider, (_, _) {});
    addTearDown(sub.close);
    await profile.saveProfile(kcalTarget: 2000);
    // Today on target (+5%), Tue 03-10 off target (-50%), Mon 03-09 unlogged.
    await fuel.addFoodEntry(day: today, meal: 'lunch', name: 'C', kcal: 2100);
    await fuel.addFoodEntry(day: '2026-03-10', meal: 'lunch', name: 'B', kcal: 1000);
    await pumpEventQueue();

    final strip = container.read(fuelWeekStatsProvider).value!.strip7d;
    expect(strip, hasLength(7));
    expect(strip.first.day, '2026-03-05'); // oldest first
    expect(strip.last.day, today);
    expect(strip.last.onTarget, isTrue);
    expect(strip[5].day, '2026-03-10');
    expect(strip[5].onTarget, isFalse);
    expect(strip[4].hasEntries, isFalse);
    expect(strip[4].onTarget, isNull);
  });

  test('fuelWeekStatsProvider null avg and zero counts without target', () async {
    final sub = container.listen(fuelWeekStatsProvider, (_, _) {});
    addTearDown(sub.close);
    await pumpEventQueue();
    final stats = container.read(fuelWeekStatsProvider).value!;
    expect(stats.averageKcal7d, isNull);
    expect(stats.onTargetDays7d, 0);
  });

  test('weightDashboardProvider exposes latest, changes and series', () async {
    final sub = container.listen(weightDashboardProvider, (_, _) {});
    addTearDown(sub.close);
    await pumpEventQueue();

    await fuel.upsertWeightEntry(day: '2026-03-05', weightGrams: 71000);
    await fuel.upsertWeightEntry(day: today, weightGrams: 70200);
    await pumpEventQueue();

    final dash = container.read(weightDashboardProvider).value!;
    expect(dash.latest!.weightGrams, 70200);
    expect(dash.change7dGrams, -800); // 70200 - 71000 (03-05 within ±3d of 03-04)
    expect(dash.change30dGrams, isNull);
    expect(dash.series30d, hasLength(2));
    expect(dash.min30dGrams, 70200);
    expect(dash.max30dGrams, 71000);
  });

  test('recentFoodsProvider dedupes by meal+name+kcal, newest first', () async {
    final sub = container.listen(recentFoodsProvider, (_, _) {});
    addTearDown(sub.close);
    await fuel.addFoodEntry(
      day: '2026-03-10',
      meal: 'lunch',
      name: 'Dal bhat',
      kcal: 650,
    );
    await fuel.addFoodEntry(
      day: '2026-03-11',
      meal: 'lunch',
      name: 'Dal bhat',
      kcal: 650,
    );
    await fuel.addFoodEntry(
      day: today,
      meal: 'breakfast',
      name: 'Poha',
      kcal: 350,
    );
    await pumpEventQueue();

    final recent = container.read(recentFoodsProvider).value!;
    // Dal bhat logged twice -> one chip; Poha separate.
    expect(recent, hasLength(2));
    expect(recent.first.name, 'Poha'); // newest day first
  });

  group('calendarAverageGrams', () {
    WeightPoint p(String day, int grams) =>
        WeightPoint(day: day, weightGrams: grams);

    test('averages the weigh-ins inside each 7-day window', () {
      final series = [
        p('2026-03-01', 70000),
        p('2026-03-02', 72000),
        p('2026-03-09', 74000),
      ];
      final ma = calendarAverageGrams(series);
      expect(ma[0], 70000.0);
      expect(ma[1], 71000.0); // mean of 03-01 and 03-02
      // 03-09 window is 03-03..03-09: 03-01 and 03-02 fall outside it.
      expect(ma[2], 74000.0);
    });

    test('skips unlogged days instead of counting them as zero', () {
      final series = [p('2026-03-01', 70000), p('2026-03-05', 71000)];
      final ma = calendarAverageGrams(series);
      expect(ma[1], 70500.0); // (70000 + 71000) / 2, not / 5
    });

    test('empty series gives an empty average', () {
      expect(calendarAverageGrams(const []), isEmpty);
    });
  });
}
