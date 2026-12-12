import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/app/orbit_app.dart';
import 'package:orbit/app/router.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/features/habits/data/habit_repository.dart';
import 'package:orbit/features/habits/data/steps_repository.dart';
import 'package:orbit/features/today/ui/today_habit_card.dart';
import 'package:orbit/features/habits/ui/steps_sheet.dart';

import '../../helpers/orbit_test_harness.dart';

/// Steps habits in the UI: the checklist card, the day checklist sheet and the
/// transaction that keeps habit_logs.value in sync.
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

  /// Scrolls Today content up so rows near the bottom clear the floating
  /// nav bar and Create button (they can sit under them at scroll offset 0).
  Future<void> scrollClearOfChrome(WidgetTester tester) async {
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -160));
    await tester.pumpAndSettle();
  }

  /// Scrolls the row's action button into view, then taps it.
  Future<void> tapHabitAction(WidgetTester tester, int id) async {
    final action = find.byKey(Key('habit-card-tick-$id'));
    await tester.ensureVisible(action);
    await tester.pumpAndSettle();
    await tester.tap(action);
    await tester.pumpAndSettle();
  }

  Future<int> seedStepsHabit({int count = 4}) async {
    final habitId = await habits.createHabit(
      name: 'Morning routine',
      kind: 'count',
      scheduleMask: 127,
    );
    await steps.setSteps(habitId, [
      for (var i = 0; i < count; i++) (id: null, title: 'Step ${i + 1}'),
    ]);
    return habitId;
  }

  testWidgets('the card opens the checklist sheet', (tester) async {
    final habitId = await seedStepsHabit();
    await pumpApp(tester);

    expect(find.byType(TodayHabitCard), findsOneWidget);

    await tapHabitAction(tester, habitId);

    expect(find.byType(StepsSheet), findsOneWidget);
    expect(find.text('Morning routine'), findsWidgets);
    expect(find.text('0 of 4 steps'), findsOneWidget);
    for (final label in ['Step 1', 'Step 2', 'Step 3', 'Step 4']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }

    await disposeApp(tester);
  });

  testWidgets('checking two steps writes 2 to habit_logs', (tester) async {
    final habitId = await seedStepsHabit();
    await pumpApp(tester);
    await tapHabitAction(tester, habitId);

    await tester.tap(find.text('Step 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Step 2'));
    await tester.pumpAndSettle();
    expect(find.text('2 of 4 steps'), findsOneWidget);

    // One habit log for today with value 2 (written in the same transaction).
    final logs = await (db.select(
      db.habitLogs,
    )..where((t) => t.habitId.equals(habitId))).get();
    expect(logs.single.day, today);
    expect(logs.single.value, 2);

    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    // 2 of 4 is not done: the card stays pending.
    expect(find.byType(TodayHabitCard), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('un-checking the last step removes the day log', (tester) async {
    final habitId = await seedStepsHabit(count: 2);
    await pumpApp(tester);
    await tapHabitAction(tester, habitId);

    await tester.tap(find.text('Step 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Step 1'));
    await tester.pumpAndSettle();

    final logs = await (db.select(
      db.habitLogs,
    )..where((t) => t.habitId.equals(habitId))).get();
    expect(logs, isEmpty);
    expect(find.text('0 of 2 steps'), findsOneWidget);

    await disposeApp(tester);
  });

  /// The sheet CTA is enabled when its inner InkWell has an onTap.
  bool saveEnabled(WidgetTester tester) =>
      tester
          .widget<InkWell>(
            find.descendant(
              of: find.byKey(const Key('habit-save')),
              matching: find.byType(InkWell),
            ),
          )
          .onTap !=
      null;

  testWidgets('the habit editor offers Steps and saves a checklist', (
    tester,
  ) async {
    await pumpApp(tester);
    // Empty state -> the new-habit sheet.
    await tester.tap(find.text('Add your first habit'));
    await tester.pumpAndSettle();
    expect(find.text('New habit'), findsOneWidget);

    await tester.enterText(
      find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.hintText == 'e.g. Morning run',
      ),
      'Morning routine',
    );
    await tester.pump();

    // Switch to Steps: two empty rows appear. The icon grid pushes the Type
    // segment below the fold, so the sheet has to be scrolled first.
    await tester.ensureVisible(find.text('Steps'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Steps'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('step-field-0')), findsOneWidget);
    expect(find.byKey(const Key('step-field-1')), findsOneWidget);

    Future<void> scrollTo(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
    }

    // Save is disabled until both rows are named.
    await scrollTo(tester, find.byKey(const Key('habit-save')));
    expect(saveEnabled(tester), isFalse);

    await scrollTo(tester, find.byKey(const Key('step-field-0')));
    await tester.enterText(find.byKey(const Key('step-field-0')), 'Water');
    await scrollTo(tester, find.byKey(const Key('step-field-1')));
    await tester.enterText(find.byKey(const Key('step-field-1')), 'Stretch');
    await tester.pump();
    expect(saveEnabled(tester), isTrue);

    // A third step can be added (and must be named to save).
    await scrollTo(tester, find.byKey(const Key('add-step')));
    await tester.tap(find.byKey(const Key('add-step')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('step-field-2')), findsOneWidget);
    await scrollTo(tester, find.byKey(const Key('habit-save')));
    expect(saveEnabled(tester), isFalse);
    await scrollTo(tester, find.byKey(const Key('step-field-2')));
    await tester.enterText(find.byKey(const Key('step-field-2')), 'Meds');
    await tester.pump();
    expect(saveEnabled(tester), isTrue);

    await scrollTo(tester, find.byKey(const Key('habit-save')));
    await tester.tap(find.text('Create habit'));
    await tester.pumpAndSettle();

    // Back on Today: a steps habit with its checklist, target 3.
    final habit = (await habits.getHabits()).single;
    expect(habit.name, 'Morning routine');
    expect(habit.kind, 'count');
    expect(habit.target, 3);
    expect((await steps.getSteps(habit.id)).map((s) => s.title), [
      'Water',
      'Stretch',
      'Meds',
    ]);
    expect(find.text('Morning routine'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('editing a steps habit loads its checklist', (tester) async {
    final habitId = await seedStepsHabit(count: 3);
    await pumpApp(tester);

    await scrollClearOfChrome(tester);
    await tester.tap(find.text('Morning routine'));
    await tester.pumpAndSettle();
    // Detail screen -> pencil -> edit sheet.
    await tester.tap(find.byKey(const Key('habit-detail-edit')));
    await tester.pumpAndSettle();

    expect(find.text('Edit habit'), findsOneWidget);
    expect(find.byKey(const Key('step-field-0')), findsOneWidget);
    expect(find.byKey(const Key('step-field-2')), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('step-field-1')))
          .controller!
          .text,
      'Step 2',
    );

    Future<void> scrollTo(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
    }

    // Renaming + removing one step and saving keeps target in sync.
    await scrollTo(tester, find.byKey(const Key('step-field-1')));
    await tester.enterText(find.byKey(const Key('step-field-1')), 'Renamed');
    await tester.pump();
    await scrollTo(tester, find.byTooltip('Remove step').last);
    await tester.tap(find.byTooltip('Remove step').last);
    await tester.pumpAndSettle();
    await scrollTo(tester, find.byKey(const Key('habit-save')));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final rows = await steps.getSteps(habitId);
    expect(rows.map((s) => s.title), ['Step 1', 'Renamed']);
    expect((await habits.getHabits()).single.target, 2);

    await disposeApp(tester);
  });
}
