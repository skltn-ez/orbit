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

import '../../helpers/orbit_test_harness.dart';

/// Today's habit order with the "Completed last" pref (QUESTIONS #15).
void main() {
  setUp(useOrbitReducedMotion);

  // 2026-03-10 18:16 UTC = 2026-03-11 00:01 NPT (Wednesday).
  final fixedInstant = DateTime.utc(2026, 3, 10, 18, 16);

  late AppDatabase db;
  late HabitRepository habits;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(() => fixedInstant),
      ],
    );
    habits = container.read(habitRepositoryProvider);
    addTearDown(container.dispose);
  });

  tearDown(() => db.close());

  Future<void> pumpApp(
    WidgetTester tester, {
    Map<String, String> seeded = const {},
  }) async {
    for (final entry in seeded.entries) {
      await db
          .into(db.appSettings)
          .insertOnConflictUpdate(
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
    await tester.pump();
    await tester.pump(Duration.zero);
    await tester.runAsync(() => db.close());
  }

  /// Top edge of the card's tick: the card's place on screen.
  double topOf(WidgetTester tester, int id) =>
      tester.getTopLeft(find.byKey(Key('habit-card-tick-$id'))).dy;

  Future<void> tapTick(WidgetTester tester, int id) async {
    final tick = find.byKey(Key('habit-card-tick-$id'));
    await tester.ensureVisible(tick);
    await tester.pumpAndSettle();
    await tester.tap(tick);
    await tester.pumpAndSettle();
  }

  testWidgets('pref off: a finished habit keeps its place', (tester) async {
    final first = await habits.createHabit(
      name: 'Stretch',
      kind: 'check',
      scheduleMask: 127,
    );
    final second = await habits.createHabit(
      name: 'Read',
      kind: 'check',
      scheduleMask: 127,
    );
    await pumpApp(tester);
    expect(topOf(tester, first), lessThan(topOf(tester, second)));

    await tapTick(tester, first);

    expect(topOf(tester, first), lessThan(topOf(tester, second)));
    await disposeApp(tester);
  });

  testWidgets('pref on: a finished habit moves to the bottom of Today', (
    tester,
  ) async {
    final first = await habits.createHabit(
      name: 'Stretch',
      kind: 'check',
      scheduleMask: 127,
    );
    final second = await habits.createHabit(
      name: 'Read',
      kind: 'check',
      scheduleMask: 127,
    );
    await pumpApp(tester, seeded: {prefsCompletedLastKey: '1'});
    expect(topOf(tester, first), lessThan(topOf(tester, second)));

    await tapTick(tester, first);

    expect(topOf(tester, first), greaterThan(topOf(tester, second)));
    await disposeApp(tester);
  });

  testWidgets('pref on: unticking brings the habit back to its order', (
    tester,
  ) async {
    final first = await habits.createHabit(
      name: 'Stretch',
      kind: 'check',
      scheduleMask: 127,
    );
    final second = await habits.createHabit(
      name: 'Read',
      kind: 'check',
      scheduleMask: 127,
    );
    await pumpApp(tester, seeded: {prefsCompletedLastKey: '1'});
    await tapTick(tester, first);
    expect(topOf(tester, first), greaterThan(topOf(tester, second)));

    await tapTick(tester, first);

    expect(topOf(tester, first), lessThan(topOf(tester, second)));
    await disposeApp(tester);
  });

  testWidgets('pref on: the move slides over time when motion is on', (
    tester,
  ) async {
    useOrbitMotion(true);
    final first = await habits.createHabit(
      name: 'Stretch',
      kind: 'check',
      scheduleMask: 127,
    );
    final second = await habits.createHabit(
      name: 'Read',
      kind: 'check',
      scheduleMask: 127,
    );
    await pumpApp(tester, seeded: {prefsCompletedLastKey: '1'});
    final startTop = topOf(tester, first);

    await tester.ensureVisible(find.byKey(Key('habit-card-tick-$first')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('habit-card-tick-$first')));
    // Step through the move in short frames; the slide must pass through
    // positions between its start and its final slot, not jump.
    final samples = <double>[];
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      samples.add(topOf(tester, first));
    }

    final endTop = samples.last;
    expect(endTop, greaterThan(topOf(tester, second)));
    expect(
      samples.any((top) => top != endTop && top != startTop),
      isTrue,
      reason: 'the card jumped straight to its slot',
    );
    await disposeApp(tester);
  });
}
