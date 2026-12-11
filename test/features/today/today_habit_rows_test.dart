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
import 'package:orbit/core/widgets/animated_progress_bar.dart';
import 'package:orbit/features/habits/data/habit_repository.dart';
import 'package:orbit/features/habits/data/steps_repository.dart';
import 'package:orbit/features/habits/ui/steps_sheet.dart';

import '../../helpers/orbit_test_harness.dart';

/// The three habit row shapes on Today: pending, done block and steps.
void main() {
  setUp(useOrbitReducedMotion);

  // 2026-03-10 18:16 UTC = 2026-03-11 00:01 NPT (Wednesday).
  final fixedInstant = DateTime.utc(2026, 3, 10, 18, 16);
  const today = '2026-03-11';

  late AppDatabase db;
  late HabitRepository habits;
  late StepsRepository steps;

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
    addTearDown(container.dispose);
  });

  Future<void> pumpApp(WidgetTester tester) async {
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
    await tester.pump();
    await tester.pump(Duration.zero);
    await tester.runAsync(() => db.close());
  }

  Future<void> tapAction(WidgetTester tester, int id) async {
    final action = find.byKey(Key('habit-action-$id'));
    await tester.ensureVisible(action);
    await tester.pumpAndSettle();
    await tester.tap(action);
    await tester.pumpAndSettle();
  }

  testWidgets('pending check row turns into a done block and back', (
    tester,
  ) async {
    final id = await habits.createHabit(
      name: 'Stretch',
      kind: 'check',
      scheduleMask: 127,
    );
    await pumpApp(tester);

    expect(find.text('Stretch'), findsOneWidget);
    expect(find.text('Tap to check off'), findsOneWidget);

    await tapAction(tester, id);
    expect(find.textContaining('Done'), findsWidgets);
    // The all-done hero also draws a check disc, so scope to the row.
    expect(
      find.descendant(
        of: find.byKey(Key('habit-action-$id')),
        matching: find.byIcon(LucideIcons.check),
      ),
      findsOneWidget,
    );
    expect(
      (await (db.select(db.habitLogs)..where((t) => t.habitId.equals(id))).get())
          .single
          .day,
      today,
    );

    // The done row's check undoes it.
    await tapAction(tester, id);
    expect(find.text('Tap to check off'), findsOneWidget);
    expect(
      await (db.select(db.habitLogs)..where((t) => t.habitId.equals(id))).get(),
      isEmpty,
    );

    await disposeApp(tester);
  });

  testWidgets('count row shows its value and opens the log sheet', (
    tester,
  ) async {
    final id = await habits.createHabit(
      name: 'Water',
      kind: 'count',
      target: 8,
      unit: 'glasses',
      scheduleMask: 127,
    );
    await pumpApp(tester);

    expect(find.text('0 / 8 glasses'), findsOneWidget);
    await tapAction(tester, id);
    expect(find.text('Save'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await disposeApp(tester);
  });

  testWidgets('steps row shows the bar, "/ steps" and opens the sheet', (
    tester,
  ) async {
    final id = await habits.createHabit(
      name: 'Morning routine',
      kind: 'count',
      scheduleMask: 127,
    );
    await steps.setSteps(id, [
      for (var i = 0; i < 4; i++) (id: null, title: 'Step ${i + 1}'),
    ]);
    await pumpApp(tester);

    expect(find.text('0 / 4 steps'), findsOneWidget);
    expect(find.byType(AnimatedProgressBar), findsWidgets);
    expect(find.byIcon(LucideIcons.listChecks), findsWidgets);

    await tapAction(tester, id);
    expect(find.byType(StepsSheet), findsOneWidget);
    for (final label in ['Step 1', 'Step 2', 'Step 3', 'Step 4']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    // All steps done -> the row is a done block with the count in its caption.
    expect(find.textContaining('4 / 4 steps'), findsOneWidget);
    expect(find.byIcon(LucideIcons.check), findsWidgets);

    await disposeApp(tester);
  });
}
