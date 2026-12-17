import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/app/orbit_app.dart';
import 'package:orbit/app/router.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/prefs/prefs_repository.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/features/habits/data/habit_repository.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../../helpers/orbit_test_harness.dart';

/// Widget tests for the habit screens after the redesign restyle:
/// the new/edit habit sheet, the pause sheet and the habit detail
/// calendar. Real drift DB in memory + fixed clock:
/// 2026-03-10 18:16 UTC = 2026-03-11 00:01 NPT (Wednesday).
void main() {
  // Animations off by default: final values on the first frame, nothing
  // left ticking (test/helpers/orbit_test_harness.dart).
  setUp(useOrbitReducedMotion);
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
  /// `db.close()` can await drift's cleanup futures (DECISIONS #21).
  Future<void> disposeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await tester.runAsync(() => db.close());
  }

  /// Scrolls Today content up so rows near the bottom clear the floating
  /// nav bar and Create button (they can sit under them at scroll offset 0).
  Future<void> scrollClearOfChrome(WidgetTester tester) async {
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -160));
    await tester.pumpAndSettle();
  }

  /// Scrolls back up to the hero.
  Future<void> scrollToTop(WidgetTester tester) async {
    final scrollable = find.byType(Scrollable).first;
    for (var i = 0; i < 2; i++) {
      await tester.drag(scrollable, const Offset(0, 600));
      await tester.pumpAndSettle();
    }
  }

  /// Scrolls the card's tick button into view, then taps it.
  Future<void> tapHabitAction(WidgetTester tester, int id) async {
    final action = find.byKey(Key('habit-card-tick-$id'));
    await tester.ensureVisible(action);
    await tester.pumpAndSettle();
    await tester.tap(action);
    await tester.pumpAndSettle();
  }

  /// The name field on the habit sheet (only TextField with this hint).
  Finder nameField() => find.byWidgetPredicate(
    (w) => w is TextField && w.decoration?.hintText == 'e.g. Morning run',
  );

  Finder targetValue() => find.byKey(const Key('habit-target-value'));

  Finder saveCta() => find.byKey(const Key('habit-save'));

  /// The sheet CTA is enabled when its inner InkWell has an onTap.
  bool saveEnabled(WidgetTester tester) =>
      tester
          .widget<InkWell>(
            find.descendant(of: saveCta(), matching: find.byType(InkWell)),
          )
          .onTap !=
      null;

  /// Scrolls [finder] into view inside the sheet's scroll view, then taps.
  Future<void> scrollTo(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
  }

  Future<void> tapSave(WidgetTester tester, String label) async {
    await scrollTo(tester, find.text(label));
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  Future<void> openAddForm(WidgetTester tester) async {
    await tester.tap(find.text('Add your first habit'));
    await tester.pumpAndSettle();
    expect(find.text('New habit'), findsOneWidget);
  }

  /// Opens the habit detail screen by tapping the habit's name on Today.
  Future<void> openDetail(WidgetTester tester, String name) async {
    await scrollClearOfChrome(tester);
    await tester.tap(find.text(name));
    await tester.pumpAndSettle();
  }

  /// The detail page's scrolling ListView — the last Scrollable that
  /// actually scrolls (the month GridView is NeverScrollable).
  Finder pageScrollable() => find.byWidgetPredicate(
    (w) => w is Scrollable && w.physics is! NeverScrollableScrollPhysics,
  );

  /// Scrolls [finder] into view on the detail page's ListView.
  Future<void> scrollPageTo(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: pageScrollable().last,
    );
    await tester.pumpAndSettle();
  }

  Future<int> seedHabit({
    String name = 'Read',
    String kind = 'check',
    int? target,
    String? unit,
    int mask = 127,
    String? icon,
  }) => repo.createHabit(
    name: name,
    kind: kind,
    target: target,
    unit: unit,
    scheduleMask: mask,
    icon: icon,
  );

  group('habit sheet', () {
    testWidgets('empty state offers Add your first habit in the hero', (
      tester,
    ) async {
      await pumpApp(tester);
      expect(find.text('Welcome to Orbit'), findsOneWidget);
      expect(find.text('Add your first habit'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('add a check habit via the sheet -> appears on Today', (
      tester,
    ) async {
      await pumpApp(tester);
      await openAddForm(tester);

      // Save is disabled until the name is non-empty.
      expect(saveEnabled(tester), isFalse);

      await tester.enterText(nameField(), 'Meditate');
      await tester.pump();
      expect(saveEnabled(tester), isTrue);

      await tapSave(tester, 'Create habit');

      expect(find.text('Meditate'), findsOneWidget);
      expect(find.text('0 of 1'), findsOneWidget);
      expect(find.text('No streak yet · Daily'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('icon grid saves the lucide name', (tester) async {
      await pumpApp(tester);
      await openAddForm(tester);

      await tester.tap(find.byKey(const Key('habit-icon-moon')));
      await tester.pump();
      await scrollTo(tester, nameField());
      await tester.enterText(nameField(), 'Sleep early');
      await tester.pump();
      await tapSave(tester, 'Create habit');

      final habit = (await repo.getHabits()).single;
      expect(habit.icon, 'moon');
      await disposeApp(tester);
    });

    testWidgets('emoji grid saves the emoji and Today renders it', (
      tester,
    ) async {
      await pumpApp(tester);
      await openAddForm(tester);

      await tester.tap(find.byKey(const Key('glyph-tab-emoji')));
      await tester.pump();
      final tile = find.byKey(const Key('glyph-emoji-🏃'));
      await tester.ensureVisible(tile);
      await tester.pumpAndSettle();
      await tester.tap(tile);
      await tester.pump();

      await scrollTo(tester, nameField());
      await tester.enterText(nameField(), 'Morning run');
      await tester.pump();
      await tapSave(tester, 'Create habit');

      final habit = (await repo.getHabits()).single;
      expect(habit.icon, '🏃');
      expect(find.text('🏃'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('typed emoji in the picker is stored', (tester) async {
      await pumpApp(tester);
      await openAddForm(tester);

      await tester.tap(find.byKey(const Key('glyph-tab-emoji')));
      await tester.pump();
      await tester.enterText(find.byKey(const Key('glyph-type-emoji')), '🍎');
      await tester.pump();

      await scrollTo(tester, nameField());
      await tester.enterText(nameField(), 'Eat fruit');
      await tester.pump();
      await tapSave(tester, 'Create habit');

      final habit = (await repo.getHabits()).single;
      expect(habit.icon, '🍎');
      await disposeApp(tester);
    });

    testWidgets('Done by Focus card defaults to Off and stores null', (
      tester,
    ) async {
      await pumpApp(tester);
      await openAddForm(tester);
      expect(find.text('Done by Focus'), findsOneWidget);
      expect(
        find.text('Ticks itself after 25 min of Focus on it'),
        findsOneWidget,
      );
      // The minutes stepper only appears while the toggle is On.
      expect(find.byKey(const Key('focus-minutes-plus')), findsNothing);

      await scrollTo(tester, nameField());
      await tester.enterText(nameField(), 'Read');
      await tester.pump();
      await tapSave(tester, 'Create habit');

      final habit = (await repo.getHabits()).single;
      expect(habit.focusMinutes, isNull);
      await disposeApp(tester);
    });

    testWidgets('Done by Focus On + stepper writes focus_minutes', (
      tester,
    ) async {
      await pumpApp(tester);
      await openAddForm(tester);

      await scrollTo(tester, find.byKey(const Key('habit-focus-on')));
      await tester.tap(find.byKey(const Key('habit-focus-on')));
      await tester.pump();
      expect(find.text('Focus minutes'), findsOneWidget);
      expect(find.text('25 min'), findsOneWidget);

      // Step 5 up to 30, then save.
      await scrollTo(tester, find.byKey(const Key('focus-minutes-plus')));
      await tester.tap(find.byKey(const Key('focus-minutes-plus')));
      await tester.pump();
      expect(find.text('30 min'), findsOneWidget);

      await scrollTo(tester, nameField());
      await tester.enterText(nameField(), 'Deep work');
      await tester.pump();
      await tapSave(tester, 'Create habit');

      final habit = (await repo.getHabits()).single;
      expect(habit.focusMinutes, 30);
      await disposeApp(tester);
    });

    testWidgets('stepper clamps at 5 and 180 minutes', (tester) async {
      await pumpApp(tester);
      await openAddForm(tester);

      await scrollTo(tester, find.byKey(const Key('habit-focus-on')));
      await tester.tap(find.byKey(const Key('habit-focus-on')));
      await tester.pump();

      // Down to the floor.
      for (var i = 0; i < 4; i++) {
        await scrollTo(tester, find.byKey(const Key('focus-minutes-minus')));
        await tester.tap(find.byKey(const Key('focus-minutes-minus')));
        await tester.pump();
      }
      expect(find.text('5 min'), findsOneWidget);
      // At the floor the minus button is disabled.
      final minus = tester.widget<InkWell>(
        find.descendant(
          of: find.byKey(const Key('focus-minutes-minus')),
          matching: find.byType(InkWell),
        ),
      );
      expect(minus.onTap, isNull);

      // Up to the ceiling.
      for (var i = 0; i < 35; i++) {
        await scrollTo(tester, find.byKey(const Key('focus-minutes-plus')));
        await tester.tap(find.byKey(const Key('focus-minutes-plus')));
        await tester.pump();
      }
      expect(find.text('180 min'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('sheet fits 320px with 1.3x text and the keyboard open', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await pumpApp(tester);
      await openAddForm(tester);

      // Focus the name field, then simulate the keyboard covering the
      // bottom ~40% of the screen: the sheet must scroll, not overflow.
      await tester.tap(nameField());
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('New habit'), findsOneWidget);

      await tester.tap(find.byKey(const Key('habit-sheet-close')));
      await tester.pumpAndSettle();
      await disposeApp(tester);
    });

    testWidgets('form validation: name and days required', (tester) async {
      await pumpApp(tester);
      await openAddForm(tester);

      // Switch Type to Count: the target stepper always holds a valid
      // value, so only the name gates Save.
      await scrollTo(tester, find.text('Count'));
      await tester.tap(find.text('Count'));
      await tester.pump();
      await scrollTo(tester, nameField());
      await tester.enterText(nameField(), 'Water');
      await tester.pump();
      expect(saveEnabled(tester), isTrue);

      // Custom schedule is the default: deselect every day -> disabled.
      await scrollTo(tester, find.byKey(const Key('habit-day-0')));
      for (var i = 0; i < 7; i++) {
        await tester.tap(find.byKey(Key('habit-day-$i')));
        await tester.pump();
      }
      expect(saveEnabled(tester), isFalse);
      await disposeApp(tester);
    });

    testWidgets('target stepper clamps count 1..999 and duration 5..600', (
      tester,
    ) async {
      await pumpApp(tester);
      await openAddForm(tester);

      String targetText() => tester.widget<Text>(targetValue()).data ?? '';

      await scrollTo(tester, find.text('Count'));
      await tester.tap(find.text('Count'));
      await tester.pump();
      expect(targetText(), '10');

      // Down to the floor: 10 -> 1, then it sticks.
      for (var i = 0; i < 12; i++) {
        await scrollTo(tester, find.byKey(const Key('habit-target-minus')));
        await tester.tap(find.byKey(const Key('habit-target-minus')));
        await tester.pump();
      }
      expect(targetText(), '1');

      // Switching to Duration re-clamps into 5..600 step 5: 1 -> 5.
      await scrollTo(tester, find.text('Duration'));
      await tester.tap(find.text('Duration'));
      await tester.pump();
      expect(targetText(), '5');
      await scrollTo(tester, find.byKey(const Key('habit-target-minus')));
      await tester.tap(find.byKey(const Key('habit-target-minus')));
      await tester.pump();
      expect(targetText(), '5');

      // One tap is one duration step (5 min).
      await tester.tap(find.byKey(const Key('habit-target-plus')));
      await tester.pump();
      expect(targetText(), '10');
      await disposeApp(tester);
    });

    testWidgets('target stepper clamps at 999 in edit mode', (tester) async {
      await seedHabit(name: 'Big', kind: 'count', target: 999);
      await pumpApp(tester);

      await scrollClearOfChrome(tester);
      await tester.tap(find.text('Manage'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(LucideIcons.pencil).first);
      await tester.pumpAndSettle();

      expect(tester.widget<Text>(targetValue()).data, '999');
      await scrollTo(tester, find.byKey(const Key('habit-target-plus')));
      await tester.tap(find.byKey(const Key('habit-target-plus')));
      await tester.pump();
      expect(tester.widget<Text>(targetValue()).data, '999');
      await disposeApp(tester);
    });

    testWidgets('Weekdays preset writes the Mon-Fri mask', (tester) async {
      await pumpApp(tester);
      await openAddForm(tester);
      await scrollTo(tester, nameField());
      await tester.enterText(nameField(), 'Gym');
      await tester.pump();

      await scrollTo(tester, find.text('Weekdays'));
      await tester.tap(find.text('Weekdays'));
      await tester.pump();
      await tapSave(tester, 'Create habit');
      final habit = (await repo.getHabits()).single;
      expect(habit.scheduleMask, 31);
      await disposeApp(tester);
    });

    testWidgets('Weekly preset writes an even-spread mask', (tester) async {
      await pumpApp(tester);
      await openAddForm(tester);
      await scrollTo(tester, nameField());
      await tester.enterText(nameField(), 'Swim');
      await tester.pump();

      await scrollTo(tester, find.text('Weekly'));
      await tester.tap(find.text('Weekly'));
      await tester.pump();
      expect(find.text('Times per week'), findsOneWidget);

      // Default is 3x/week (Mon/Wed/Sat = mask 37); + -> 4x -> Mon/Wed/Fri/Sat.
      await scrollTo(tester, find.byKey(const Key('weekly-plus')));
      await tester.tap(find.byKey(const Key('weekly-plus')));
      await tester.pump();
      await tapSave(tester, 'Create habit');

      final habit = (await repo.getHabits()).single;
      expect(habit.scheduleMask, 53);
      await disposeApp(tester);
    });

    testWidgets('edit mode: Edit habit title, Save CTA, Pause and Archive', (
      tester,
    ) async {
      await seedHabit(name: 'Temp');
      await pumpApp(tester);

      await scrollClearOfChrome(tester);
      await tester.tap(find.text('Manage'));
      await tester.pumpAndSettle();
      expect(find.text('Manage habits'), findsOneWidget);
      await tester.tap(find.byIcon(LucideIcons.pencil).first);
      await tester.pumpAndSettle();

      expect(find.text('Edit habit'), findsOneWidget);
      expect(find.text('Save'), findsOneWidget);
      expect(find.text('Pause habit…'), findsOneWidget);
      expect(find.text('Archive'), findsWidgets);
      expect(find.text('Done by Focus'), findsOneWidget);
      expect(saveEnabled(tester), isTrue);

      // The schedule-change helper still appears.
      await scrollTo(tester, find.text('Weekdays'));
      await tester.tap(find.text('Weekdays'));
      await tester.pump();
      expect(
        find.text('Past streaks are recalculated with the new schedule.'),
        findsOneWidget,
      );
      await disposeApp(tester);
    });

    testWidgets('edit sheet: Done by Focus Off clears focus_minutes', (
      tester,
    ) async {
      final id = await seedHabit(name: 'Temp');
      await repo.updateHabit(id, focusMinutes: 20);
      await pumpApp(tester);

      await scrollClearOfChrome(tester);
      await tester.tap(find.text('Manage'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(LucideIcons.pencil).first);
      await tester.pumpAndSettle();

      // The stored 20 min shows in the helper and the stepper is visible.
      expect(
        find.text('Ticks itself after 20 min of Focus on it'),
        findsOneWidget,
      );
      expect(find.text('20 min'), findsOneWidget);

      await scrollTo(tester, find.byKey(const Key('habit-focus-off')));
      await tester.tap(find.byKey(const Key('habit-focus-off')));
      await tester.pump();
      expect(find.byKey(const Key('focus-minutes-plus')), findsNothing);

      await scrollTo(tester, find.text('Save'));
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect((await repo.getHabits()).single.focusMinutes, isNull);
      await disposeApp(tester);
    });

    testWidgets('archive removes habit from Today; unarchive restores it', (
      tester,
    ) async {
      await seedHabit(name: 'Temp');
      await pumpApp(tester);
      expect(find.text('Temp'), findsOneWidget);

      // Manage -> edit sheet -> Archive -> confirm.
      await scrollClearOfChrome(tester);
      await tester.tap(find.text('Manage'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(LucideIcons.pencil).first);
      await tester.pumpAndSettle();
      await scrollTo(tester, find.byKey(const Key('habit-archive')));
      await tester.tap(find.byKey(const Key('habit-archive')));
      await tester.pumpAndSettle();
      expect(find.text('Archive habit?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('orbit-confirm-action')));
      await tester.pumpAndSettle();

      // The sheet and the route both popped: back on Manage, the habit is
      // in the Archived section.
      expect(find.text('Manage habits'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Archived (1)'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Archived (1)'), findsOneWidget);

      // Back on Today the habit is gone.
      await tester.tap(find.bySemanticsLabel('Back'));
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
      await tester.scrollUntilVisible(
        find.text('Unarchive'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Unarchive'));
      await tester.pumpAndSettle();

      await tester.tap(find.bySemanticsLabel('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Temp'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('edit sheet pause button opens the pause sheet', (
      tester,
    ) async {
      final id = await seedHabit(name: 'Read');
      await pumpApp(tester);

      await scrollClearOfChrome(tester);
      await tester.tap(find.text('Manage'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(LucideIcons.pencil).first);
      await tester.pumpAndSettle();
      await scrollTo(tester, find.byKey(const Key('habit-pause')));
      await tester.tap(find.byKey(const Key('habit-pause')));
      await tester.pumpAndSettle();

      expect(find.text('Pause habit'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      // Still inside the edit sheet.
      expect(find.text('Edit habit'), findsOneWidget);
      final habit = await (db.select(
        db.habits,
      )..where((t) => t.id.equals(id))).getSingle();
      expect(habit.pausedFrom, isNull);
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
      expect(find.textContaining('1 day streak'), findsWidgets);

      await tapHabitAction(tester, id);
      await scrollToTop(tester);
      expect(find.text('0 of 1'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('count habit: tick opens sheet, slider value saved', (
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
      await tapHabitAction(tester, id);
      expect(find.byType(TextField), findsNothing);
      await tester.tap(find.byKey(const Key('log-chip-+1')));
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      var logs = await (db.select(
        db.habitLogs,
      )..where((t) => t.habitId.equals(id))).get();
      expect(logs.single.value, 1);

      await tapHabitAction(tester, id);
      expect(find.text('Save'), findsOneWidget);
      // The sheet reopens on the stored 1: step back to 0, then +10.
      await tester.tap(find.byKey(const Key('log-minus')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('log-chip-+10')));
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      logs = await (db.select(
        db.habitLogs,
      )..where((t) => t.habitId.equals(id))).get();
      expect(logs.single.value, 10);
      await disposeApp(tester);
    });

    testWidgets('duration habit: tap opens sheet, chips set minutes', (
      tester,
    ) async {
      final id = await seedHabit(
        name: 'Read',
        kind: 'duration',
        target: 30,
        unit: 'min',
      );
      await pumpApp(tester);

      await tapHabitAction(tester, id);
      expect(find.byType(TextField), findsNothing);
      expect(find.text('/ 30 min'), findsOneWidget);

      await tester.tap(find.byKey(const Key('log-chip-+30')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('log-chip-+15')));
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      final logs = await (db.select(
        db.habitLogs,
      )..where((t) => t.habitId.equals(id))).get();
      expect(logs.single.value, 45);
      await disposeApp(tester);
    });

    testWidgets('duration stays selectable in the Type segment', (
      tester,
    ) async {
      await pumpApp(tester);
      await openAddForm(tester);
      // The icon grid is taller than the sheet, so the Type segment is
      // below the fold: scroll it into view before tapping.
      await scrollTo(tester, find.text('Duration'));
      await tester.tap(find.text('Duration'));
      await tester.pump();
      expect(find.text('Target (minutes)'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('unscheduled habit sits in the collapsed section but can log', (
      tester,
    ) async {
      // Friday-only habit; today is Wednesday.
      final id = await seedHabit(name: 'Friday review', mask: 16);
      await pumpApp(tester);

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

      await tapHabitAction(tester, id);
      final logs = await db.select(db.habitLogs).get();
      expect(logs, hasLength(1));
      expect(logs.single.day, today);
      await disposeApp(tester);
    });
  });

  group('habit detail', () {
    testWidgets('shows stat tiles and the month calendar', (tester) async {
      await seedHabit(name: 'Walk');
      await pumpApp(tester);

      await openDetail(tester, 'Walk');
      expect(find.text('Walk'), findsWidgets);
      expect(find.text('Current streak'), findsOneWidget);
      expect(find.text('Best streak'), findsOneWidget);
      expect(find.text('Last 30 days'), findsOneWidget);
      expect(find.text('Strength'), findsOneWidget);
      // Today is 2026-03-11 -> March 2026.
      expect(find.text('March'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await disposeApp(tester);
    });

    testWidgets('meta line shows Done by Focus state', (tester) async {
      await seedHabit(name: 'Walk');
      await repo.createHabit(
        name: 'Deep work',
        kind: 'check',
        scheduleMask: 127,
        focusMinutes: 45,
      );
      await pumpApp(tester);

      await openDetail(tester, 'Walk');
      expect(find.text('Done by Focus: off'), findsOneWidget);

      await tester.tap(find.byIcon(LucideIcons.chevronLeft).first);
      await tester.pumpAndSettle();
      await openDetail(tester, 'Deep work');
      expect(find.text('Done by Focus after 45 min'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('calendar day tap marks done and undo clears it', (
      tester,
    ) async {
      final id = await seedHabit(name: 'Walk');
      // An early log moves the start day back so past days are editable.
      await repo.upsertHabitLog(habitId: id, day: '2026-03-01', value: 1);
      await pumpApp(tester);

      await openDetail(tester, 'Walk');

      // Yesterday (2026-03-10, Tuesday) is scheduled and missed.
      await scrollPageTo(tester, find.byKey(const ValueKey('cal-2026-03-10')));
      await tester.tap(find.byKey(const ValueKey('cal-2026-03-10')));
      await tester.pumpAndSettle();
      expect(find.text('10 Mar · Missed'), findsOneWidget);
      await scrollPageTo(tester, find.text('Mark done'));
      await tester.tap(find.text('Mark done'));
      await tester.pumpAndSettle();
      var logs =
          (await (db.select(
                db.habitLogs,
              )..where((t) => t.habitId.equals(id))).get())
              .where((l) => l.day == '2026-03-10')
              .toList();
      expect(logs.single.value, 1);
      expect(find.text('10 Mar · Done'), findsOneWidget);
      await scrollPageTo(tester, find.text('Undo'));
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      logs =
          (await (db.select(
                db.habitLogs,
              )..where((t) => t.habitId.equals(id))).get())
              .where((l) => l.day == '2026-03-10')
              .toList();
      expect(logs, isEmpty);
      expect(find.text('10 Mar · Missed'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('future and unscheduled days are not tappable', (tester) async {
      // Wednesday-only habit with an early Wednesday log.
      final id = await seedHabit(name: 'Wed', mask: 4);
      await repo.upsertHabitLog(habitId: id, day: '2026-03-04', value: 1);
      await pumpApp(tester);

      await openDetail(tester, 'Wed');

      // Tomorrow is future -> tap does nothing, no selection strip.
      await scrollPageTo(tester, find.byKey(const ValueKey('cal-2026-03-12')));
      await tester.tap(find.byKey(const ValueKey('cal-2026-03-12')));
      await tester.pumpAndSettle();
      expect(find.text('Mark done'), findsNothing);
      expect(find.text('Undo'), findsNothing);

      // 2026-03-10 was a Tuesday: unscheduled -> not editable.
      await scrollPageTo(tester, find.byKey(const ValueKey('cal-2026-03-10')));
      await tester.tap(find.byKey(const ValueKey('cal-2026-03-10')));
      await tester.pumpAndSettle();
      expect(find.text('Mark done'), findsNothing);
      expect(find.text('Undo'), findsNothing);

      // Today (Wednesday) is scheduled and editable.
      await scrollPageTo(tester, find.byKey(const ValueKey('cal-$today')));
      await tester.tap(find.byKey(const ValueKey('cal-$today')));
      await tester.pumpAndSettle();
      expect(find.text('11 Mar · Missed'), findsOneWidget);
      expect(find.text('Mark done'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('detail stats row shows Strength value', (tester) async {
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

      await openDetail(tester, 'Water');
      expect(find.text('Strength'), findsOneWidget);
      expect(find.text('87'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await disposeApp(tester);
    });

    testWidgets('detail stats row shows "-" for an unscored habit', (
      tester,
    ) async {
      await seedHabit(name: 'Fresh');
      await pumpApp(tester);

      await openDetail(tester, 'Fresh');
      expect(find.text('Strength'), findsOneWidget);
      // Last 30 days + Strength are both unscored -> two dashes.
      expect(find.text('-'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
      await disposeApp(tester);
    });

    testWidgets('edit pencil opens the edit sheet; X returns to detail', (
      tester,
    ) async {
      await seedHabit(name: 'Walk');
      await pumpApp(tester);

      await openDetail(tester, 'Walk');
      await tester.tap(find.byKey(const Key('habit-detail-edit')));
      await tester.pumpAndSettle();
      expect(find.text('Edit habit'), findsOneWidget);

      await tester.tap(find.byKey(const Key('habit-sheet-close')));
      await tester.pumpAndSettle();
      expect(find.text('Current streak'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('archive from detail pops back to Today', (tester) async {
      await seedHabit(name: 'Temp');
      await pumpApp(tester);

      await openDetail(tester, 'Temp');
      await scrollPageTo(tester, find.byKey(const Key('habit-detail-archive')));
      await tester.tap(find.byKey(const Key('habit-detail-archive')));
      await tester.pumpAndSettle();
      expect(find.text('Archive habit?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('orbit-confirm-action')));
      await tester.pumpAndSettle();

      expect(find.text('Temp'), findsNothing);
      await disposeApp(tester);
    });

    testWidgets('paused habit shows the pause note; pause sheet resumes', (
      tester,
    ) async {
      final id = await seedHabit(name: 'Read');
      await repo.pauseHabit(id, today, today);
      await pumpApp(tester);

      // Paused habits sit in Today's collapsed Paused group.
      await tester.scrollUntilVisible(
        find.text('Paused (1)'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Paused (1)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Read'));
      await tester.pumpAndSettle();

      // The pause note sits in the actions block at the bottom of the page.
      await scrollPageTo(tester, find.byKey(const Key('habit-detail-pause')));
      expect(find.textContaining('Paused'), findsWidgets);
      await tester.tap(find.byKey(const Key('habit-detail-pause')));
      await tester.pumpAndSettle();
      expect(find.text('Edit pause'), findsOneWidget);
      await tester.tap(find.byKey(const Key('pause-resume')));
      await tester.pumpAndSettle();

      final habit = await (db.select(
        db.habits,
      )..where((t) => t.id.equals(id))).getSingle();
      expect(habit.pausedFrom, isNull);
      await disposeApp(tester);
    });
  });

  group('week starts', () {
    /// Seeds `prefs.weekStart = sun` the way the dropped Preferences row
    /// (v0.21, #56) would have. Week grids must ignore it (QUESTIONS #15).
    Future<void> seedSunWeekStart() => db
        .into(db.appSettings)
        .insertOnConflictUpdate(
          AppSettingsCompanion.insert(key: prefsWeekStartKey, value: 'sun'),
        );

    testWidgets('habit form: the Custom day row still starts on Monday', (
      tester,
    ) async {
      await seedSunWeekStart();
      await pumpApp(tester);
      await openAddForm(tester);

      await scrollTo(tester, find.byKey(const Key('habit-day-0')));
      // Keys are weekday bits (Mon=0..Sun=6); a stored 'sun' must not move
      // the row, so Monday stays leftmost and Sunday last.
      final monday = tester.getTopLeft(find.byKey(const Key('habit-day-0')));
      final tuesday = tester.getTopLeft(find.byKey(const Key('habit-day-1')));
      final sunday = tester.getTopLeft(find.byKey(const Key('habit-day-6')));
      expect(monday.dx, lessThan(tuesday.dx));
      expect(sunday.dx, greaterThan(monday.dx));
      await disposeApp(tester);
    });

    testWidgets('habit detail: calendar columns still start on Monday', (
      tester,
    ) async {
      await seedHabit(name: 'Read');
      await seedSunWeekStart();
      await pumpApp(tester);
      await openDetail(tester, 'Read');

      // March 2026 opens on a Sunday. Under a Monday start it is the last
      // column of the first row; Monday the 2nd opens the second row.
      await scrollPageTo(tester, find.byKey(const Key('cal-2026-03-01')));
      final sunday = tester.getTopLeft(find.byKey(const Key('cal-2026-03-01')));
      final monday = tester.getTopLeft(find.byKey(const Key('cal-2026-03-02')));
      expect(monday.dy, greaterThan(sunday.dy));
      expect(monday.dx, lessThan(sunday.dx));
      await disposeApp(tester);
    });
  });

  group('pushed pages', () {
    testWidgets('manage habits title shows at 1.3x text on a 320px screen '
        'without overflow', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await seedHabit(name: 'Read');
      await pumpApp(tester);
      await tester.tap(find.text('Manage'));
      await tester.pumpAndSettle();

      expect(find.text('Manage habits'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await disposeApp(tester);
    });

    testWidgets('habit detail title shows at 1.3x text on a 320px screen '
        'without overflow', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await seedHabit(name: 'Morning run');
      await pumpApp(tester);
      await openDetail(tester, 'Morning run');

      expect(find.text('Morning run'), findsWidgets);
      expect(find.byKey(const Key('habit-detail-edit')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await disposeApp(tester);
    });
  });
}
