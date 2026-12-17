import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/core/theme/orbit_theme.dart';
import 'package:orbit/features/focus/ui/focus_stats_screen.dart';
import 'package:orbit/features/habits/data/habit_repository.dart';

import '../../../helpers/orbit_test_harness.dart';

/// Widget tests for `/focus/stats`: tiles, streak, range bars, by-habit
/// rows, the heatmap and the empty state. Real drift DB in memory + fixed
/// clock: 2026-03-10 18:16 UTC = 2026-03-11 00:01 NPT (Wednesday).
void main() {
  setUp(useOrbitReducedMotion);
  final fixedInstant = DateTime.utc(2026, 3, 10, 18, 16);
  const today = '2026-03-11';

  late AppDatabase db;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  int atDay(String dayKey, {int minutes = 0, int hourUtc = 0}) {
    final parts = dayKey.split('-');
    final start = DateTime.utc(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
      hourUtc,
    ).millisecondsSinceEpoch;
    return start + minutes * 60000;
  }

  Future<void> seedSession(
    String dayKey, {
    int minutes = 30,
    int? habitId,
    bool running = false,
  }) {
    final start = atDay(dayKey);
    return db
        .into(db.focusSessions)
        .insert(
          FocusSessionsCompanion.insert(
            startedAt: start,
            endedAt: running ? const Value(null) : Value(start + minutes * 60000),
            plannedMin: Value(minutes),
            mode: 'timer',
            habitId: Value(habitId),
            completed: const Value(1),
          ),
        );
  }

  Future<int> seedHabit(String name) {
    return HabitRepository(db, () => fixedInstant).createHabit(
      name: name,
      kind: 'check',
    );
  }

  Future<void> pumpScreen(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => fixedInstant),
        ],
        child: MaterialApp(
          theme: buildOrbitTheme(),
          home: const FocusStatsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Unmount, flush drift's stream-cancel timers, close the DB (DECISIONS #21).
  Future<void> disposeScreen(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await tester.runAsync(() => db.close());
  }

  testWidgets('empty state when no session has finished', (tester) async {
    await pumpScreen(tester);
    expect(find.text('Focus stats'), findsOneWidget);
    expect(find.text('No focus sessions yet'), findsOneWidget);
    await disposeScreen(tester);
  });

  testWidgets('a running session alone still shows the empty state', (
    tester,
  ) async {
    await seedSession(today, running: true);
    await pumpScreen(tester);
    expect(find.text('No focus sessions yet'), findsOneWidget);
    await disposeScreen(tester);
  });

  testWidgets('tiles, streak, by-habit and heatmap render', (tester) async {
    final habitId = await seedHabit('Study');
    await seedSession(today, minutes: 30, habitId: habitId);
    await seedSession('2026-03-10', minutes: 20, habitId: habitId);
    await seedSession('2026-03-01', minutes: 60); // previous week

    await pumpScreen(tester);

    expect(find.text('Focus stats'), findsOneWidget);
    // Tiles: today 30m, week 50m (Mon-start week of Mar 9), month 110m,
    // total 110m, 2 sessions this week, ~37m average.
    expect(find.text('30m'), findsWidgets);
    expect(find.text('50m'), findsWidgets);
    expect(find.text('1h 50m'), findsWidgets);
    expect(find.text('2'), findsWidgets); // sessions this week tile
    expect(find.text('Focus streak'), findsOneWidget);
    expect(find.text('2 days'), findsOneWidget); // today + yesterday
    expect(find.text('Focus time'), findsOneWidget);

    // Week delta: nothing last week -> honest note, not a fake percent.
    expect(find.text('No focus last week'), findsOneWidget);

    // The lower cards sit below the fold — scroll them into view.
    await tester.scrollUntilVisible(find.text('By habit'), 200);
    await tester.pumpAndSettle();
    expect(find.text('Study'), findsOneWidget);
    expect(find.text('Focus activity'), findsOneWidget);
    expect(find.text('Less'), findsOneWidget);
    expect(find.text('More'), findsOneWidget);

    await disposeScreen(tester);
  });

  testWidgets('range switch recomputes total, bars and delta', (tester) async {
    final habitId = await seedHabit('Study');
    await seedSession(today, minutes: 30, habitId: habitId);
    await seedSession('2026-02-20', minutes: 90); // February

    await pumpScreen(tester);

    // Week view first.
    expect(find.text('30m'), findsWidgets);

    await tester.tap(find.text('Month'));
    await tester.pumpAndSettle();
    // March total is 30m; February had 90m -> -67% vs February.
    expect(find.text('-67% vs February'), findsOneWidget);
    expect(find.text('W1'), findsWidgets);

    await tester.tap(find.text('Year'));
    await tester.pumpAndSettle();
    // Year total 120m -> '2h' (also the Total tile); "since" names Feb.
    expect(find.text('2h'), findsWidgets);
    expect(find.text('Since you started in Feb'), findsOneWidget);

    await disposeScreen(tester);
  });

  testWidgets('title shows at 1.3x text on a 320px screen without overflow', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpScreen(tester);

    expect(find.text('Focus stats'), findsOneWidget);
    expect(find.byKey(const Key('focus-stats-history')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await disposeScreen(tester);
  });
}
