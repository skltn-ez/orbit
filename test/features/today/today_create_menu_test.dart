import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:orbit/app/orbit_app.dart';
import 'package:orbit/app/router.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/core/widgets/add_fab.dart';
import 'package:orbit/core/widgets/create_menu.dart';
import 'package:orbit/features/fuel/ui/food_entry_sheet.dart';
import 'package:orbit/features/habits/data/habit_repository.dart';
import 'package:orbit/features/habits/ui/habit_tile.dart';
import 'package:orbit/features/plan/ui/plan_item_sheet.dart';
import 'package:orbit/features/wallet/ui/transaction_sheet.dart';

import '../../helpers/orbit_test_harness.dart';

/// Today's "Create new" menu: the pill, its five actions, and the sheet each
/// one opens.
void main() {
  // Animations off by default: final values on the first frame, nothing
  // left ticking (test/helpers/orbit_test_harness.dart).
  setUp(useOrbitReducedMotion);

  // 2026-03-10 18:16 UTC = 2026-03-11 00:01 NPT (Wednesday).
  final fixedInstant = DateTime.utc(2026, 3, 10, 18, 16);
  const today = '2026-03-11';

  late AppDatabase db;
  late HabitRepository repo;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(() => fixedInstant),
      ],
    );
    repo = container.read(habitRepositoryProvider);
    addTearDown(container.dispose);
  });

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => fixedInstant),
          // One fixed tick: nothing keeps ticking, so settling is safe.
          nowTickProvider.overrideWith((ref) => Stream.value(fixedInstant)),
        ],
        child: OrbitApp(router: buildOrbitRouter()),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Unmount + flush drift's stream-cancel timers, then close the DB for real
  /// (DECISIONS #19/#21).
  Future<void> disposeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await tester.runAsync(() => db.close());
  }

  Future<void> openMenu(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('create-menu-open')));
    await tester.pumpAndSettle();
  }

  testWidgets('Today shows the Create new pill instead of a FAB', (
    tester,
  ) async {
    await pumpApp(tester);

    expect(find.byType(CreateMenu), findsOneWidget);
    // Icon only: the label is the accessibility name.
    expect(find.byKey(const Key('create-menu-open')), findsOneWidget);
    expect(find.text('Create new'), findsNothing);
    expect(tester.takeException(), isNull);

    await disposeApp(tester);
  });

  testWidgets('the menu lists all six actions in order', (tester) async {
    await pumpApp(tester);
    await openMenu(tester);

    for (final label in [
      'Food',
      'Weight',
      'Expense',
      'Plan entry',
      'To-do',
      'New habit',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    // Order: the menu renders left to right, top to bottom.
    final xs = [
      for (final label in ['Food', 'Weight', 'Expense'])
        tester.getCenter(find.text(label)).dx,
    ];
    expect(xs[0] < xs[1] && xs[1] < xs[2], isTrue);
    expect(
      tester.getCenter(find.text('Food')).dy,
      lessThan(tester.getCenter(find.text('Plan entry')).dy),
    );

    await disposeApp(tester);
  });

  testWidgets('tapping Food opens the food sheet for today', (tester) async {
    await pumpApp(tester);
    await openMenu(tester);

    await tester.tap(find.text('Food'));
    await tester.pumpAndSettle();

    expect(find.byType(FoodEntrySheet), findsOneWidget);
    // The sheet is seeded with today's date and opens closed.
    expect(find.text('Add food'), findsOneWidget);
    expect(
      tester.widget<FoodEntrySheet>(find.byType(FoodEntrySheet)).day,
      today,
    );

    await disposeApp(tester);
  });

  testWidgets('tapping Weight opens the weight sheet for today', (
    tester,
  ) async {
    await pumpApp(tester);
    await openMenu(tester);

    await tester.tap(find.text('Weight'));
    await tester.pumpAndSettle();

    expect(find.text('Log weight'), findsWidgets);

    await disposeApp(tester);
  });

  testWidgets('tapping Expense opens the transaction sheet for today', (
    tester,
  ) async {
    await pumpApp(tester);
    await openMenu(tester);

    await tester.tap(find.text('Expense'));
    await tester.pumpAndSettle();

    expect(find.byType(TransactionSheet), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('tapping Plan entry opens the plan sheet for today', (
    tester,
  ) async {
    await pumpApp(tester);
    await openMenu(tester);

    await tester.tap(find.text('Plan entry'));
    await tester.pumpAndSettle();

    expect(find.byType(PlanItemSheet), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('tapping To-do opens the to-do sheet', (tester) async {
    await pumpApp(tester);
    await openMenu(tester);

    await tester.tap(find.text('To-do'));
    await tester.pumpAndSettle();

    expect(find.text('New to-do'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byKey(const Key('todo-title'))),
      isNotNull,
    );

    await disposeApp(tester);
  });

  testWidgets('tapping New habit pushes the new-habit form', (tester) async {
    await repo.createHabit(name: 'Read', kind: 'check', scheduleMask: 127);
    await pumpApp(tester);
    await openMenu(tester);

    await tester.tap(find.text('New habit'));
    await tester.pumpAndSettle();

    // The form screen's title and its name field.
    expect(find.text('New habit'), findsWidgets);
    expect(
      find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.hintText == 'e.g. Morning run',
      ),
      findsOneWidget,
    );

    await disposeApp(tester);
  });

  testWidgets('the last habit row is not covered by the pill', (tester) async {
    await repo.createHabit(name: 'Read', kind: 'check', scheduleMask: 127);
    await pumpApp(tester);
    // The screen is taller than the test viewport now; bring the row into it.
    await tester.scrollUntilVisible(
      find.byType(HabitTile).last,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    // CreateMenu spans the whole screen (it owns the scrim); the pill itself
    // is the 58px box around the plus icon.
    // The To-dos quick-add has its own (smaller) plus, so pick the pill's.
    final plus = tester.getRect(
      find.byWidgetPredicate(
        (w) => w is Icon && w.icon == LucideIcons.plus && w.size == 26,
      ),
    );
    final pillTop = plus.center.dy - AddFab.size / 2;
    final lastRow = tester.getRect(find.byType(HabitTile).last);
    expect(
      pillTop,
      greaterThanOrEqualTo(lastRow.bottom),
      reason: 'the pill must not cover the last habit row',
    );

    await disposeApp(tester);
  });
}
