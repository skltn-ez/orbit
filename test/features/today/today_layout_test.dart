import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/app/orbit_app.dart';
import 'package:orbit/app/router.dart';
import 'package:orbit/app/shell_state.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/prefs/prefs_repository.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/features/fuel/data/fuel_repository.dart';
import 'package:orbit/features/habits/data/habit_repository.dart';
import 'package:orbit/features/habits/data/steps_repository.dart';
import 'package:orbit/features/plan/data/plan_repository.dart';
import 'package:orbit/features/settings/ui/settings_screen.dart';
import 'package:orbit/features/todos/data/todo_repository.dart';
import 'package:orbit/features/today/ui/today_habit_card.dart';
import 'package:orbit/features/today/ui/today_habits_section.dart';

import '../../helpers/orbit_test_harness.dart';

/// Measured height of a Today habit card at the default test viewport;
/// pinned so the 24 px dash row cannot silently grow the card again.
const double _expectedHabitCardHeight = 114;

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

  Future<void> pumpToday(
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

  /// Unmount + flush drift timers, then close the DB for real.
  Future<void> disposeToday(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await tester.runAsync(() => db.close());
  }

  /// The "Today" title at a given font size. The header morphs
  /// continuously, so the size is a pure function of the scroll offset —
  /// at rest it is 34, fully collapsed 28, fractional in between.
  Finder todayTitleAt(double fontSize) => find.byWidgetPredicate(
    (w) => w is Text && w.data == 'Today' && w.style?.fontSize == fontSize,
  );

  testWidgets('rest header: date line, Today title, 48dp settings', (
    tester,
  ) async {
    await pumpToday(tester);

    expect(find.text('Wednesday, 11 Mar'), findsOneWidget);
    // Rest layout uses tabTitle (34); nothing renders at 28 yet.
    expect(todayTitleAt(34), findsOneWidget);
    expect(todayTitleAt(28), findsNothing);
    expect(find.byKey(const Key('today-settings')), findsOneWidget);
    expect(
      tester.getSize(find.byKey(const Key('today-settings'))),
      const Size(48, 48),
    );
    // Nav pill is at rest: labels visible.
    expect(find.text('Insights'), findsOneWidget);
    expect(orbitCollapse.value, 0);

    // The rest settings button is the live one.
    await tester.tap(find.byKey(const Key('today-settings')));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);

    await disposeToday(tester);
  });

  testWidgets('scrolling past the header collapse drives title, nav pill', (
    tester,
  ) async {
    // Enough content to scroll.
    await habits.createHabit(name: 'Read', kind: 'check', scheduleMask: 127);
    await todos.addTodo(title: 'Pay the bill');
    await pumpToday(tester);

    await tester.drag(find.byType(Scrollable).first, const Offset(0, -120));
    await tester.pumpAndSettle();

    expect(orbitCollapse.value, 1);
    // Fully collapsed: the title is at its 28 px end state and the date
    // line has left the semantics tree.
    expect(todayTitleAt(28), findsOneWidget);
    expect(
      tester.widget<ExcludeSemantics>(
        find
            .ancestor(
              of: find.text('Wednesday, 11 Mar'),
              matching: find.byType(ExcludeSemantics),
            )
            .first,
      ).excluding,
      isTrue,
    );
    // The settings button shrank 48 -> 44 with the header.
    expect(
      tester.getSize(find.byKey(const Key('today-settings'))),
      const Size(44, 44),
    );
    // Icon-only nav: tab labels are gone.
    expect(find.text('Insights'), findsNothing);

    // The same button stays live at the compact size.
    await tester.tap(find.byKey(const Key('today-settings')));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);

    await disposeToday(tester);
  });

  testWidgets('a 40 px scroll leaves the title between 28 and 34', (
    tester,
  ) async {
    await habits.createHabit(name: 'Read', kind: 'check', scheduleMask: 127);
    await todos.addTodo(title: 'Pay the bill');
    await pumpToday(tester);

    await tester.drag(find.byType(Scrollable).first, const Offset(0, -40));
    await tester.pumpAndSettle();

    // Continuous morph: the title font is strictly between its end
    // states — never snapped, never stuck at a threshold.
    final title = tester.widget<Text>(
      find.byWidgetPredicate(
        (w) =>
            w is Text &&
            w.data == 'Today' &&
            (w.style?.fontSize ?? 0) > 11,
      ),
    );
    final size = title.style!.fontSize!;
    expect(size, greaterThan(28));
    expect(size, lessThan(34));
    // 40 px is under the 56 px collapse threshold: the nav pill stays full.
    expect(orbitCollapse.value, 0);
    expect(find.text('Insights'), findsOneWidget);

    await disposeToday(tester);
  });

  testWidgets('scrolling up 20 px re-expands the nav pill', (tester) async {
    await habits.createHabit(name: 'Read', kind: 'check', scheduleMask: 127);
    await todos.addTodo(title: 'Pay the bill');
    await pumpToday(tester);

    await tester.drag(find.byType(Scrollable).first, const Offset(0, -120));
    await tester.pumpAndSettle();
    expect(orbitCollapse.value, 1);
    expect(find.text('Insights'), findsNothing);

    // Hysteresis: more than 12 px back up from the peak expands again.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 20));
    await tester.pumpAndSettle();

    expect(orbitCollapse.value, 0);
    expect(find.text('Insights'), findsOneWidget);

    await disposeToday(tester);
  });

  testWidgets('reduce motion: the nav pill reaches compact in one pump', (
    tester,
  ) async {
    // useOrbitReducedMotion is the file default: OrbitMotion.of returns
    // Duration.zero, so the pill's end state draws on the first frame.
    await habits.createHabit(name: 'Read', kind: 'check', scheduleMask: 127);
    await todos.addTodo(title: 'Pay the bill');
    await pumpToday(tester);

    await tester.drag(find.byType(Scrollable).first, const Offset(0, -120));
    await tester.pump();

    expect(orbitCollapse.value, 1);
    expect(find.text('Insights'), findsNothing);

    await disposeToday(tester);
  });

  testWidgets('prefs.shrinkNav off: header collapses, nav pill stays full', (
    tester,
  ) async {
    // Enough content to scroll.
    await habits.createHabit(name: 'Read', kind: 'check', scheduleMask: 127);
    await todos.addTodo(title: 'Pay the bill');
    await pumpToday(tester, seeded: {prefsShrinkNavKey: '0'});

    await tester.drag(find.byType(Scrollable).first, const Offset(0, -120));
    await tester.pumpAndSettle();

    // The collapse driver still ran — the header is fully collapsed.
    expect(orbitCollapse.value, 1);
    expect(
      tester.getSize(find.byKey(const Key('today-settings'))),
      const Size(44, 44),
    );
    // But the nav pill never shrank: the tab labels are still there.
    expect(find.text('Insights'), findsOneWidget);

    await disposeToday(tester);
  });

  group('prefs.haptics', () {
    setUp(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            return null;
          });
    });
    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    Future<int> tickAndCountVibrations(
      WidgetTester tester, {
      required bool hapticsOn,
    }) async {
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            calls.add(call);
            return null;
          });
      final id = await habits.createHabit(
        name: 'Stretch',
        kind: 'check',
        scheduleMask: 127,
      );
      await pumpToday(
        tester,
        seeded: {prefsHapticsKey: hapticsOn ? '1' : '0'},
      );
      final tick = find.byKey(Key('habit-card-tick-$id'));
      await tester.ensureVisible(tick);
      await tester.pumpAndSettle();
      await tester.tap(tick);
      await tester.pumpAndSettle();
      await disposeToday(tester);
      return calls
          .where((c) => c.method == 'HapticFeedback.vibrate')
          .length;
    }

    testWidgets('on: the tick buzzes', (tester) async {
      expect(await tickAndCountVibrations(tester, hapticsOn: true), 1);
    });

    testWidgets('off: the tick stays silent', (tester) async {
      expect(await tickAndCountVibrations(tester, hapticsOn: false), 0);
    });
  });

  testWidgets('scrolling back above 40px restores the header', (tester) async {
    // Enough content to scroll.
    await habits.createHabit(name: 'Read', kind: 'check', scheduleMask: 127);
    await todos.addTodo(title: 'Pay the bill');
    await pumpToday(tester);

    await tester.drag(find.byType(Scrollable).first, const Offset(0, -120));
    await tester.pumpAndSettle();
    expect(orbitCollapse.value, 1);

    await tester.drag(find.byType(Scrollable).first, const Offset(0, 300));
    await tester.pumpAndSettle();

    expect(orbitCollapse.value, 0);
    expect(find.text('Insights'), findsOneWidget);

    await disposeToday(tester);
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
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -220));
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

  testWidgets('new user: welcome hero and dashed add-first card', (
    tester,
  ) async {
    await pumpToday(tester);

    expect(find.byKey(const Key('today-hero')), findsOneWidget);
    expect(find.text('Welcome to Orbit'), findsOneWidget);
    expect(find.byKey(const Key('today-add-first-habit')), findsOneWidget);
    // No habits section without habits or archived ones.
    expect(find.byKey(const Key('habit-strip-manage')), findsNothing);

    await disposeToday(tester);
  });

  testWidgets('all done: hero flips and the section still lists cards', (
    tester,
  ) async {
    final id = await habits.createHabit(
      name: 'Stretch',
      kind: 'check',
      scheduleMask: 127,
    );
    await habits.upsertHabitLog(habitId: id, day: today, value: 1);
    await pumpToday(tester);

    expect(find.text('All done'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byType(TodayHabitsSection),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.byType(TodayHabitCard), findsOneWidget);
    expect(find.byKey(const Key('habit-strip-manage')), findsOneWidget);

    await disposeToday(tester);
  });

  testWidgets('habits section: scheduled card plus collapsed groups', (
    tester,
  ) async {
    await habits.createHabit(name: 'Read', kind: 'check', scheduleMask: 127);
    // Friday-only habit; today is Wednesday -> "Not scheduled today".
    await habits.createHabit(
      name: 'Friday review',
      kind: 'check',
      scheduleMask: 16,
    );
    // Paused today only.
    final paused = await habits.createHabit(
      name: 'Travel',
      kind: 'check',
      scheduleMask: 127,
    );
    await habits.pauseHabit(paused, today, today);
    await pumpToday(tester);

    await tester.scrollUntilVisible(
      find.text('Not scheduled today (1)'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    expect(find.byType(TodayHabitsSection), findsOneWidget);
    expect(find.text('Not scheduled today (1)'), findsOneWidget);
    expect(find.text('Paused (1)'), findsOneWidget);
    // Scheduled card is built; group members stay collapsed.
    expect(find.text('Read'), findsOneWidget);
    expect(find.text('Friday review'), findsNothing);
    expect(find.text('Travel'), findsNothing);

    await tester.tap(find.text('Paused (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Travel'), findsOneWidget);

    // Collapsing the nav does not break the section.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -120));
    await tester.pumpAndSettle();
    expect(orbitCollapse.value, 1);

    await disposeToday(tester);
  });

  testWidgets('ticking a habit on Today shows "<name> done" + Undo', (
    tester,
  ) async {
    // The tick's haptic never answers in a widget test unless mocked.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          return null;
        });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    final id = await habits.createHabit(
      name: 'Stretch',
      kind: 'check',
      scheduleMask: 127,
    );
    await pumpToday(tester);

    final tick = find.byKey(Key('habit-card-tick-$id'));
    await tester.ensureVisible(tick);
    await tester.pumpAndSettle();
    await tester.tap(tick);
    await tester.pumpAndSettle();

    expect(find.text('Stretch done'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);

    await disposeToday(tester);
  });

  testWidgets('habit card height is pinned with the 24 px dash row', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await habits.createHabit(name: 'Read', kind: 'check', scheduleMask: 127);
    await todos.addTodo(title: 'Pay the bill');
    await pumpToday(tester);

    // Walk the list so lazy children all get semantics nodes.
    for (var i = 0; i < 4; i++) {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -200));
      await tester.pumpAndSettle();
    }

    // The redesign spec's dash row is a deliberate 24 px tap target —
    // below the 48 dp guideline — so the card height is pinned instead.
    final card = find.byType(TodayHabitCard);
    expect(card, findsOneWidget);
    expect(
      tester.getSize(card).height,
      closeTo(_expectedHabitCardHeight, 2),
    );
    expect(
      tester.getSize(find.byKey(const Key('dash-cell-0'))).height,
      24,
    );
    handle.dispose();

    await disposeToday(tester);
  });
}
