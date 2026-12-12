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

/// The habit-card pop on Today: the shared PopOnChange scale
/// 1.0 -> 1.12 -> 1.0 when a habit turns done, gated by the Tick effect
/// pref and reduce motion (QUESTIONS #15).
void main() {
  // 2026-03-10 18:16 UTC = 2026-03-11 00:01 NPT (Wednesday).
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
        ],
        child: OrbitApp(router: buildOrbitRouter()),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> disposeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await tester.runAsync(() => db.close());
  }

  /// Current scale of the card's pop — 1 when the Tick effect pref is off
  /// and no PopOnChange wraps the card at all.
  double cardScale(WidgetTester tester) {
    final finder = find.ancestor(
      of: find.byKey(const Key('habit-card-tick-1')),
      matching: find.byType(ScaleTransition),
    );
    if (finder.evaluate().isEmpty) return 1;
    return tester.widget<ScaleTransition>(finder).scale.value;
  }

  /// Taps the tick and returns the peak scale seen over the pop.
  Future<double> tapAndSamplePeak(WidgetTester tester) async {
    final action = find.byKey(const Key('habit-card-tick-1'));
    await tester.ensureVisible(action);
    await tester.pumpAndSettle();
    await tester.tap(action);
    var peak = 1.0;
    for (var i = 0; i < 24; i++) {
      await tester.pump(const Duration(milliseconds: 10));
      final scale = cardScale(tester);
      peak = peak > scale ? peak : scale;
    }
    return peak;
  }

  testWidgets('checking a habit pops the card to about 1.12, then settles', (
    tester,
  ) async {
    useOrbitMotion(true);
    await repo.createHabit(name: 'Stretch', kind: 'check', scheduleMask: 127);
    await pumpApp(tester);
    expect(cardScale(tester), 1);

    final peak = await tapAndSamplePeak(tester);

    expect(peak, greaterThan(1.05));
    expect(peak, lessThanOrEqualTo(1.125));
    expect(cardScale(tester), 1);
    await disposeApp(tester);
  });

  testWidgets('pref off: the tick does not pop', (tester) async {
    useOrbitMotion(true);
    await repo.createHabit(name: 'Stretch', kind: 'check', scheduleMask: 127);
    await pumpApp(tester, seeded: {prefsTickEffectKey: '0'});

    final peak = await tapAndSamplePeak(tester);

    expect(peak, 1);
    await disposeApp(tester);
  });

  testWidgets('reduce motion: the tick never scales', (tester) async {
    useOrbitMotion(false);
    await repo.createHabit(name: 'Stretch', kind: 'check', scheduleMask: 127);
    await pumpApp(tester);

    final action = find.byKey(const Key('habit-card-tick-1'));
    await tester.ensureVisible(action);
    await tester.pumpAndSettle();
    await tester.tap(action);
    await tester.pumpAndSettle();

    expect(cardScale(tester), 1);
    await disposeApp(tester);
  });
}
