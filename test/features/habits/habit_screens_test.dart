import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/app/orbit_app.dart';
import 'package:orbit/app/router.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/theme/orbit_colors.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/features/habits/data/habit_repository.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../../helpers/orbit_test_harness.dart';

/// Widget tests for the Phase-2b habit screens.
/// Real drift DB in memory + fixed clock:
/// 2026-03-10 18:16 UTC = 2026-03-11 00:01 NPT (Wednesday).
void main() {
  // Animations off by default: final values on the first frame, nothing
  // left ticking (test/helpers/orbit_test_harness.dart).
  setUp(useOrbitReducedMotion);
  final fixedInstant = DateTime.utc(2026, 3, 10, 18, 16);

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
        ],
        child: OrbitApp(router: buildOrbitRouter()),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Unmounts the app, flushes drift's stream-cancel timers, then closes
  /// the DB for real. Must be the last call in every testWidgets: the
  /// framework auto-unmounts after the test body and fails on pending
  /// timers, so providers must be disposed (and their zero-timer fired)
  /// before that happens. `runAsync` escapes the fake-async zone so
  /// `db.close()` can await drift's cleanup futures (DECISIONS #19).
  Future<void> disposeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    // pumpAndSettle keeps elapsing fake time until no frames are scheduled,
    // which fires every chained drift stream-cancel timer.
    await tester.pumpAndSettle();
    await tester.runAsync(() => db.close());
  }

  /// Scrolls back up to the hero.
  Future<void> scrollToTop(WidgetTester tester) async {
    final scrollable = find.byType(Scrollable).first;
    for (var i = 0; i < 2; i++) {
      await tester.drag(scrollable, const Offset(0, 600));
      await tester.pumpAndSettle();
    }
  }

  /// Scrolls Today content up so rows near the bottom clear the floating
  /// nav bar and Create button (they can sit under them at scroll offset 0).
  Future<void> scrollClearOfChrome(WidgetTester tester) async {
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -160));
    await tester.pumpAndSettle();
  }

  /// Scrolls the card's tick button into view, then taps it.
  Future<void> tapHabitAction(WidgetTester tester, int id) async {
    final action = find.byKey(Key('habit-card-tick-$id'));
    await tester.ensureVisible(action);
    await tester.pumpAndSettle();
    await tester.tap(action);
    await tester.pumpAndSettle();
  }

  /// The name field on the habit form (only TextField in check mode).
  Finder nameField() => find.byWidgetPredicate(
    (w) => w is TextField && w.decoration?.hintText == 'e.g. Morning run',
  );

  Finder targetField() => find.byWidgetPredicate(
    (w) => w is TextField && w.decoration?.hintText == '8',
  );

  Future<void> openAddForm(WidgetTester tester) async {
    await tester.tap(find.text('Add your first habit'));
    await tester.pumpAndSettle();
    expect(find.text('New habit'), findsOneWidget);
  }

  Future<int> seedHabit({
    String name = 'Read',
    String kind = 'check',
    int? target,
    String? unit,
    int mask = 127,
  }) => repo.createHabit(
    name: name,
    kind: kind,
    target: target,
    unit: unit,
    scheduleMask: mask,
  );

  testWidgets('empty state offers Add your first habit in the hero', (
    tester,
  ) async {
    await pumpApp(tester);
    expect(find.text('Welcome to Orbit'), findsOneWidget);
    expect(find.text('Add your first habit'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('add a check habit via the form -> appears on Today', (
    tester,
  ) async {
    await pumpApp(tester);
    await openAddForm(tester);

    // Save is disabled until the name is non-empty.
    FilledButton saveButton() => tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Add habit'),
    );
    expect(saveButton().onPressed, isNull);

    await tester.enterText(nameField(), 'Meditate');
    await tester.pump();
    expect(saveButton().onPressed, isNotNull);

    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Add habit'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add habit'));
    await tester.pumpAndSettle();

    expect(find.text('Meditate'), findsOneWidget);
    expect(find.text('0 of 1'), findsOneWidget);
    expect(find.text('No streak yet · Daily'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('form validation: count needs a target, days required', (
    tester,
  ) async {
    await pumpApp(tester);
    await openAddForm(tester);

    FilledButton saveButton() => tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Add habit'),
    );

    await tester.tap(find.text('Count'));
    await tester.pump();
    await tester.enterText(nameField(), 'Water');
    await tester.pump();
    // Target missing -> still disabled.
    expect(saveButton().onPressed, isNull);

    await tester.enterText(targetField(), '8');
    await tester.pump();
    expect(saveButton().onPressed, isNotNull);

    // Deselect every day -> disabled again.
    for (final day in ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']) {
      await tester.tap(find.text(day).first);
      await tester.pump();
    }
    expect(saveButton().onPressed, isNull);
    await disposeApp(tester);
  });

  testWidgets('check habit tap toggles done and updates summary + streak', (
    tester,
  ) async {
    final id = await seedHabit(name: 'Stretch');
    await pumpApp(tester);

    expect(find.text('0 of 1'), findsOneWidget);
    await tapHabitAction(tester, id);
    await scrollToTop(tester);

    expect(find.text('1 of 1'), findsOneWidget);
    // Once in the hero streak, once on the done row caption.
    expect(find.textContaining('1 day streak'), findsWidgets);

    // Tap the done row's check -> clears the log.
    await tapHabitAction(tester, id);
    await scrollToTop(tester);
    expect(find.text('0 of 1'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('count habit: tick opens sheet, exact value saved', (
    tester,
  ) async {
    final id = await seedHabit(
      name: 'Water',
      kind: 'count',
      target: 8,
      unit: 'glasses',
    );
    await pumpApp(tester);

    expect(find.text('Water'), findsOneWidget);
    // The tick opens the log sheet (the card shows no hidden +1).
    await tapHabitAction(tester, id);
    await tester.enterText(find.byType(TextField).last, '1');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    var logs = await (db.select(
      db.habitLogs,
    )..where((t) => t.habitId.equals(id))).get();
    expect(logs.single.value, 1);

    // Reopen the sheet via the tick and set an above-target value.
    await tapHabitAction(tester, id);
    expect(find.text('Save'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, '10');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    // Above-target values are stored as real values.
    logs = await (db.select(
      db.habitLogs,
    )..where((t) => t.habitId.equals(id))).get();
    expect(logs.single.value, 10);
    await disposeApp(tester);
  });

  testWidgets('duration habit: tap opens sheet, enter minutes', (tester) async {
    final id = await seedHabit(
      name: 'Read',
      kind: 'duration',
      target: 30,
      unit: 'min',
    );
    await pumpApp(tester);

    await tapHabitAction(tester, id);
    expect(find.text('Minutes'), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, '45');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final logs = await (db.select(
      db.habitLogs,
    )..where((t) => t.habitId.equals(id))).get();
    expect(logs.single.value, 45);
    await disposeApp(tester);
  });

  testWidgets('unscheduled habit sits in the collapsed section but can log', (
    tester,
  ) async {
    // Friday-only habit; today is Wednesday.
    final id = await seedHabit(name: 'Friday review', mask: 16);
    await pumpApp(tester);

    // The habits section sits below the fold in the lazy list: scroll it
    // into view once, then the group header exists to find and tap.
    await tester.scrollUntilVisible(
      find.text('Not scheduled today (1)'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Not scheduled today (1)'), findsOneWidget);
    expect(find.text('Friday review'), findsNothing);

    await tester.tap(find.text('Not scheduled today (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Friday review'), findsOneWidget);

    // Logging on an unscheduled day is allowed (SPEC rule 2: the log is
    // recorded but does not extend the streak).
    await tapHabitAction(tester, id);
    final logs = await db.select(db.habitLogs).get();
    expect(logs, hasLength(1));
    expect(logs.single.day, '2026-03-11');
    await disposeApp(tester);
  });

  testWidgets('archive removes habit from Today; unarchive restores it', (
    tester,
  ) async {
    await seedHabit(name: 'Temp');
    await pumpApp(tester);
    expect(find.text('Temp'), findsOneWidget);

    // Manage -> edit -> archive.
    await scrollClearOfChrome(tester);
    await tester.tap(find.text('Manage'));
    await tester.pumpAndSettle();
    expect(find.text('Manage habits'), findsOneWidget);
    await tester.tap(find.byIcon(LucideIcons.pencil).first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Archive habit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archive habit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archive').last);
    await tester.pumpAndSettle();

    // Archive pops the form back to Manage, where the habit now sits in
    // the Archived section.
    expect(find.text('Manage habits'), findsOneWidget);
    expect(find.text('Archived (1)'), findsOneWidget);

    // Back on Today the habit is gone (custom arrowLeft back button).
    await tester.tap(find.byIcon(LucideIcons.arrowLeft));
    await tester.pumpAndSettle();
    expect(find.text('Temp'), findsNothing);
    expect(find.textContaining('of 1'), findsNothing);

    // Manage again -> Archived section -> Unarchive.
    await Scrollable.ensureVisible(
      tester.element(find.text('Manage')),
      alignment: 0.5,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Manage'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Unarchive'));
    await tester.pumpAndSettle();

    // Pop back to Today.
    await tester.tap(find.byIcon(LucideIcons.arrowLeft));
    await tester.pumpAndSettle();
    expect(find.text('Temp'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('edit schedule shows the recalculation helper', (tester) async {
    await seedHabit(name: 'Gym');
    await pumpApp(tester);
    await scrollClearOfChrome(tester);
    await tester.tap(find.text('Manage'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(LucideIcons.pencil).first);
    await tester.pumpAndSettle();

    expect(find.text('Edit habit'), findsOneWidget);
    // Switch to Weekdays preset -> mask changes -> helper appears.
    await tester.ensureVisible(find.text('Weekdays'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Weekdays'));
    await tester.pump();
    expect(
      find.text('Past streaks are recalculated with the new schedule.'),
      findsOneWidget,
    );
    await disposeApp(tester);
  });

  testWidgets('detail screen shows stats and heatmap; cell tap logs a day', (
    tester,
  ) async {
    final id = await seedHabit(name: 'Walk');
    await repo.upsertHabitLog(habitId: id, day: '2026-03-10', value: 1);
    await pumpApp(tester);

    // Open detail by tapping the habit name.
    await scrollClearOfChrome(tester);
    await tester.tap(find.text('Walk'));
    await tester.pumpAndSettle();
    expect(find.text('Last 12 weeks'), findsOneWidget);
    expect(find.text('Current'), findsOneWidget);
    expect(find.text('Best'), findsOneWidget);

    // Tap yesterday's heatmap cell (2026-03-10, Wednesday, past).
    await tester.tap(find.byKey(const ValueKey('heat-2026-03-10')));
    await tester.pumpAndSettle();
    expect(find.text('Mark done'), findsOneWidget);
    await tester.tap(find.text('Mark done'));
    await tester.pumpAndSettle();

    // Sheet closed; stats still show a streak.
    expect(find.text('Mark done'), findsNothing);
    expect(tester.takeException(), isNull);
    await disposeApp(tester);
  });

  testWidgets('detail stats row shows Strength in lilac', (tester) async {
    // Water-like count habit: 15 days, one half day and one missed day ->
    // strength 87 (see docs/phase2/STRENGTH.md). Today is 2026-03-11.
    final id = await seedHabit(name: 'Water', kind: 'count', target: 8);
    for (var age = 0; age < 15; age++) {
      final day = DateTime.utc(
        2026,
        3,
        11,
      ).subtract(Duration(days: age)).toIso8601String().substring(0, 10);
      final value = switch (age) {
        1 => 4,
        3 => 0,
        _ => 8,
      };
      await repo.upsertHabitLog(habitId: id, day: day, value: value);
    }
    await pumpApp(tester);

    await scrollClearOfChrome(tester);
    await tester.tap(find.text('Water'));
    await tester.pumpAndSettle();
    expect(find.text('Water'), findsOneWidget);
    expect(find.text('Strength'), findsOneWidget);
    expect(find.text('87'), findsOneWidget);

    final strengthText = tester.widget<Text>(find.text('87'));
    final colors = Theme.of(
      tester.element(find.text('Strength')),
    ).extension<OrbitColors>();
    expect(strengthText.style?.color, colors!.habit);

    expect(tester.takeException(), isNull);
    await disposeApp(tester);
  });

  testWidgets('detail stats row shows "-" for an unscored habit', (
    tester,
  ) async {
    await seedHabit(name: 'Fresh');
    await pumpApp(tester);

    await scrollClearOfChrome(tester);
    await tester.tap(find.text('Fresh'));
    await tester.pumpAndSettle();
    expect(find.text('Strength'), findsOneWidget);
    // Strength + 7 days + 30 days are all unscored -> three dashes.
    expect(find.text('-'), findsNWidgets(3));
    expect(tester.takeException(), isNull);
    await disposeApp(tester);
  });

  testWidgets('paused habit sits in the collapsed Paused section', (
    tester,
  ) async {
    final id = await seedHabit(name: 'Travel');
    // Today is 2026-03-11; pause covers just today.
    await repo.pauseHabit(id, '2026-03-11', '2026-03-11');
    await pumpApp(tester);

    expect(find.text('Travel'), findsNothing);
    // The paused habit leaves the hero/summary counts.
    expect(find.textContaining('of 1'), findsNothing);

    await tester.scrollUntilVisible(
      find.text('Paused (1)'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Paused (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Travel'), findsOneWidget);
    expect(find.text('Paused'), findsOneWidget);

    // The paused card's tick has no action and announces "Paused".
    final action = tester.widget<InkWell>(
      find.byKey(Key('habit-card-tick-$id')),
    );
    expect(action.onTap, isNull);
    final semantics = tester.widget<Semantics>(
      find
          .ancestor(
            of: find.byKey(Key('habit-card-tick-$id')),
            matching: find.byType(Semantics),
          )
          .first,
    );
    expect(semantics.properties.label, 'Paused');
    await disposeApp(tester);
  });

  testWidgets('pause sheet saves a window and resume clears it', (
    tester,
  ) async {
    final id = await seedHabit(name: 'Read');
    await pumpApp(tester);

    // Detail -> menu -> Pause habit…
    await scrollClearOfChrome(tester);
    await tester.tap(find.text('Read'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(LucideIcons.moreVertical));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pause habit…'));
    await tester.pumpAndSettle();
    expect(find.text('Pause habit'), findsOneWidget);

    // From = today via the date picker (initial date is today).
    await tester.tap(find.byKey(const Key('pause-from')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pause-save')));
    await tester.pumpAndSettle();

    var habit = await (db.select(
      db.habits,
    )..where((t) => t.id.equals(id))).getSingle();
    expect(habit.pausedFrom, '2026-03-11');
    expect(habit.pausedUntil, isNull);
    // The detail header now shows the pause note.
    expect(find.textContaining('Paused from'), findsOneWidget);

    // Reopen the sheet and resume.
    await tester.tap(find.byIcon(LucideIcons.moreVertical));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pause habit…'));
    await tester.pumpAndSettle();
    expect(find.text('Edit pause'), findsOneWidget);
    await tester.tap(find.byKey(const Key('pause-resume')));
    await tester.pumpAndSettle();

    habit = await (db.select(
      db.habits,
    )..where((t) => t.id.equals(id))).getSingle();
    expect(habit.pausedFrom, isNull);
    expect(habit.pausedUntil, isNull);
    expect(find.textContaining('Paused from'), findsNothing);
    await disposeApp(tester);
  });
}
