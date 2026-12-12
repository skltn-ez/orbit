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
import 'package:orbit/features/today/ui/today_habit_card.dart';
import 'package:orbit/features/plan/ui/plan_item_sheet.dart';
import 'package:orbit/features/wallet/ui/transaction_sheet.dart';

import '../../helpers/orbit_test_harness.dart';

/// Today's "Create new" speed dial: the FAB, its six actions, the sheet each
/// one opens, and the floating-label budget (`today.menuLabelOpens`).
void main() {
  // Animations off by default: final values on the first frame, nothing
  // left ticking (test/helpers/orbit_test_harness.dart).
  setUp(useOrbitReducedMotion);

  // 2026-03-10 18:16 UTC = 2026-03-11 00:01 NPT (Wednesday).
  final fixedInstant = DateTime.utc(2026, 3, 10, 18, 16);
  const today = '2026-03-11';

  /// `app_settings` key counting speed-dial opens.
  const labelOpensKey = 'today.menuLabelOpens';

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

  Future<void> tapFab(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('create-menu-open')));
    await tester.pumpAndSettle();
  }

  Future<void> openMenu(WidgetTester tester) => tapFab(tester);

  /// A dial button by its semantic label (the floating label chip is
  /// IgnorePointer, so taps must land on the button itself). Scoped to the
  /// CreateMenu subtree so the nav bar's own tab semantics cannot match.
  Finder dialButton(String label) => find.descendant(
    of: find.byType(CreateMenu),
    matching: find.byWidgetPredicate(
      (w) =>
          w is Semantics &&
          w.properties.button == true &&
          w.properties.label == label,
    ),
  );

  Future<String?> labelOpens() async {
    final row = await (db.select(
      db.appSettings,
    )..where((t) => t.key.equals(labelOpensKey))).getSingleOrNull();
    return row?.value;
  }

  testWidgets('Today shows the Create new FAB instead of an AddFab', (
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

  testWidgets('the dial lists all six actions in spec positions', (
    tester,
  ) async {
    await pumpApp(tester);
    await openMenu(tester);

    for (final label in [
      'Fuel',
      'Weight',
      'Expense',
      'Plan entry',
      'To-do',
      'Habit',
    ]) {
      expect(dialButton(label), findsOneWidget, reason: label);
    }

    final fab = tester.getRect(find.byKey(const Key('create-menu-open')));
    // Left row, left to right: Fuel, Weight, Expense.
    final fuel = tester.getRect(dialButton('Fuel'));
    final weight = tester.getRect(dialButton('Weight'));
    final expense = tester.getRect(dialButton('Expense'));
    expect(fuel.right <= weight.left, isTrue);
    expect(weight.right <= expense.left, isTrue);
    expect(expense.right <= fab.left, isTrue);

    // Up column, top to bottom: Plan entry, To-do, Habit (Habit nearest FAB).
    final plan = tester.getRect(dialButton('Plan entry'));
    final todo = tester.getRect(dialButton('To-do'));
    final habit = tester.getRect(dialButton('Habit'));
    expect(plan.bottom <= todo.top, isTrue);
    expect(todo.bottom <= habit.top, isTrue);
    expect(habit.bottom <= fab.top - CreateMenu.dialGap, isTrue);

    await disposeApp(tester);
  });

  testWidgets('labels show on the first three opens, then hide', (
    tester,
  ) async {
    await pumpApp(tester);

    // Opens 1-3: floating labels next to every button. ('Fuel' collides
    // with the nav tab label, so check a column and a row label.)
    for (var i = 1; i <= 3; i++) {
      await openMenu(tester);
      expect(find.text('Plan entry'), findsOneWidget, reason: 'open $i');
      expect(find.text('Expense'), findsOneWidget, reason: 'open $i');
      await tapFab(tester); // close
    }

    // Open 4: buttons remain, labels gone.
    await openMenu(tester);
    expect(dialButton('Plan entry'), findsOneWidget);
    expect(find.text('Plan entry'), findsNothing);
    expect(find.text('Expense'), findsNothing);

    // The counter stops at 3.
    await tester.pump();
    expect(await labelOpens(), '3');

    await disposeApp(tester);
  });

  testWidgets('long-pressing the FAB reveals labels after the budget', (
    tester,
  ) async {
    await pumpApp(tester);
    for (var i = 0; i < 3; i++) {
      await openMenu(tester);
      await tapFab(tester);
    }

    await tester.longPress(find.byKey(const Key('create-menu-open')));
    await tester.pumpAndSettle();

    expect(find.text('Plan entry'), findsOneWidget);
    expect(find.text('Expense'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('tapping Fuel opens the food sheet for today', (tester) async {
    await pumpApp(tester);
    await openMenu(tester);

    await tester.tap(dialButton('Fuel'));
    await tester.pumpAndSettle();

    expect(find.byType(FoodEntrySheet), findsOneWidget);
    // The sheet is seeded with today's date and opens closed.
    expect(
      find.descendant(
        of: find.byType(FoodEntrySheet),
        matching: find.text('Log food'),
      ),
      findsOneWidget,
    );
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

    await tester.tap(dialButton('Weight'));
    await tester.pumpAndSettle();

    expect(find.text('Log weight'), findsWidgets);

    await disposeApp(tester);
  });

  testWidgets('tapping Expense opens the transaction sheet for today', (
    tester,
  ) async {
    await pumpApp(tester);
    await openMenu(tester);

    await tester.tap(dialButton('Expense'));
    await tester.pumpAndSettle();

    expect(find.byType(TransactionSheet), findsOneWidget);
    // Preset to expense (spec 9.4).
    expect(find.text('Add expense'), findsOneWidget);
    expect(find.byTooltip('Switch to income'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Food'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('tapping Plan entry opens the plan sheet for today', (
    tester,
  ) async {
    await pumpApp(tester);
    await openMenu(tester);

    await tester.tap(dialButton('Plan entry'));
    await tester.pumpAndSettle();

    expect(find.byType(PlanItemSheet), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('tapping To-do opens the to-do sheet', (tester) async {
    await pumpApp(tester);
    await openMenu(tester);

    await tester.tap(dialButton('To-do'));
    await tester.pumpAndSettle();

    expect(find.text('New to-do'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byKey(const Key('todo-title'))),
      isNotNull,
    );

    await disposeApp(tester);
  });

  testWidgets('tapping Habit pushes the new-habit form', (tester) async {
    await repo.createHabit(name: 'Read', kind: 'check', scheduleMask: 127);
    await pumpApp(tester);
    await openMenu(tester);

    await tester.tap(dialButton('Habit'));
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

  testWidgets('the last habit card is not covered by the FAB', (tester) async {
    await repo.createHabit(name: 'Read', kind: 'check', scheduleMask: 127);
    await pumpApp(tester);
    // The screen is taller than the test viewport now; bring the row into it.
    await tester.scrollUntilVisible(
      find.byType(TodayHabitCard).last,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    // CreateMenu spans the whole screen (it owns the scrim); the FAB itself
    // is the 58px box around the plus icon.
    // The To-dos quick-add has its own (smaller) plus, so pick the FAB's.
    final plus = tester.getRect(
      find.byWidgetPredicate(
        (w) => w is Icon && w.icon == LucideIcons.plus && w.size == 26,
      ),
    );
    final fabTop = plus.center.dy - AddFab.size / 2;
    final lastRow = tester.getRect(find.byType(TodayHabitCard).last);
    expect(
      fabTop,
      greaterThanOrEqualTo(lastRow.bottom),
      reason: 'the FAB must not cover the last habit card',
    );

    await disposeApp(tester);
  });
}
