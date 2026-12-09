import 'dart:async';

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
import 'package:orbit/features/todos/data/todo_repository.dart';
import 'package:orbit/features/wallet/data/wallet_repository.dart';

import '../../helpers/orbit_test_harness.dart';

/// Today must roll over to the new Kathmandu day while the app stays open.
void main() {
  setUp(useOrbitReducedMotion);

  // 23:59 NPT on Wed 2026-03-11.
  final lateNight = DateTime.utc(2026, 3, 11, 18, 14);
  // 00:00 NPT on Thu 2026-03-12.
  final midnight = DateTime.utc(2026, 3, 11, 18, 15);
  const today = '2026-03-11';

  late DateTime now;
  late AppDatabase db;
  late HabitRepository habits;
  late TodoRepository todos;
  late WalletRepository wallet;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(() => now),
      ],
    );
    habits = container.read(habitRepositoryProvider);
    todos = container.read(todoRepositoryProvider);
    wallet = container.read(walletRepositoryProvider);
    addTearDown(container.dispose);
  });

  /// Bounded pumps: the Today screen owns a minute ticker, so
  /// `pumpAndSettle` would advance fake time to the next tick forever.
  Future<void> pumpFrames(WidgetTester tester) async {
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets('the tick at midnight updates the date, counts and blocks', (
    tester,
  ) async {
    now = lateNight;
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // One habit done today, one expense today and a to-do due today.
    // runAsync: the drift watch stream below needs real async in a widget
    // test, and the seeded categories arrive through it.
    await tester.runAsync(() async {
      final stretch = await habits.createHabit(
        name: 'Stretch',
        kind: 'check',
        scheduleMask: 127,
      );
      await habits.upsertHabitLog(habitId: stretch, day: today, value: 1);
      final category = (await wallet.watchCategories(kind: 'expense').first)
          .first;
      await wallet.addTransaction(
        day: today,
        amountPaisa: 25000,
        kind: 'expense',
        categoryId: category.id,
      );
      await todos.addTodo(title: 'Pay rent', dueDay: today);
    });

    final ticks = StreamController<DateTime>();
    addTearDown(ticks.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => now),
          nowTickProvider.overrideWith((ref) => ticks.stream),
        ],
        child: OrbitApp(router: buildOrbitRouter()),
      ),
    );
    ticks.add(now);
    await pumpFrames(tester);

    // Wednesday 23:59 — today's date, hero, spend and to-do.
    expect(find.text('Wednesday, 11 Mar'), findsOneWidget);
    expect(find.text('1 of 1'), findsOneWidget);
    expect(find.text('Rs 250'), findsOneWidget);
    expect(find.text('Overdue'), findsNothing);

    // The minute tick crosses midnight.
    now = midnight;
    ticks.add(now);
    await pumpFrames(tester);

    // Thursday 00:00 — everything follows the new day, no restart.
    expect(find.text('Thursday, 12 Mar'), findsOneWidget);
    expect(find.text('0 of 1'), findsOneWidget);
    expect(find.text('Rs 0'), findsOneWidget);
    expect(find.text('Overdue'), findsOneWidget);

    // Teardown: unmount, flush drift timers, close the DB for real.
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    await tester.pump(Duration.zero);
    await tester.runAsync(() => db.close());
  });
}
