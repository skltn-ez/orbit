import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/app/orbit_app.dart';
import 'package:orbit/app/router.dart';
import 'package:orbit/app/shell_state.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/prefs/prefs_repository.dart';
import 'package:orbit/core/theme/orbit_sizes.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/core/widgets/nav_bar.dart';
import 'package:orbit/features/fuel/data/fuel_repository.dart';
import 'package:orbit/features/habits/data/habit_repository.dart';
import 'package:orbit/features/plan/data/plan_repository.dart';
import 'package:orbit/features/todos/data/todo_repository.dart';
import 'package:orbit/features/wallet/data/wallet_repository.dart';

import '../helpers/orbit_test_harness.dart';

/// The nav pill's scroll-collapse hysteresis is driven by the shell, so it
/// applies on every tab — not just Today.
void main() {
  setUp(useOrbitReducedMotion);

  // 2026-03-11 08:00 NPT (Wednesday 02:15 UTC).
  final fixedInstant = DateTime.utc(2026, 3, 11, 2, 15);
  const today = '2026-03-11';

  late AppDatabase db;
  late ProviderContainer container;
  late HabitRepository habits;
  late PlanRepository plan;
  late FuelRepository fuel;
  late WalletRepository wallet;
  late TodoRepository todos;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(() => fixedInstant),
      ],
    );
    habits = container.read(habitRepositoryProvider);
    plan = container.read(planRepositoryProvider);
    fuel = container.read(fuelRepositoryProvider);
    wallet = container.read(walletRepositoryProvider);
    todos = container.read(todoRepositoryProvider);
    addTearDown(container.dispose);
  });

  Future<void> pumpApp(
    WidgetTester tester, {
    Map<String, String> seeded = const {},
  }) async {
    for (final entry in seeded.entries) {
      await db.into(db.appSettings).insertOnConflictUpdate(
        AppSettingsCompanion.insert(key: entry.key, value: entry.value),
      );
    }
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => fixedInstant),
          nowTickProvider.overrideWith((ref) => Stream.value(fixedInstant)),
        ],
        child: OrbitApp(router: buildOrbitRouter()),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> disposeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await tester.runAsync(() => db.close());
  }

  /// Enough content on every tab that its main list scrolls well past
  /// the 56 px collapse threshold.
  Future<void> seedAllTabs() async {
    for (var i = 0; i < 3; i++) {
      await habits.createHabit(
        name: 'Habit $i',
        kind: 'check',
        scheduleMask: 127,
      );
    }
    for (var i = 0; i < 14; i++) {
      await plan.addItem(
        name: 'Class $i',
        kind: 'class',
        weekdayMask: 127,
        startMinute: 9 * 60 + i * 30,
        endMinute: 10 * 60 + i * 30,
      );
    }
    for (var i = 0; i < 6; i++) {
      await fuel.addFoodEntry(
        day: today,
        meal: 'lunch',
        name: 'Meal $i',
        kcal: 400 + i * 10,
      );
    }
    final cat = await wallet.addCategory(name: 'Food', kind: 'expense');
    for (var i = 0; i < 10; i++) {
      await wallet.addTransaction(
        day: '2026-03-${(i % 10 + 1).toString().padLeft(2, '0')}',
        amountPaisa: 10000 + i * 500,
        kind: 'expense',
        categoryId: cat,
      );
    }
    for (var i = 0; i < 4; i++) {
      await todos.addTodo(title: 'To-do $i');
    }
  }

  /// Centre of slot [i] inside the nav pill (accounts for pill padding).
  Offset slotCenter(WidgetTester tester, int i) {
    final pill = tester.getRect(find.byType(ClipRSuperellipse));
    final slotWidth =
        (pill.width - OrbitSizes.navPillPadding * 2) /
        OrbitTab.values.length;
    return Offset(
      pill.left +
          OrbitSizes.navPillPadding +
          slotWidth * i +
          slotWidth / 2,
      pill.center.dy,
    );
  }

  Future<void> tapTab(WidgetTester tester, int index) async {
    await tester.tapAt(slotCenter(tester, index));
    await tester.pumpAndSettle();
  }

  /// The outermost vertical scroller on the current tab.
  Finder verticalScrollable() => find.byWidgetPredicate(
    (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
  );

  double pillWidth(WidgetTester tester) =>
      tester.getRect(find.byType(ClipRSuperellipse)).width;

  for (final (name, index) in [
    ('Plan', OrbitTab.plan.index),
    ('Fuel', OrbitTab.fuel.index),
    ('Wallet', OrbitTab.wallet.index),
    ('Insights', OrbitTab.insights.index),
  ]) {
    testWidgets('scrolling down on $name compacts the pill', (tester) async {
      await seedAllTabs();
      await pumpApp(tester);
      await tapTab(tester, index);

      await tester.drag(
        verticalScrollable().first,
        const Offset(0, -200),
      );
      await tester.pumpAndSettle();

      expect(orbitCollapse.value, 1);
      expect(pillWidth(tester), OrbitSizes.navPillCompactWidth);

      await disposeApp(tester);
    });
  }

  testWidgets('the Plan day strip is horizontal and never compacts', (
    tester,
  ) async {
    await seedAllTabs();
    await pumpApp(tester);
    await tapTab(tester, OrbitTab.plan.index);

    final strip = find.byWidgetPredicate(
      (w) =>
          w is Scrollable &&
          (w.axisDirection == AxisDirection.left ||
              w.axisDirection == AxisDirection.right),
    );
    expect(strip, findsWidgets);
    await tester.drag(strip.first, const Offset(-160, 0));
    await tester.pumpAndSettle();

    expect(orbitCollapse.value, 0);
    expect(pillWidth(tester), OrbitSizes.navPillWidth);

    await disposeApp(tester);
  });

  testWidgets('switching tabs expands the pill again', (tester) async {
    await seedAllTabs();
    await pumpApp(tester);

    // Compact on Today.
    await tester.drag(verticalScrollable().first, const Offset(0, -120));
    await tester.pumpAndSettle();
    expect(orbitCollapse.value, 1);

    await tapTab(tester, OrbitTab.fuel.index);
    expect(orbitCollapse.value, 0);
    expect(pillWidth(tester), OrbitSizes.navPillWidth);

    await disposeApp(tester);
  });

  testWidgets('prefs.shrinkNav off: the pill never compacts on any tab', (
    tester,
  ) async {
    await seedAllTabs();
    await pumpApp(tester, seeded: {prefsShrinkNavKey: '0'});
    await tapTab(tester, OrbitTab.wallet.index);

    await tester.drag(verticalScrollable().first, const Offset(0, -120));
    await tester.pumpAndSettle();

    expect(pillWidth(tester), OrbitSizes.navPillWidth);
    expect(find.text('Insights'), findsOneWidget);

    await disposeApp(tester);
  });
}
