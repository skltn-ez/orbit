import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/app/orbit_app.dart';
import 'package:orbit/app/router.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/features/fuel/data/fuel_repository.dart';
import 'package:orbit/features/habits/data/habit_repository.dart';
import 'package:orbit/features/habits/data/steps_repository.dart';
import 'package:orbit/features/plan/data/plan_repository.dart';
import 'package:orbit/features/todos/data/todo_repository.dart';

import '../../helpers/orbit_test_harness.dart';

/// The whole Today screen on the narrowest phone at the largest font scale.
void main() {
  setUp(useOrbitReducedMotion);

  // 2026-03-11 08:00 NPT (Wednesday 02:15 UTC).
  final fixedInstant = DateTime.utc(2026, 3, 11, 2, 15);
  const today = '2026-03-11';

  late AppDatabase db;
  late HabitRepository habits;
  late StepsRepository steps;
  late TodoRepository todos;
  late FuelRepository fuel;
  late PlanRepository plan;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(() => fixedInstant),
      ],
    );
    habits = container.read(habitRepositoryProvider);
    steps = container.read(stepsRepositoryProvider);
    todos = container.read(todoRepositoryProvider);
    fuel = container.read(fuelRepositoryProvider);
    plan = container.read(planRepositoryProvider);
    addTearDown(container.dispose);
  });

  testWidgets('no overflow at 320 px with a 1.3 text scale', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    // Every section has content: done habit, pending count habit, steps
    // habit, to-dos, a food entry (Fuel block) and a block later today.
    final done = await habits.createHabit(
      name: 'Stretch',
      kind: 'check',
      scheduleMask: 127,
    );
    await habits.upsertHabitLog(habitId: done, day: today, value: 1);
    await habits.createHabit(
      name: 'Water',
      kind: 'count',
      target: 8,
      unit: 'glasses',
      scheduleMask: 127,
    );
    final withSteps = await habits.createHabit(
      name: 'Morning routine',
      kind: 'count',
      scheduleMask: 127,
    );
    await steps.setSteps(withSteps, [
      for (var i = 0; i < 4; i++) (id: null, title: 'Step ${i + 1}'),
    ]);
    await todos.addTodo(title: 'Pay the electricity bill');
    await fuel.addFoodEntry(
      day: today,
      meal: 'breakfast',
      name: 'Oats',
      kcal: 320,
    );
    await plan.addItem(
      name: 'Math class',
      kind: 'class',
      weekdayMask: 127,
      startMinute: 10 * 60,
      endMinute: 11 * 60,
    );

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

    // Title and nav bar label.
    expect(find.text('Today'), findsWidgets);
    expect(find.byKey(const Key('today-hero')), findsOneWidget);
    expect(find.byKey(const Key('glance-fuel')), findsOneWidget);
    expect(find.byKey(const Key('glance-wallet')), findsOneWidget);
    expect(find.byKey(const Key('today-next-up')), findsOneWidget);

    // Walk the whole list so every lazy child is laid out at this size.
    for (var i = 0; i < 6; i++) {
      await tester.drag(
        find.byType(Scrollable).first,
        const Offset(0, -220),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
    expect(find.byKey(const Key('todo-add-row')), findsOneWidget);

    // Teardown: unmount, flush drift timers, close the DB for real.
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    await tester.pump(Duration.zero);
    await tester.runAsync(() => db.close());
  });
}
