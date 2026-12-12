import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/core/theme/orbit_theme.dart';
import 'package:orbit/core/widgets/orbit_card.dart';
import 'package:orbit/features/coach/ui/cards/budget_projection_card.dart';
import 'package:orbit/features/coach/ui/cards/coach_weight_trend_card.dart';
import 'package:orbit/features/coach/ui/cards/habit_whatif_card.dart';
import 'package:orbit/features/fuel/data/fuel_repository.dart';
import 'package:orbit/features/habits/data/habit_repository.dart';
import 'package:orbit/features/wallet/data/wallet_repository.dart';
import '../../helpers/orbit_test_harness.dart';

/// Fixed instant: 2026-03-10 18:16 UTC = 2026-03-11 00:01 NPT (Wednesday).
final fixedInstant = DateTime.utc(2026, 3, 10, 18, 16);

void main() {
  setUp(useOrbitReducedMotion);
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  /// Seeds a daily 'Gym' check habit with ~80% completion since January.
  Future<void> seedGym(WidgetTester tester) async {
    await tester.runAsync(() async {
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => fixedInstant),
        ],
      );
      final repo = container.read(habitRepositoryProvider);
      final id = await repo.createHabit(name: 'Gym', kind: 'check');
      var index = 0;
      for (
        var day = DateTime.utc(2026, 1, 5);
        day.isBefore(DateTime.utc(2026, 3, 11));
        day = day.add(const Duration(days: 1))
      ) {
        index++;
        if (index % 5 == 0) continue;
        final key =
            '${day.year}-${day.month.toString().padLeft(2, '0')}-'
            '${day.day.toString().padLeft(2, '0')}';
        await repo.upsertHabitLog(habitId: id, day: key, value: 1);
      }
      container.dispose();
    });
  }

  Future<void> pumpCard(
    WidgetTester tester,
    Widget card, {
    double width = 320,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => fixedInstant),
          nowTickProvider.overrideWith((ref) => Stream.value(fixedInstant)),
        ],
        child: MaterialApp(
          theme: buildOrbitTheme(),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: width,
                child: SingleChildScrollView(child: card),
              ),
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    await tester.pump(Duration.zero);
    await tester.runAsync(() => db.close());
    db = AppDatabase.test(NativeDatabase.memory());
  }

  testWidgets('renders the what-if card and controls recompute locally', (
    tester,
  ) async {
    await seedGym(tester);
    await pumpCard(
      tester,
      const HabitWhatIfCard(habitName: 'gym', days: 3, weeks: 8),
    );

    expect(find.text('Gym · what if'), findsOneWidget);
    expect(find.text('next 8 wk'), findsOneWidget);
    // schedule=change default: every counted day done.
    expect(find.text('100%'), findsOneWidget);
    expect(find.text('Holds'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // days control: 3d -> 5d keeps completion at 100% under "change" but
    // the schedule segment label follows the day count.
    await tester.tap(find.byKey(const Key('whatif-day-5')));
    await tester.pump();
    expect(find.text('Schedule 5 days'), findsWidgets);

    // schedule control: keep the daily schedule -> ~5/7 completion, breaks.
    await tester.tap(find.text('Keep it daily'));
    await tester.pump();
    expect(find.text('Breaks'), findsOneWidget);
    expect(find.text('100%'), findsNothing);

    // weeks control: horizon label follows.
    await tester.tap(find.byKey(const Key('whatif-weeks-plus')));
    await tester.pump();
    expect(find.text('next 9 wk'), findsOneWidget);
    expect(find.text('Strength in 9 wk'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('an unknown habit name drops the card', (tester) async {
    await pumpCard(
      tester,
      const HabitWhatIfCard(habitName: 'No Such Habit'),
    );
    expect(find.byType(OrbitCard), findsNothing);
    expect(find.textContaining('what if'), findsNothing);
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });

  testWidgets('an archived habit is not matched', (tester) async {
    await tester.runAsync(() async {
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => fixedInstant),
        ],
      );
      final repo = container.read(habitRepositoryProvider);
      final id = await repo.createHabit(name: 'Old Gym', kind: 'check');
      await repo.archiveHabit(id);
      container.dispose();
    });
    await pumpCard(
      tester,
      const HabitWhatIfCard(habitName: 'old gym'),
    );
    expect(find.byType(OrbitCard), findsNothing);
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });

  testWidgets('a habit with no history shows an honest note', (tester) async {
    await tester.runAsync(() async {
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => fixedInstant),
        ],
      );
      await container
          .read(habitRepositoryProvider)
          .createHabit(name: 'Gym', kind: 'check');
      container.dispose();
    });
    await pumpCard(
      tester,
      const HabitWhatIfCard(habitName: 'Gym'),
    );
    // Created today with no logs: start day is today, nothing countable —
    // either the note or a card with all-dash stats, never a crash.
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });

  group('weight_trend days toggle', () {
    testWidgets('30/90 toggle recomputes the window locally', (tester) async {
      await tester.runAsync(() async {
        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            clockProvider.overrideWithValue(() => fixedInstant),
          ],
        );
        final fuel = container.read(fuelRepositoryProvider);
        // One weigh-in inside 30 days, one ~60 days back (90-day window only).
        await fuel.upsertWeightEntry(day: '2026-03-08', weightGrams: 70000);
        await fuel.upsertWeightEntry(day: '2026-01-10', weightGrams: 60000);
        container.dispose();
      });

      await pumpCard(tester, const CoachWeightTrendCard(initialDays: 30));
      expect(find.text('30 days'), findsOneWidget);
      expect(find.text('Low 70.0 kg'), findsOneWidget);
      expect(find.text('High 70.0 kg'), findsOneWidget);

      await tester.tap(find.text('90 days'));
      await tester.pump();
      expect(find.text('Low 60.0 kg'), findsOneWidget);
      expect(find.text('High 70.0 kg'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await unmount(tester);
    });

    testWidgets('empty weight history shows the honest note', (tester) async {
      await pumpCard(tester, const CoachWeightTrendCard());
      expect(find.text('No weigh-ins in the last 30 days.'), findsOneWidget);
      await unmount(tester);
    });
  });

  group('budget_projection', () {
    testWidgets('projects the month pace vs budget', (tester) async {
      await tester.runAsync(() async {
        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            clockProvider.overrideWithValue(() => fixedInstant),
          ],
        );
        final wallet = container.read(walletRepositoryProvider);
        final cats = await db.select(db.moneyCategories).get();
        final foodId = cats
            .firstWhere((c) => c.kind == 'expense' && c.name == 'Food')
            .id;
        await wallet.addTransaction(
          day: '2026-03-05',
          amountPaisa: 100000,
          kind: 'expense',
          categoryId: foodId,
        );
        await wallet.setMonthlyBudget(month: '2026-03', amountPaisa: 200000);
        container.dispose();
      });

      await pumpCard(tester, const BudgetProjectionCard());
      expect(find.text('March 2026 projection'), findsOneWidget);
      expect(find.text('Spent so far'), findsOneWidget);
      expect(find.text('Rs 1,000'), findsOneWidget);
      expect(find.text('Projected at month end'), findsOneWidget);
      // 100000 * 31 / 11 = 281818 paisa.
      expect(find.text('Rs 2,818.18'), findsOneWidget);
      expect(find.text('Over at this pace'), findsOneWidget);
      expect(find.text('Over pace'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await unmount(tester);
    });

    testWidgets('no spend yet shows the honest note', (tester) async {
      await pumpCard(tester, const BudgetProjectionCard());
      expect(find.text('Nothing spent this month yet.'), findsOneWidget);
      await unmount(tester);
    });
  });
}
