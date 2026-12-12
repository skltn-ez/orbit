import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/core/theme/orbit_theme.dart';
import 'package:orbit/features/coach/domain/coach_card_tags.dart';
import 'package:orbit/features/coach/ui/coach_cards.dart';
import 'package:orbit/features/wallet/data/wallet_repository.dart';
import '../../helpers/orbit_test_harness.dart';

/// Fixed instant: 2026-03-10 18:16 UTC = 2026-03-11 00:01 NPT (Wednesday).
final fixedInstant = DateTime.utc(2026, 3, 10, 18, 16);

void main() {
  // Animations off by default: final values on the first frame, nothing
  // left ticking (test/helpers/orbit_test_harness.dart).
  setUp(useOrbitReducedMotion);
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  /// Each card on a 280dp-wide column — the narrowest a reply bubble gets on
  /// a 360dp phone — with an empty database.
  Future<void> pumpCard(WidgetTester tester, CoachCardId card) async {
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
                width: 280,
                child: SingleChildScrollView(
                  child: CoachCardTile(card: CoachCardRequest(card)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    // No sleeps: a few frames for the providers to emit, then assert.
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  group('empty data', () {
    testWidgets('every card renders on 280dp without overflow', (tester) async {
      for (final card in CoachCardId.values) {
        await pumpCard(tester, card);
        expect(tester.takeException(), isNull, reason: card.tag);
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      // prefsProvider's settings stream needs one more frame to detach
      // before the DB closes (same pattern as the cleanup below).
      await tester.pump(Duration.zero);
      await tester.runAsync(() => db.close());
      db = AppDatabase.test(NativeDatabase.memory());
    });

    testWidgets('the area cards say plainly that there is nothing yet', (
      tester,
    ) async {
      await pumpCard(tester, CoachCardId.habitsWeek);
      expect(find.text('No habits yet. Tap to add your first.'), findsOneWidget);

      await pumpCard(tester, CoachCardId.fuelToday);
      expect(find.text('Nothing logged yet. Tap to add food.'), findsOneWidget);

      await pumpCard(tester, CoachCardId.walletMonth);
      expect(find.text('Nothing spent this month yet.'), findsOneWidget);

      await pumpCard(tester, CoachCardId.budgetStatus);
      expect(find.text('No budget set for this month.'), findsOneWidget);

      await pumpCard(tester, CoachCardId.planToday);
      expect(find.text('Nothing left today'), findsOneWidget);

      await pumpCard(tester, CoachCardId.weightTrend);
      expect(find.text('No weigh-ins in the last 30 days.'), findsOneWidget);

      await pumpCard(tester, CoachCardId.nextExam);
      expect(find.text('No exam in the next 30 days.'), findsOneWidget);

      await pumpCard(tester, CoachCardId.focusVsGoal);
      expect(find.text('No focus sessions yet.'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      // prefsProvider's settings stream needs one more frame to detach
      // before the DB closes (same pattern as the cleanup below).
      await tester.pump(Duration.zero);
      await tester.runAsync(() => db.close());
      db = AppDatabase.test(NativeDatabase.memory());
    });
  });

  group('wallet cards with data at 280dp', () {
    testWidgets('wallet_month and budget_status render without overflow', (
      tester,
    ) async {
      await tester.runAsync(() async {
        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            clockProvider.overrideWithValue(() => fixedInstant),
          ],
        );
        final repo = container.read(walletRepositoryProvider);
        final cats = await db.select(db.moneyCategories).get();
        final foodId = cats
            .firstWhere((t) => t.kind == 'expense' && t.name == 'Food')
            .id;
        await repo.addTransaction(
          day: '2026-02-10',
          amountPaisa: 100000,
          kind: 'expense',
          categoryId: foodId,
        );
        await repo.addTransaction(
          day: '2026-03-11',
          amountPaisa: 250050,
          kind: 'expense',
          categoryId: foodId,
        );
        await repo.setMonthlyBudget(month: '2026-03', amountPaisa: 500000);
        await repo.setCategoryBudget(
          month: '2026-03',
          categoryId: foodId,
          amountPaisa: 200000,
        );
        container.dispose();
      });

      await pumpCard(tester, CoachCardId.walletMonth);
      expect(find.text('Spent this month'), findsOneWidget);
      expect(find.text('Rs 2,500.50'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await pumpCard(tester, CoachCardId.budgetStatus);
      expect(find.text('Budget'), findsOneWidget);
      expect(find.text('Rs 2,499.50 left'), findsOneWidget);
      expect(find.text('Rs 500.50 over'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      await tester.pump(Duration.zero);
      await tester.runAsync(() => db.close());
      db = AppDatabase.test(NativeDatabase.memory());
    });
  });

  group('focus_vs_goal with data', () {
    testWidgets('renders current vs previous period and top habit', (
      tester,
    ) async {
      await tester.runAsync(() async {
        final habitId = await db.into(db.habits).insert(
          HabitsCompanion.insert(
            name: 'Study',
            kind: 'check',
            createdAt: fixedInstant.millisecondsSinceEpoch,
          ),
        );
        // 30 min on the habit inside the last 7 days (NPT 2026-03-09).
        await db.into(db.focusSessions).insert(
          FocusSessionsCompanion.insert(
            startedAt: DateTime.utc(2026, 3, 9, 4).millisecondsSinceEpoch,
            endedAt: Value(
              DateTime.utc(2026, 3, 9, 4, 30).millisecondsSinceEpoch,
            ),
            plannedMin: const Value(30),
            mode: 'timer',
            habitId: Value(habitId),
            completed: const Value(1),
          ),
        );
        // 15 min free session inside the window — total only.
        await db.into(db.focusSessions).insert(
          FocusSessionsCompanion.insert(
            startedAt: DateTime.utc(2026, 3, 10, 4).millisecondsSinceEpoch,
            endedAt: Value(
              DateTime.utc(2026, 3, 10, 4, 15).millisecondsSinceEpoch,
            ),
            plannedMin: const Value(15),
            mode: 'timer',
            completed: const Value(1),
          ),
        );
        // 10 min inside the previous 7 days (NPT 2026-02-27).
        await db.into(db.focusSessions).insert(
          FocusSessionsCompanion.insert(
            startedAt: DateTime.utc(2026, 2, 27, 4).millisecondsSinceEpoch,
            endedAt: Value(
              DateTime.utc(2026, 2, 27, 4, 10).millisecondsSinceEpoch,
            ),
            plannedMin: const Value(10),
            mode: 'timer',
            habitId: Value(habitId),
            completed: const Value(1),
          ),
        );
      });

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
                  width: 280,
                  child: SingleChildScrollView(
                    child: CoachCardTile(
                      card: const CoachCardRequest(
                        CoachCardId.focusVsGoal,
                        {'days': 7},
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }

      expect(find.text('Focus · last 7 days'), findsOneWidget);
      expect(find.text('This period'), findsOneWidget);
      expect(find.text('45m'), findsWidgets); // 30 + 15
      expect(find.text('Previous 7 days'), findsOneWidget);
      expect(find.text('10m'), findsWidgets);
      expect(find.text('Per day'), findsOneWidget);
      expect(find.text('6m'), findsWidgets); // 45 / 7 rounded
      expect(find.text('Change'), findsOneWidget);
      expect(find.text('+350%'), findsOneWidget);
      expect(find.text('"Study"'), findsOneWidget);
      expect(find.text('30m'), findsWidgets);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      await tester.pump(Duration.zero);
      await tester.runAsync(() => db.close());
      db = AppDatabase.test(NativeDatabase.memory());
    });
  });

  group('routes', () {
    test('each card opens the tab that owns its data', () {
      expect(
        CoachCardTile.routeOf(CoachCardRequest(CoachCardId.habitsWeek)),
        '/today',
      );
      expect(
        CoachCardTile.routeOf(CoachCardRequest(CoachCardId.fuelToday)),
        '/fuel',
      );
      expect(
        CoachCardTile.routeOf(CoachCardRequest(CoachCardId.weightTrend)),
        '/fuel/weight',
      );
      expect(
        CoachCardTile.routeOf(CoachCardRequest(CoachCardId.walletMonth)),
        '/wallet',
      );
      expect(
        CoachCardTile.routeOf(CoachCardRequest(CoachCardId.budgetStatus)),
        '/wallet',
      );
      expect(
        CoachCardTile.routeOf(CoachCardRequest(CoachCardId.planToday)),
        '/plan',
      );
      expect(
        CoachCardTile.routeOf(CoachCardRequest(CoachCardId.nextExam)),
        '/plan',
      );
      expect(
        CoachCardTile.routeOf(CoachCardRequest(CoachCardId.habitWhatif)),
        '/today',
      );
      expect(
        CoachCardTile.routeOf(CoachCardRequest(CoachCardId.budgetProjection)),
        '/wallet',
      );
      expect(
        CoachCardTile.routeOf(CoachCardRequest(CoachCardId.focusVsGoal)),
        '/focus/stats',
      );
    });
  });
}
