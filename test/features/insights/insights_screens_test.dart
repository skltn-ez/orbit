import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:orbit/app/orbit_app.dart';
import 'package:orbit/app/router.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/prefs/prefs_repository.dart';
import 'package:orbit/core/theme/orbit_colors.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/core/widgets/orbit_card.dart';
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

  Future<GoRouter> pumpInsights(
    WidgetTester tester, {
    double width = 900,
    double textScale = 1,
  }) async {
    tester.view.physicalSize = Size(width, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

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

  /// The text inside one keyed stat tile or summary row.
  Finder within(String key, String text) =>
      find.descendant(of: find.byKey(Key(key)), matching: find.text(text));

  Future<int> categoryId(String name) async {
    final rows = await wallet.watchCategories(kind: 'expense').first;
    return rows.firstWhere((c) => c.name == name).id;
  }

  /// The documented worked example: habits, food, weight, money and plan,
  /// each carrying a note that must never reach the screen.
  ///
  /// Sleep 7h (daily) is done on Monday and missed on Tuesday. Gym (Mon, Wed,
  /// Fri) is done on Monday. Today (Wednesday) is pending, so it counts for
  /// nothing: 3 scheduled days, 2 done.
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
    testWidgets('tiles and summary show dashes and honest empty lines', (
      tester,
    ) async {
      await pumpInsights(tester);

      expect(find.text('Insights'), findsWidgets);
      expect(find.byKey(const Key('insights-heatmap')), findsOneWidget);
      // Nothing scheduled: zero completions, and no rate to divide by.
      expect(within('insights-stat-completions', '0'), findsOneWidget);
      expect(within('insights-stat-rate', '—'), findsOneWidget);
      expect(find.byKey(const Key('insights-card-habits')), findsOneWidget);
      expect(find.byKey(const Key('insights-card-fuel')), findsOneWidget);
      expect(find.byKey(const Key('insights-card-money')), findsOneWidget);
      expect(find.byKey(const Key('insights-card-weight')), findsOneWidget);

      expect(find.text('Nothing logged yet'), findsOneWidget);
      expect(find.text('No budget set'), findsOneWidget);
      expect(find.text('No weigh-ins this week'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await disposeApp(tester);
    });

    testWidgets('Ask Coach opens the coach chat', (tester) async {
      await pumpInsights(tester);

      expect(find.text('Ask Coach'), findsOneWidget);
      expect(find.text('Coming soon'), findsNothing);

      await tester.tap(find.byKey(const Key('insights-ask-coach')));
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
    testWidgets('stat tiles and the summary show the seeded numbers', (
      tester,
    ) async {
      // Seeding touches real drift futures/streams, so it runs outside the
      // fake clock.
      await tester.runAsync(seedAll);
      await pumpInsights(tester);

      // Completions 2 of 3 scheduled days; rate 67%; streaks 1 and 1.
      expect(within('insights-stat-completions', '2'), findsOneWidget);
      expect(within('insights-stat-rate', '67%'), findsOneWidget);
      expect(within('insights-stat-best-streak', '1'), findsOneWidget);
      expect(within('insights-stat-current-streak', '1'), findsOneWidget);

      expect(within('insights-card-habits', '67%'), findsOneWidget);
      expect(within('insights-card-habits', '2 of 3 done'), findsOneWidget);

      // Fuel: 1900 kcal on one logged day, on target.
      expect(within('insights-card-fuel', '1 of 1 days'), findsOneWidget);
      expect(within('insights-card-fuel', 'on calorie target'), findsOneWidget);

      // Wallet: Rs 650 spent against a Rs 500 month budget -> over, coral.
      expect(within('insights-card-money', 'Rs 650'), findsOneWidget);
      final overText = tester.widget<Text>(
        within('insights-card-money', 'Over budget by Rs 150'),
      );
      final colors = Theme.of(
        tester.element(find.byType(InsightsScreen)),
      ).extension<OrbitColors>()!;
      expect(overText.style?.color, colors.alert);

      expect(within('insights-card-weight', '-0.3 kg'), findsOneWidget);

      await disposeApp(tester);
    });

    testWidgets('the chip filter changes the stats and the heatmap', (
      tester,
    ) async {
      await tester.runAsync(seedAll);
      await pumpInsights(tester);

      // Gym: one scheduled day (Monday), done.
      await tester.tap(find.text('Gym'));
      await pumpUntil(tester, within('insights-stat-rate', '100%'));
      expect(within('insights-stat-rate', '100%'), findsOneWidget);
      expect(within('insights-stat-completions', '1'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('insights-heatmap')),
          matching: find.text('Gym'),
        ),
        findsOneWidget,
      );

      // Sleep 7h: two scheduled days (Monday done, Tuesday missed).
      await tester.tap(find.text('Sleep 7h'));
      await pumpUntil(tester, within('insights-stat-rate', '50%'));
      expect(within('insights-stat-rate', '50%'), findsOneWidget);

      // All brings back the combined numbers and the All title.
      await tester.tap(find.text('All'));
      await pumpUntil(tester, within('insights-stat-rate', '67%'));
      expect(within('insights-stat-rate', '67%'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('insights-heatmap')),
          matching: find.text('All habits'),
        ),
        findsOneWidget,
      );

      await disposeApp(tester);
    });

    testWidgets('heatmap cells use the done and empty level tokens', (
      tester,
    ) async {
      await tester.runAsync(seedAll);
      await pumpInsights(tester);

      final colors = Theme.of(
        tester.element(find.byType(InsightsScreen)),
      ).extension<OrbitColors>()!;
      // Monday: both habits done (level 3). Tuesday: Sleep missed and no
      // Gym due, so the day is empty (level 0).
      final fills = <Color>{
        for (final box in tester.widgetList<DecoratedBox>(
          find.descendant(
            of: find.byKey(const Key('insights-heatmap')),
            matching: find.byType(DecoratedBox),
          ),
        ))
          if (box.decoration case ShapeDecoration(:final color?)) color,
      };
      expect(fills, containsAll(<Color>[colors.done, colors.line]));

      await disposeApp(tester);
    });

    testWidgets('the weekday bars show all seven days', (tester) async {
      await tester.runAsync(seedAll);
      await pumpInsights(tester);

      for (final letter in ['M', 'T', 'W', 'F']) {
        expect(find.text(letter), findsWidgets);
      }
      expect(find.text('S'), findsNWidgets(2));
      expect(find.text('Best days'), findsOneWidget);

      await disposeApp(tester);
    });
  });

  group('navigation', () {
    for (final (key, path) in [
      ('insights-card-habits', '/today'),
      ('insights-card-fuel', '/fuel'),
      ('insights-card-money', '/wallet'),
      ('insights-card-weight', '/fuel'),
    ]) {
      testWidgets('tapping $key opens $path', (tester) async {
        final router = await pumpInsights(tester);

        await tester.tap(find.byKey(Key(key)));
        await pumpUntil(
          tester,
          find.text(switch (path) {
            '/today' => 'Today',
            '/fuel' => 'Fuel',
            _ => 'Wallet',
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

      final container = ProviderScope.containerOf(
        tester.element(find.byType(InsightsScreen)),
      );

      await tester.tap(find.byKey(const Key('insights-coach-context')));
      await pumpUntil(tester, find.byKey(const Key('coach-context-text')));
      // The provider is the single source of truth for that text. It is
      // read once the coach screen is listening, so it has resolved.
      final expected = container.read(coachContextProvider)!;
      expect(
        tester
            .widget<SelectableText>(find.byKey(const Key('coach-context-text')))
            .data,
        expected,
      );

      await disposeApp(tester);
    });

    testWidgets('title fits 320 px at 1.3x text', (tester) async {
      await pumpInsights(tester, width: 320, textScale: 1.3);

      await tester.tap(find.byKey(const Key('insights-coach-context')));
      await pumpUntil(tester, find.byKey(const Key('coach-context-text')));

      expect(find.text('What Coach sees'), findsWidgets);
      expect(tester.takeException(), isNull);

      await disposeApp(tester);
    });
  });

  group('privacy', () {
    testWidgets('no note, food name or plan note appears on any card', (
      tester,
    ) async {
      await tester.runAsync(seedAll);
      await pumpInsights(tester);

      final shown = [
        for (final widget in tester.widgetList<Text>(find.byType(Text)))
          widget.data ?? '',
      ];
      for (final secret in [
        secretFoodName,
        secretTxnNote,
        secretHabitNote,
        secretPlanNote,
      ]) {
        expect(shown.any((line) => line.contains(secret)), isFalse);
      }

      await disposeApp(tester);
    });
  });

  group('layout', () {
    testWidgets('320 px at 1.3x text scale lays out without overflow', (
      tester,
    ) async {
      await tester.runAsync(seedAll);
      await pumpInsights(tester, width: 320, textScale: 1.3);

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('insights-stat-rate')), findsOneWidget);
      expect(find.byKey(const Key('insights-coach-context')), findsOneWidget);

      await disposeApp(tester);
    });
  });

  group('week starts', () {
    testWidgets('a stored weekStart=sun does not move the Best days bars', (
      tester,
    ) async {
      // Seeds `prefs.weekStart = sun` the way the dropped Preferences row
      // (v0.21, #56) would have. Week bars must stay Monday-start
      // (QUESTIONS #15).
      await tester.runAsync(
        () => db
            .into(db.appSettings)
            .insertOnConflictUpdate(
              AppSettingsCompanion.insert(
                key: prefsWeekStartKey,
                value: 'sun',
              ),
            ),
      );
      await pumpInsights(tester);

      // The seven single-letter labels under "Best days", in bar order.
      final card = find.ancestor(
        of: find.text('Best days'),
        matching: find.byType(OrbitCard),
      );
      expect(card, findsOneWidget);
      final letters = tester
          .widgetList<Text>(
            find.descendant(of: card, matching: find.byType(Text)),
          )
          .map((text) => text.data ?? '')
          .where((data) => data.length == 1)
          .toList();
      // Monday first: M T W T F S S (a Sunday start would read S M T W T F S).
      expect(letters, ['M', 'T', 'W', 'T', 'F', 'S', 'S']);

      await disposeApp(tester);
    });
  });
}
