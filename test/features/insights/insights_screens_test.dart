import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:orbit/app/orbit_app.dart';
import 'package:orbit/app/router.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/features/coach/providers/coach_providers.dart';
import 'package:orbit/features/fuel/data/fuel_repository.dart';
import 'package:orbit/features/habits/data/habit_repository.dart';
import 'package:orbit/features/insights/providers/insights_providers.dart';
import 'package:orbit/features/insights/ui/insights_screen.dart';
import 'package:orbit/features/plan/data/plan_repository.dart';
import 'package:orbit/features/profile/data/profile_repository.dart';
import 'package:orbit/features/wallet/data/wallet_repository.dart';

import '../coach/coach_fakes.dart';
import '../../helpers/orbit_test_harness.dart';

/// Fixed instant: 2026-03-10 18:16 UTC = 2026-03-11 00:01 NPT (Wednesday).
final fixedInstant = DateTime.utc(2026, 3, 10, 18, 16);
const today = '2026-03-11';
const monday = '2026-03-09';

const secretFoodName = 'SECRETFOODNAME';
const secretTxnNote = 'SECRETTXNNOTE';
const secretHabitNote = 'SECRETHABITNOTE';
const secretPlanNote = 'SECRETPLANNOTE';

void main() {
  // Animations off by default: final values on the first frame, nothing
  // left ticking (test/helpers/orbit_test_harness.dart).
  setUp(useOrbitReducedMotion);
  late AppDatabase db;
  late HabitRepository habits;
  late FuelRepository fuel;
  late WalletRepository wallet;
  late PlanRepository plan;
  late ProfileRepository profile;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(() => fixedInstant),
        // No real minute timer while seeding either (see [overrides]).
        nowTickProvider.overrideWith((ref) => Stream.value(fixedInstant)),
      ],
    );
    habits = container.read(habitRepositoryProvider);
    fuel = container.read(fuelRepositoryProvider);
    wallet = container.read(walletRepositoryProvider);
    plan = container.read(planRepositoryProvider);
    profile = container.read(profileRepositoryProvider);
    addTearDown(container.dispose);
  });

  /// A fixed clock **and** a single-shot tick: the real `nowTickProvider`
  /// arms a per-minute timer, which would keep the widget test alive.
  List<Override> overrides() => [
    appDatabaseProvider.overrideWithValue(db),
    clockProvider.overrideWithValue(() => fixedInstant),
    nowTickProvider.overrideWith((ref) => Stream.value(fixedInstant)),
    // The coach screen reads the key store; the real secure-storage channel
    // never completes inside the fake-async zone (it would spin forever).
    coachKeyStoreProvider.overrideWithValue(FakeCoachKeyStore()),
  ];

  /// Pumps frames until [finder] matches (or the budget runs out). The
  /// Insights tab listens to the minute tick, so `pumpAndSettle` is off the
  /// table here — no sleeps, just frames.
  Future<void> pumpUntil(
    WidgetTester tester,
    Finder finder, {
    int frames = 30,
  }) async {
    for (var i = 0; i < frames; i++) {
      if (finder.evaluate().isNotEmpty) return;
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  Future<GoRouter> pumpInsights(WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final router = buildOrbitRouter();
    router.go('/insights');
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides(),
        child: OrbitApp(router: router),
      ),
    );
    await pumpUntil(tester, find.byKey(const Key('insights-card-habits')));
    await tester.pump(const Duration(milliseconds: 32));
    return router;
  }

  /// Unmount first (provider disposal cancels every watcher), let drift's
  /// zero-duration `markAsClosed` timer fire inside the fake clock, then
  /// close the DB for real (DECISIONS #21). Without the second pump
  /// `db.close()` waits forever on that timer.
  Future<void> disposeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    await tester.pump(Duration.zero);
    await tester.runAsync(() => db.close());
  }

  Future<int> categoryId(String name) async {
    final rows = await wallet.watchCategories(kind: 'expense').first;
    return rows.firstWhere((c) => c.name == name).id;
  }

  /// The documented worked example: habits, food, weight, money and plan,
  /// each carrying a note that must never reach the screen.
  Future<void> seedAll() async {
    final foodCategory = await categoryId('Food');
    final sleep = await habits.createHabit(name: 'Sleep 7h', kind: 'check');
    final gym = await habits.createHabit(
      name: 'Gym',
      kind: 'check',
      scheduleMask: 21, // Mon + Wed + Fri
    );
    await habits.upsertHabitLog(
      habitId: sleep,
      day: monday,
      value: 1,
      note: secretHabitNote,
    );
    await habits.upsertHabitLog(habitId: gym, day: monday, value: 1);

    await profile.saveProfile(kcalTarget: 2000);
    await fuel.addFoodEntry(
      day: monday,
      meal: 'lunch',
      name: secretFoodName,
      kcal: 1900,
    );
    await fuel.upsertWeightEntry(day: monday, weightGrams: 72500);
    await fuel.upsertWeightEntry(day: today, weightGrams: 72200);

    await wallet.addTransaction(
      day: monday,
      amountPaisa: 65000,
      kind: 'expense',
      categoryId: foodCategory,
      note: secretTxnNote,
    );
    await wallet.setMonthlyBudget(month: '2026-03', amountPaisa: 50000);

    await plan.addItem(
      name: 'Gym',
      kind: 'training',
      weekdayMask: 4,
      startMinute: 1095,
      endMinute: 1155,
      note: secretPlanNote,
    );
    await plan.addEvent(
      name: 'Database exam',
      kind: 'exam',
      day: today,
      startMinute: 540,
      endMinute: 660,
    );
  }

  group('empty app', () {
    testWidgets('four cards, honest empty lines and no fake numbers', (
      tester,
    ) async {
      await pumpInsights(tester);

      expect(find.text('Insights'), findsWidgets);
      expect(find.byKey(const Key('insights-card-habits')), findsOneWidget);
      expect(find.byKey(const Key('insights-card-fuel')), findsOneWidget);
      expect(find.byKey(const Key('insights-card-money')), findsOneWidget);
      expect(find.byKey(const Key('insights-card-plan')), findsOneWidget);

      expect(
        find.text('No habits yet. Tap to add your first.'),
        findsOneWidget,
      );
      expect(find.text('Nothing logged yet. Tap to add food.'), findsOneWidget);
      expect(find.text('No transactions yet.'), findsOneWidget);
      expect(
        find.text('Nothing planned yet. Tap to add a class.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      await disposeApp(tester);
    });

    testWidgets('Coach row opens the coach chat', (tester) async {
      await pumpInsights(tester);

      expect(find.text('Coach'), findsOneWidget);
      expect(find.byKey(const Key('insights-coach')), findsOneWidget);
      expect(find.text('Coming soon'), findsNothing);

      await tester.tap(find.byKey(const Key('insights-coach')));
      // Phase 6b: the chat screen opens on top. No key store is overridden
      // here, so secure storage errors into the friendly no-key card.
      await pumpUntil(
        tester,
        find.byKey(const Key('coach-no-key')),
        frames: 60,
      );
      expect(find.byKey(const Key('coach-no-key')), findsOneWidget);

      await disposeApp(tester);
    });
  });

  group('seeded data', () {
    testWidgets('cards show the period numbers in their area colours', (
      tester,
    ) async {
      // Seeding touches real drift futures/streams, so it runs outside the
      // fake clock.
      await tester.runAsync(seedAll);
      await pumpInsights(tester);

      // Habits: 2 of 3 scheduled days (Mon done, Tue missed, today pending).
      expect(find.text('67%'), findsOneWidget);
      expect(find.textContaining('2 of 3 scheduled days'), findsOneWidget);

      // Fuel: 1900 kcal on one logged day, on target, -0.3 kg.
      expect(find.text('1900 kcal'), findsOneWidget);
      expect(find.textContaining('1 of 1 on target'), findsOneWidget);
      expect(find.textContaining('-0.3 kg'), findsOneWidget);

      // Money: Rs 650 spent against a Rs 500 month budget -> over, coral.
      expect(find.text('Rs 650'), findsOneWidget);
      expect(find.textContaining('Top Food'), findsOneWidget);
      expect(find.textContaining('Over budget by Rs 150'), findsOneWidget);

      // Plan: one class-shaped session… here a training plus one exam.
      expect(find.text('0 classes'), findsOneWidget);
      expect(find.textContaining('1 training · 1 exam'), findsOneWidget);
      expect(
        find.textContaining('Next Database exam in 0 days'),
        findsOneWidget,
      );

      // The over-budget card takes the coral alert colour, nothing else does.
      final moneyBlock = tester.widget<Container>(
        find
            .descendant(
              of: find.byKey(const Key('insights-card-money')),
              matching: find.byType(Container),
            )
            .first,
      );
      final habitsBlock = tester.widget<Container>(
        find
            .descendant(
              of: find.byKey(const Key('insights-card-habits')),
              matching: find.byType(Container),
            )
            .first,
      );
      expect(moneyBlock.decoration, isNot(equals(habitsBlock.decoration)));

      await disposeApp(tester);
    });

    testWidgets('the period switch changes the numbers', (tester) async {
      await tester.runAsync(() async {
        final foodCategory = await categoryId('Food');
        // Outside the week, inside the last 30 days.
        await wallet.addTransaction(
          day: '2026-02-20',
          amountPaisa: 30000,
          kind: 'expense',
          categoryId: foodCategory,
        );
        await wallet.addTransaction(
          day: monday,
          amountPaisa: 10000,
          kind: 'expense',
          categoryId: foodCategory,
        );
      });

      await pumpInsights(tester);
      expect(find.text('Rs 100'), findsOneWidget);

      await tester.tap(find.text('30 days'));
      await pumpUntil(tester, find.text('Rs 400'));
      expect(find.text('Rs 400'), findsOneWidget);
      expect(find.text('Rs 100'), findsNothing);

      await tester.tap(find.text('Week'));
      await pumpUntil(tester, find.text('Rs 100'));
      expect(find.text('Rs 100'), findsOneWidget);

      await disposeApp(tester);
    });
  });

  group('navigation', () {
    for (final (key, path) in [
      ('insights-card-habits', '/today'),
      ('insights-card-fuel', '/fuel'),
      ('insights-card-wallet', '/wallet'),
      ('insights-card-plan', '/plan'),
    ]) {
      testWidgets('tapping $key opens $path', (tester) async {
        // The wallet key is spelled like the card it belongs to.
        final cardKey = key == 'insights-card-wallet'
            ? 'insights-card-money'
            : key;
        final router = await pumpInsights(tester);

        await tester.tap(find.byKey(Key(cardKey)));
        await pumpUntil(
          tester,
          find.text(switch (path) {
            '/today' => 'Today',
            '/fuel' => 'Fuel',
            '/wallet' => 'Wallet',
            _ => 'Plan',
          }),
        );
        expect(router.routerDelegate.currentConfiguration.uri.path, path);

        await disposeApp(tester);
      });
    }
  });

  group('what Coach sees', () {
    testWidgets('shows the exact coach text without any notes', (tester) async {
      // Seeding touches real drift futures/streams, so it runs outside the
      // fake clock.
      await tester.runAsync(seedAll);
      await pumpInsights(tester);

      await tester.tap(find.byKey(const Key('insights-coach-context')));
      await pumpUntil(tester, find.byKey(const Key('coach-context-text')));
      expect(find.text('What Coach sees'), findsWidgets);

      final text = tester
          .widget<SelectableText>(find.byKey(const Key('coach-context-text')))
          .data!;
      expect(text, startsWith('Orbit Insights - week $monday..$today'));
      expect(text, contains('Habits: 2 active'));
      expect(text, contains('"Gym"'));
      expect(text, contains('"Food"'));
      expect(text, isNot(contains(secretFoodName)));
      expect(text, isNot(contains(secretTxnNote)));
      expect(text, isNot(contains(secretHabitNote)));
      expect(text, isNot(contains(secretPlanNote)));

      await disposeApp(tester);
    });

    testWidgets('the coach context is the one the provider builds', (
      tester,
    ) async {
      // Seeding touches real drift futures/streams, so it runs outside the
      // fake clock.
      await tester.runAsync(seedAll);
      await pumpInsights(tester);

      // The provider is the single source of truth for that text.
      final container = ProviderScope.containerOf(
        tester.element(find.byType(InsightsScreen)),
      );
      final expected = container.read(coachContextProvider)!;

      await tester.tap(find.byKey(const Key('insights-coach-context')));
      await pumpUntil(tester, find.byKey(const Key('coach-context-text')));
      expect(
        tester
            .widget<SelectableText>(find.byKey(const Key('coach-context-text')))
            .data,
        expected,
      );

      await disposeApp(tester);
    });
  });
}
