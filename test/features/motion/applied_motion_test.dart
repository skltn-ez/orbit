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
import 'package:orbit/features/today/ui/today_habit_card.dart';

import '../../helpers/orbit_test_harness.dart';

/// The applied motion on Today: the habit card pops once when it turns done
/// and settles, and it never leaves a ticker behind.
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

  Future<void> disposeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await tester.runAsync(() => db.close());
  }

  /// Current scale of the habit card's pop.
  double tileScale(WidgetTester tester) => tester
      .widget<ScaleTransition>(
        find.descendant(
          of: find.byType(TodayHabitCard),
          matching: find.byType(ScaleTransition),
        ),
      )
      .scale
      .value;

  testWidgets('checking a habit pops the card once, then settles at 1', (
    tester,
  ) async {
    useOrbitMotion(true);
    await repo.createHabit(
      name: 'Stretch',
      kind: 'check',
      scheduleMask: 127,
    );
    await pumpApp(tester);
    expect(tileScale(tester), 1);

    final action = find.byKey(const Key('habit-card-tick-1'));
    await tester.ensureVisible(action);
    await tester.pumpAndSettle();
    await tester.tap(action);

    // Advance frame by frame (10 ms) and remember the peak — the pop is
    // 200 ms long, so this never reaches a full settle mid-animation.
    var peak = 1.0;
    for (var i = 0; i < 24; i++) {
      await tester.pump(const Duration(milliseconds: 10));
      peak = peak > tileScale(tester) ? peak : tileScale(tester);
    }

    expect(peak, greaterThan(1.05));
    expect(peak, lessThanOrEqualTo(1.125));
    expect(tileScale(tester), 1);
    final scrollable = find.byType(Scrollable).first;
    for (var i = 0; i < 2; i++) {
      await tester.drag(scrollable, const Offset(0, 600));
      await tester.pumpAndSettle();
    }
    expect(find.text('1 of 1'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('with animations disabled the card never scales', (
    tester,
  ) async {
    await repo.createHabit(
      name: 'Stretch',
      kind: 'check',
      scheduleMask: 127,
    );
    await pumpApp(tester);

    final action = find.byKey(const Key('habit-card-tick-1'));
    await tester.ensureVisible(action);
    await tester.pumpAndSettle();
    await tester.tap(action);
    // Nothing animates under reduce motion, so a settle is safe here.
    await tester.pumpAndSettle();
    expect(tileScale(tester), 1);
    final scrollable = find.byType(Scrollable).first;
    for (var i = 0; i < 2; i++) {
      await tester.drag(scrollable, const Offset(0, 600));
      await tester.pumpAndSettle();
    }
    expect(find.text('1 of 1'), findsOneWidget);

    await disposeApp(tester);
  });
}
