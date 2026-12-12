import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/prefs/prefs_repository.dart';
import 'package:orbit/core/theme/orbit_theme.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/core/widgets/dash_strip.dart';
import 'package:orbit/core/widgets/segmented_selector.dart';
import 'package:orbit/features/habits/data/habit_repository.dart';
import 'package:orbit/features/habits/engine/habit_engine.dart';
import 'package:orbit/features/today/providers/today_habit_strip_providers.dart';
import 'package:orbit/features/today/ui/today_habits_section.dart';

import '../../helpers/orbit_test_harness.dart';

/// Wednesday 11 Mar 2026 in Asia/Kathmandu.
const _today = '2026-03-11';

/// A habit created long before the window, so every day is after its start.
final _created = DateTime.utc(2025, 12, 1).millisecondsSinceEpoch;

HabitInfo _info({
  String kind = 'check',
  int? target,
  int mask = 127,
  bool steps = false,
  String? pausedFrom,
  String? pausedUntil,
  int? createdAtMs,
}) {
  return HabitInfo(
    id: 1,
    kind: kind,
    target: target,
    scheduleMask: mask,
    createdAtMs: createdAtMs ?? _created,
    hasSteps: steps,
    pausedFrom: pausedFrom,
    pausedUntil: pausedUntil,
  );
}

/// Every day from [from] to [to] inclusive, logged with [value].
Map<String, int> _range(String from, String to, int value) {
  final out = <String, int>{};
  for (var d = from; d.compareTo(to) <= 0; d = addDays(d, 1)) {
    out[d] = value;
  }
  return out;
}

HabitStripRow _row(
  HabitInfo info, {
  Map<String, int> logs = const <String, int>{},
  Map<String, int> logIds = const <String, int>{},
  HabitStripView view = HabitStripView.week,
}) {
  return buildHabitStripRow(
    habit: info,
    logsByDay: logs,
    logIds: logIds,
    view: view,
    today: _today,
  );
}

void main() {
  group('week view', () {
    test('seven days ending today: done, empty and a pending today', () {
      final row = _row(_info(), logs: {'2026-03-10': 1});

      expect(row.days.map((d) => d.day).toList(), [
        '2026-03-05',
        '2026-03-06',
        '2026-03-07',
        '2026-03-08',
        '2026-03-09',
        '2026-03-10',
        '2026-03-11',
      ]);
      expect(row.states, [
        DashState.empty,
        DashState.empty,
        DashState.empty,
        DashState.empty,
        DashState.empty,
        DashState.done,
        DashState.empty,
      ]);
      expect(row.todayIndex, 6);
    });

    test('unscheduled days are muted and not tappable', () {
      // Mon-Fri only (mask 31). 7 Mar is a Saturday, 8 Mar a Sunday.
      final row = _row(_info(mask: 31));

      expect(row.days[2].state, DashState.muted);
      expect(row.days[2].editable, isFalse);
      expect(row.days[3].state, DashState.muted);
      expect(row.days[4].state, DashState.empty);
      expect(row.days[4].editable, isTrue);
    });

    test('paused days are muted and not tappable (DECISIONS #36)', () {
      final row = _row(
        _info(pausedFrom: '2026-03-09', pausedUntil: '2026-03-10'),
        logs: {'2026-03-10': 1},
      );

      expect(row.days[4].state, DashState.muted);
      expect(row.days[5].state, DashState.muted);
      expect(row.days[4].editable, isFalse);
      expect(row.days[5].editable, isFalse);
      expect(row.days[6].editable, isTrue);
    });

    test('days before the start day are muted and not tappable', () {
      final row = _row(
        _info(createdAtMs: DateTime.utc(2026, 3, 9).millisecondsSinceEpoch),
      );

      expect(row.days[3].state, DashState.muted);
      expect(row.days[3].editable, isFalse);
      // 9 Mar is the start day itself.
      expect(row.days[4].state, DashState.empty);
      expect(row.days[4].editable, isTrue);
    });

    test('a partly done count habit is partial', () {
      final row = _row(
        _info(kind: 'count', target: 4),
        logs: {'2026-03-10': 2},
      );

      expect(row.days[5].state, DashState.partial);
      expect(row.days[5].value, 2);
    });

    test('steps habit: 2 of 4 is partial, 4 of 4 is done', () {
      final partial = _row(
        _info(kind: 'count', target: 4, steps: true),
        logs: {'2026-03-10': 2},
      );
      final done = _row(
        _info(kind: 'count', target: 4, steps: true),
        logs: {'2026-03-10': 4},
      );

      expect(partial.days[5].state, DashState.partial);
      expect(done.days[5].state, DashState.done);
    });

    test('the log id of a day is carried for undo', () {
      final row = _row(
        _info(),
        logs: {'2026-03-10': 1},
        logIds: {'2026-03-10': 77},
      );

      expect(row.days[5].logId, 77);
      expect(row.days[4].logId, isNull);
    });
  });

  group('month view', () {
    test('thirty days ending today', () {
      final row = _row(_info(), view: HabitStripView.month);

      expect(row.days.length, 30);
      expect(row.days.first.day, '2026-02-10');
      expect(row.days.last.day, _today);
      expect(dashCountFor(HabitStripView.month), 30);
    });
  });

  group('year view', () {
    test('twelve months ending with the current month', () {
      final row = _row(_info(), view: HabitStripView.year);

      expect(row.days.length, 12);
      expect(row.days.first.day, '2025-04-01');
      expect(row.days.last.day, '2026-03-01');
      expect(row.todayIndex, 11);
      expect(dashCountFor(HabitStripView.year), 12);
    });

    test('a month is done when all its scheduled days are done', () {
      // Every day of March up to yesterday is done; today is pending and
      // left out (DECISIONS #16), so March is done.
      final logs = _range('2026-03-01', '2026-03-10', 1);
      final row = _row(_info(), logs: logs, view: HabitStripView.year);

      expect(row.days.last.state, DashState.done);
    });

    test('half of a month is partial, nothing is empty', () {
      // February 2026 has 28 scheduled days; 14 are done = 50%.
      final logs = _range('2026-02-01', '2026-02-14', 1);
      final row = _row(_info(), logs: logs, view: HabitStripView.year);

      expect(row.days[10].day, '2026-02-01');
      expect(row.days[10].state, DashState.partial);
      // January has no logs at all: empty, not muted.
      expect(row.days[9].state, DashState.empty);
    });

    test('months before the habit started are muted', () {
      final row = _row(_info(), view: HabitStripView.year);

      // April to November 2025 are before the 1 Dec 2025 start day.
      for (var i = 0; i <= 7; i++) {
        expect(row.days[i].state, DashState.muted, reason: 'month $i');
      }
      expect(row.days[8].state, DashState.empty);
    });

    test('a paused month is muted', () {
      final row = _row(
        _info(pausedFrom: '2026-03-01'),
        logs: _range('2026-02-01', '2026-02-28', 1),
        view: HabitStripView.year,
      );

      expect(row.days.last.state, DashState.muted);
      expect(row.days[10].state, DashState.done);
    });

    test(
      'steps habit: partial credit counts, 2 of 4 a day is half a month',
      () {
        // Every day of February at 2 of 4 steps = credit 0.5 = partial.
        final logs = _range('2026-02-01', '2026-02-28', 2);
        final row = _row(
          _info(kind: 'count', target: 4, steps: true),
          logs: logs,
          view: HabitStripView.year,
        );

        expect(row.days[10].state, DashState.partial);
      },
    );

    test('steps habit: one step of four a day is too little for partial', () {
      // 1 of 4 = credit 0.25 each day, below the 50% partial line.
      final logs = _range('2026-02-01', '2026-02-28', 1);
      final row = _row(
        _info(kind: 'count', target: 4, steps: true),
        logs: logs,
        view: HabitStripView.year,
      );

      expect(row.days[10].state, DashState.empty);
    });
  });

  group('section', () {
    setUp(useOrbitReducedMotion);

    // The tick calls HapticFeedback, which never answers in a widget test
    // unless the platform channel is mocked; the code after it would hang.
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

    /// Wednesday 11 Mar 2026, 00:01 in Asia/Kathmandu.
    final fixedInstant = DateTime.utc(2026, 3, 10, 18, 16);

    /// Habits created in February, so March is after their start day.
    final createdEarly = DateTime.utc(2026, 2, 1);

    late AppDatabase db;
    late HabitRepository habits;

    setUp(() {
      db = AppDatabase.test(NativeDatabase.memory());
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => createdEarly),
        ],
      );
      habits = container.read(habitRepositoryProvider);
      addTearDown(container.dispose);
    });

    Future<void> pumpSection(
      WidgetTester tester, {
      double textScale = 1,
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
          child: MaterialApp(
            theme: buildOrbitTheme(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(textScale)),
              child: child!,
            ),
            home: const Scaffold(
              body: SingleChildScrollView(
                padding: EdgeInsets.all(16),
                child: TodayHabitsSection(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> disposeSection(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      await tester.pump(Duration.zero);
      await tester.runAsync(() => db.close());
    }

    /// Fake-clock frames of 100 ms. A snackbar starts its 4 s timer on a
    /// frame after its entrance, so one large jump can skip that frame.
    Future<void> advance(WidgetTester tester, Duration total) async {
      const step = Duration(milliseconds: 100);
      var elapsed = Duration.zero;
      while (elapsed < total) {
        await tester.pump(step);
        elapsed += step;
      }
    }

    Future<List<HabitLog>> logsOf(int habitId) => (db.select(
      db.habitLogs,
    )..where((t) => t.habitId.equals(habitId))).get();

    testWidgets('the view switch changes the dash count: 7, 30, 12', (
      tester,
    ) async {
      await habits.createHabit(name: 'Stretch', kind: 'check');
      await pumpSection(tester);

      expect(find.byKey(const Key('dash-cell-6')), findsOneWidget);
      expect(find.byKey(const Key('dash-cell-7')), findsNothing);

      await tester.tap(find.text('Month'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dash-cell-29')), findsOneWidget);
      expect(find.byKey(const Key('dash-cell-30')), findsNothing);

      await tester.tap(find.text('Year'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dash-cell-11')), findsOneWidget);
      expect(find.byKey(const Key('dash-cell-12')), findsNothing);

      await disposeSection(tester);
    });

    testWidgets('ticking shows the snackbar and Undo reverts the tick', (
      tester,
    ) async {
      final id = await habits.createHabit(name: 'Stretch', kind: 'check');
      await pumpSection(tester);

      await tester.tap(find.byKey(Key('habit-card-tick-$id')));
      await tester.pumpAndSettle();

      expect(find.text('Stretch done'), findsOneWidget);
      expect(find.text('Undo'), findsOneWidget);
      expect(await logsOf(id), hasLength(1));

      // The pointer cannot reach the snackbar action in this harness, so the
      // wired Undo callback is called directly.
      tester.widget<SnackBarAction>(find.byType(SnackBarAction)).onPressed();
      await tester.pumpAndSettle();

      expect(await logsOf(id), isEmpty);
      // Let the 4 s window run out, so no timer is left pending.
      await advance(tester, const Duration(seconds: 6));
      await disposeSection(tester);
    });

    testWidgets('tapping a past dash opens the day row and marks it done', (
      tester,
    ) async {
      final id = await habits.createHabit(name: 'Stretch', kind: 'check');
      await pumpSection(tester);

      // Dash 5 of the week is Tue 10 Mar.
      await tester.tap(find.byKey(const Key('dash-cell-5')));
      await tester.pumpAndSettle();
      expect(find.text('Tue 10 Mar · Not done'), findsOneWidget);

      await tester.tap(find.byKey(Key('habit-day-action-$id')));
      await tester.pumpAndSettle();
      expect(find.text('Tue 10 Mar · Done'), findsOneWidget);
      final logs = await logsOf(id);
      expect(logs.single.day, '2026-03-10');

      await tester.tap(find.byKey(Key('habit-day-close-$id')));
      await tester.pumpAndSettle();
      expect(find.byKey(Key('habit-day-action-$id')), findsNothing);

      await advance(tester, const Duration(seconds: 6));
      await disposeSection(tester);
    });

    testWidgets('paused days are muted and their dashes do not open a row', (
      tester,
    ) async {
      final id = await habits.createHabit(name: 'Stretch', kind: 'check');
      await habits.pauseHabit(id, '2026-03-09', '2026-03-10');
      await pumpSection(tester);

      await tester.tap(find.byKey(const Key('dash-cell-4')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('dash-cell-5')));
      await tester.pumpAndSettle();

      expect(find.byKey(Key('habit-day-action-$id')), findsNothing);
      await disposeSection(tester);
    });

    testWidgets('320 px wide at 1.3x text: no overflow with a day row open', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final id = await habits.createHabit(
        name: 'A very long habit name that keeps going and going',
        kind: 'count',
        target: 8,
        unit: 'glasses',
      );
      await pumpSection(tester, textScale: 1.3);

      await tester.tap(find.byKey(const Key('dash-cell-5')));
      await tester.pumpAndSettle();

      expect(find.byKey(Key('habit-day-action-$id')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await disposeSection(tester);
    });

    testWidgets('prefs.showPaused off hides the Paused group', (tester) async {
      await habits.createHabit(name: 'Read', kind: 'check');
      final paused = await habits.createHabit(name: 'Travel', kind: 'check');
      await habits.pauseHabit(paused, '2026-03-11', '2026-03-11');
      await pumpSection(tester, seeded: {prefsShowPausedKey: '0'});

      expect(find.text('Read'), findsOneWidget);
      expect(find.text('Paused (1)'), findsNothing);
      expect(find.text('Travel'), findsNothing);
      await disposeSection(tester);
    });

    testWidgets('prefs.onlyToday on hides the Not scheduled group', (
      tester,
    ) async {
      await habits.createHabit(name: 'Read', kind: 'check');
      // Friday-only habit; today is Wednesday -> unscheduled.
      await habits.createHabit(
        name: 'Friday review',
        kind: 'check',
        scheduleMask: 16,
      );
      await pumpSection(tester, seeded: {prefsOnlyTodayKey: '1'});

      expect(find.text('Read'), findsOneWidget);
      expect(find.text('Not scheduled today (1)'), findsNothing);
      expect(find.text('Friday review'), findsNothing);
      await disposeSection(tester);
    });

    testWidgets('prefs.viewSwitcher off hides the switch and pins Week', (
      tester,
    ) async {
      await habits.createHabit(name: 'Stretch', kind: 'check');
      await pumpSection(tester);

      await tester.tap(find.text('Month'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dash-cell-29')), findsOneWidget);

      // Turning the flag off mid-session snaps the strip back to Week.
      await db.into(db.appSettings).insertOnConflictUpdate(
        AppSettingsCompanion.insert(key: prefsViewSwitcherKey, value: '0'),
      );
      await tester.pumpAndSettle();

      expect(find.byType(SegmentedSelector), findsNothing);
      expect(find.byKey(const Key('dash-cell-6')), findsOneWidget);
      expect(find.byKey(const Key('dash-cell-29')), findsNothing);
      await disposeSection(tester);
    });

    testWidgets('week dash rows use the 24 px spec tap target', (
      tester,
    ) async {
      // The redesign spec deliberately puts the dash row below the 48 dp
      // guideline so habit cards stay compact.
      await habits.createHabit(name: 'Stretch', kind: 'check');
      await pumpSection(tester);

      expect(
        tester.getSize(find.byKey(const Key('dash-cell-0'))).height,
        24,
      );
      await disposeSection(tester);
    });
  });
}
