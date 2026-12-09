import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/features/fuel/data/fuel_repository.dart';
import 'package:orbit/features/fuel/providers/fuel_providers.dart';
import 'package:orbit/features/habits/data/habit_repository.dart';
import 'package:orbit/features/habits/engine/habit_engine.dart';
import 'package:orbit/features/profile/data/profile_repository.dart';
import 'package:orbit/features/today/providers/today_providers.dart';
import 'package:orbit/features/wallet/data/wallet_repository.dart';

/// Today's hero: counts, caption, best current streak and the 7-day strip.
/// Fixed instant: 2026-03-10 18:16 UTC = 2026-03-11 00:01 NPT (Wednesday).
void main() {
  final fixedInstant = DateTime.utc(2026, 3, 10, 18, 16);
  const today = '2026-03-11';

  HabitInfo habit(int id, {int createdDay = 1, int mask = 127}) => HabitInfo(
    id: id,
    kind: 'check',
    scheduleMask: mask,
    createdAtMs: DateTime.utc(2026, 3, createdDay, 6).millisecondsSinceEpoch,
  );

  test('caption variants', () {
    TodayHero hero(int scheduled, int done) => TodayHero(
      scheduled: scheduled,
      done: done,
      bestStreak: 0,
      days: const [],
    );

    expect(hero(3, 2).caption, 'one to go');
    expect(hero(5, 2).caption, '3 to go');
    expect(hero(3, 3).caption, 'all done');
    expect(hero(3, 2).remaining, 1);
  });

  test('counts today, best current streak and the strip', () {
    final hero = computeTodayHero(
      habits: [
        habit(1, createdDay: 9),
        habit(2, createdDay: 11),
      ],
      logsByHabit: {
        1: {'2026-03-09': 1, today: 1},
      },
      today: today,
    );

    expect(hero.scheduled, 2);
    expect(hero.done, 1);
    expect(hero.caption, 'one to go');
    // Habit 1 ran 03-09 and today; habit 2 has no days yet.
    expect(hero.bestStreak, 1);

    expect(hero.days, hasLength(7));
    expect(hero.days.first.day, '2026-03-05');
    expect(hero.days.last.day, today);
    final byDay = {for (final d in hero.days) d.day: d.state};
    // Days before either habit existed are not "missed".
    expect(byDay['2026-03-08'], HeroDayState.none);
    // Only habit 1 was scheduled and done on 03-09.
    expect(byDay['2026-03-09'], HeroDayState.done);
    // Habit 1 was scheduled and not done on 03-10.
    expect(byDay['2026-03-10'], HeroDayState.none);
    // Today: habit 1 done, habit 2 pending -> some.
    expect(byDay[today], HeroDayState.partial);
    expect(hero.days.last.label, 'We');
  });

  test('strip cell states: all done, none scheduled', () {
    final hero = computeTodayHero(
      habits: [habit(1)],
      logsByHabit: {
        1: {today: 1},
      },
      today: today,
    );

    expect(hero.days.last.state, HeroDayState.done);
    // A habit that is not scheduled on a day leaves that cell empty.
    final offDay = computeTodayHero(
      habits: [habit(1, mask: 16)], // Fridays only; today is Wednesday
      logsByHabit: const {},
      today: today,
    );
    expect(offDay.scheduled, 0);
    expect(offDay.days.every((d) => d.state == HeroDayState.none), isTrue);
  });

  test('a pending today is never a missed strip day', () {
    // Scheduled every day, nothing logged: past days are missed (empty
    // track), but today is still in play and reads as partial.
    final hero = computeTodayHero(
      habits: [habit(1)],
      logsByHabit: const {},
      today: today,
    );

    expect(hero.days.last.day, today);
    expect(hero.days.last.state, HeroDayState.partial);
    expect(
      hero.days.sublist(0, 6).every((d) => d.state == HeroDayState.none),
      isTrue,
    );
  });

  group('todayHeroProvider', () {
    late AppDatabase db;
    late ProviderContainer container;
    late HabitRepository repo;

    setUp(() {
      db = AppDatabase.test(NativeDatabase.memory());
      container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => fixedInstant),
        ],
      );
      repo = container.read(habitRepositoryProvider);
    });

    tearDown(() async {
      container.dispose();
      await db.close();
    });

    /// Reads the fuel block once the Fuel day stream has emitted.
    Future<TodayFuel> fuelNow() async {
      container.listen(todayFuelProvider, (_, _) {}, fireImmediately: true);
      await container.read(fuelDayProvider(today).future);
      await pumpEventQueue();
      return container.read(todayFuelProvider).value!;
    }

    test('reads active habits and their logs', () async {
      final a = await repo.createHabit(name: 'A', kind: 'check');
      await repo.createHabit(name: 'B', kind: 'check');
      await repo.upsertHabitLog(habitId: a, day: today, value: 1);

      final hero = await container.read(todayHeroProvider.future);
      expect(hero.scheduled, 1 + 1); // both scheduled today
      expect(hero.done, 1);
      expect(hero.bestStreak, 1);
      expect(hero.days.last.day, today);
    });

    test('archived habits are left out', () async {
      final a = await repo.createHabit(name: 'A', kind: 'check');
      await repo.archiveHabit(a);

      final hero = await container.read(todayHeroProvider.future);
      expect(hero.scheduled, 0);
      expect(hero.done, 0);
    });

    test('todayFuelProvider: unlogged is never a zero', () async {
      final fuel = await fuelNow();
      expect(fuel.hasEntries, isFalse);
      expect(fuel.number, 'Log food');
      expect(fuel.numberIsWord, isTrue);
      expect(fuel.caption, 'Nothing logged yet');
    });

    test('todayFuelProvider: kcal left with a target', () async {
      container.listen(todayFuelProvider, (_, _) {}, fireImmediately: true);
      container.read(profileRepositoryProvider);
      final profile = container.read(profileRepositoryProvider);
      await profile.saveProfile(kcalTarget: 2000);
      final fuelRepo = container.read(fuelRepositoryProvider);
      await fuelRepo.addFoodEntry(
        day: today,
        meal: 'lunch',
        name: 'Dal bhat',
        kcal: 600,
      );

      await container.read(fuelDayProvider(today).future);
      await pumpEventQueue();
      final fuel = container.read(todayFuelProvider).value!;
      expect(fuel.hasEntries, isTrue);
      expect(fuel.kcalLeft, 1400);
      expect(fuel.number, '1,400');
      expect(fuel.numberIsWord, isFalse);
      expect(fuel.caption, 'kcal left today');
    });

    test('todayFuelProvider: eaten kcal without a target', () async {
      container.listen(todayFuelProvider, (_, _) {}, fireImmediately: true);
      final fuelRepo = container.read(fuelRepositoryProvider);
      await fuelRepo.addFoodEntry(
        day: today,
        meal: 'snack',
        name: 'Apple',
        kcal: 95,
      );

      await container.read(fuelDayProvider(today).future);
      await pumpEventQueue();
      final fuel = container.read(todayFuelProvider).value!;
      expect(fuel.kcalLeft, isNull);
      expect(fuel.number, '95');
      expect(fuel.caption, 'kcal today');
    });

    test('todaySpendProvider sums today\'s expenses only', () async {
      final wallet = container.read(walletRepositoryProvider);
      final category = (await wallet.watchCategories(kind: 'expense').first)
          .first;
      await wallet.addTransaction(
        day: today,
        amountPaisa: 125050,
        kind: 'expense',
        categoryId: category.id,
      );
      await wallet.addTransaction(
        day: today,
        amountPaisa: 5000,
        kind: 'income',
        categoryId: category.id,
      );
      await wallet.addTransaction(
        day: '2026-03-10',
        amountPaisa: 9999,
        kind: 'expense',
        categoryId: category.id,
      );

      final spend = await container.read(todaySpendProvider.future);
      expect(spend.expensePaisa, 125050);
    });
  });
}
