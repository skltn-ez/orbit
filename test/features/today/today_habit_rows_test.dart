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
import 'package:orbit/features/habits/data/habit_repository.dart';
import 'package:orbit/features/habits/data/steps_repository.dart';
import 'package:orbit/features/habits/ui/steps_sheet.dart';
import 'package:orbit/features/today/ui/today_habit_card.dart';

import '../../helpers/orbit_test_harness.dart';

/// The three habit card shapes on Today: pending, done and steps.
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

  /// Scrolls back up to the hero (the list builds children lazily, so an
  /// off-screen hero is not in the tree at all).
  Future<void> scrollToTop(WidgetTester tester) async {
    final scrollable = find.byType(Scrollable).first;
    for (var i = 0; i < 2; i++) {
      await tester.drag(scrollable, const Offset(0, 600));
      await tester.pumpAndSettle();
    }
  }

  /// Scrolls the card's tick into view, then taps it.
  Future<void> tapTick(WidgetTester tester, int id) async {
    final tick = find.byKey(Key('habit-card-tick-$id'));
    await tester.ensureVisible(tick);
    await tester.pumpAndSettle();
    await tester.tap(tick);
    await tester.pumpAndSettle();
  }

  /// The accessibility label of the card's tick ("Complete" / "Undo" /
  /// "Open checklist" / "Paused").
  String tickLabel(WidgetTester tester, int id) {
    final semantics = tester.widget<Semantics>(
      find
          .ancestor(
            of: find.byKey(Key('habit-card-tick-$id')),
            matching: find.byType(Semantics),
          )
          .first,
    );
    return semantics.properties.label ?? '';
  }

  testWidgets('pending check card ticks done and back', (tester) async {
    final id = await habits.createHabit(
      name: 'Stretch',
      kind: 'check',
      scheduleMask: 127,
    );
    await pumpApp(tester);

    expect(find.byType(TodayHabitCard), findsOneWidget);
    expect(find.text('No streak yet · Daily'), findsOneWidget);
    expect(tickLabel(tester, id), 'Complete');

    await tapTick(tester, id);
    expect(tickLabel(tester, id), 'Undo');
    expect(find.text('1 day streak · Daily'), findsOneWidget);
    await scrollToTop(tester);
    expect(find.text('1 of 1'), findsOneWidget);
    expect(
      (await (db.select(
        db.habitLogs,
      )..where((t) => t.habitId.equals(id))).get()).single.day,
      today,
    );

    // The done card's tick undoes it.
    await tapTick(tester, id);
    expect(tickLabel(tester, id), 'Complete');
    expect(
      await (db.select(db.habitLogs)..where((t) => t.habitId.equals(id))).get(),
      isEmpty,
    );

    await disposeApp(tester);
  });

  testWidgets('count card opens the log sheet', (tester) async {
    final id = await habits.createHabit(
      name: 'Water',
      kind: 'count',
      target: 8,
      unit: 'glasses',
      scheduleMask: 127,
    );
    await pumpApp(tester);

    await tapTick(tester, id);
    expect(find.text('Save'), findsOneWidget);

    await tester.tap(find.byKey(const Key('log-sheet-close')));
    await tester.pumpAndSettle();
    await disposeApp(tester);
  });

  testWidgets('steps card opens the checklist sheet and logs the count', (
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

    expect(tickLabel(tester, id), 'Open checklist');
    expect(find.byIcon(LucideIcons.listChecks), findsWidgets);

    await tapTick(tester, id);
    expect(find.byType(StepsSheet), findsOneWidget);
    expect(find.text('0 of 4 steps'), findsOneWidget);
    for (final label in ['Step 1', 'Step 2', 'Step 3', 'Step 4']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    // All steps done -> the card counts as done and the log holds 4.
    final logs = await (db.select(
      db.habitLogs,
    )..where((t) => t.habitId.equals(id))).get();
    expect(logs.single.day, today);
    expect(logs.single.value, 4);
    await scrollToTop(tester);
    expect(find.text('1 of 1'), findsOneWidget);

    await disposeApp(tester);
  });
}
