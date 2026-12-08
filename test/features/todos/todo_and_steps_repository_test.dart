import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/features/habits/data/habit_repository.dart';
import 'package:orbit/features/habits/data/steps_repository.dart';
import 'package:orbit/features/todos/data/todo_repository.dart';

/// To-do and step repositories against a real in-memory drift database.
void main() {
  // 2026-03-11 00:01 NPT.
  final fixedInstant = DateTime.utc(2026, 3, 10, 18, 16);
  const today = '2026-03-11';

  late AppDatabase db;
  late TodoRepository todos;
  late StepsRepository steps;
  late HabitRepository habits;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(() => fixedInstant),
      ],
    );
    todos = container.read(todoRepositoryProvider);
    steps = container.read(stepsRepositoryProvider);
    habits = container.read(habitRepositoryProvider);
    addTearDown(container.dispose);
  });

  tearDown(() => db.close());

  group('todos', () {
    test('open list orders overdue first, then due day, then undated', () async {
      // A due day before today is "overdue" purely by date order.
      final overdue = await todos.addTodo(title: 'Overdue', dueDay: '2026-03-09');
      final soon = await todos.addTodo(title: 'Soon', dueDay: '2026-03-12');
      final later = await todos.addTodo(title: 'Later', dueDay: '2026-04-01');
      final undatedA = await todos.addTodo(title: 'Undated A');
      final undatedB = await todos.addTodo(title: 'Undated B');

      final open = await todos.watchOpen().first;
      expect(open.map((t) => t.title), [
        'Overdue',
        'Soon',
        'Later',
        'Undated A',
        'Undated B',
      ]);
      expect(open.first.id, overdue);
      expect(open.last.id, undatedB);
      expect(open[1].id, soon);
      expect(open[2].id, later);
      expect(open[3].id, undatedA);
    });

    test('toggling sets done_at and drops the row from the open list', () async {
      final id = await todos.addTodo(title: 'Pay the bill');
      expect(await todos.toggleTodo(id), isTrue);
      expect(await todos.watchOpen().first, isEmpty);

      final all = await todos.getAll();
      expect(all.single.doneAt, fixedInstant.millisecondsSinceEpoch);

      // Un-ticking brings it back.
      expect(await todos.toggleTodo(id), isFalse);
      expect(await todos.watchOpen().first, hasLength(1));
      expect((await todos.getAll()).single.doneAt, isNull);
    });

    test('done window: 7 days includes today, excludes the 8th day back',
        () async {
      final fresh = await todos.addTodo(title: 'Fresh');
      final old = await todos.addTodo(title: 'Old');
      await todos.toggleTodo(fresh);
      await todos.toggleTodo(old);
      // Age the old one by 8 days (Kathmandu midnight boundary).
      final eightDaysAgo = DateTime.utc(2026, 3, 2, 18, 15)
          .millisecondsSinceEpoch; // 2026-03-03 00:00 NPT
      await db.customStatement(
        'UPDATE todos SET done_at = $eightDaysAgo WHERE id = $old',
      );

      // Same window the provider uses: today - 6 days.
      final done = await todos.watchDoneSince('2026-03-05').first;
      expect(done.map((t) => t.title), ['Fresh']);
    });

    test('edit changes the title and clears the due day', () async {
      final id = await todos.addTodo(title: '  Water plants  ', dueDay: '2026-03-12');
      expect((await todos.getAll()).single.title, 'Water plants');

      await todos.editTodo(id, title: 'Water the plants');
      expect((await todos.getAll()).single.title, 'Water the plants');
      expect((await todos.getAll()).single.dueDay, '2026-03-12');

      await todos.editTodo(id, clearDueDay: true);
      expect((await todos.getAll()).single.dueDay, isNull);

      // Omitting the due day leaves it alone.
      await todos.editTodo(id, dueDay: '2026-03-20');
      await todos.editTodo(id, title: 'Water all plants');
      expect((await todos.getAll()).single.dueDay, '2026-03-20');
    });

    test('delete returns the row and restore puts it back with the same id',
        () async {
      final id = await todos.addTodo(title: 'Undo me', dueDay: '2026-03-12');
      final deleted = await todos.deleteTodo(id);
      expect(deleted, isNotNull);
      expect(await todos.getAll(), isEmpty);

      await todos.restoreTodo(deleted!);
      final restored = (await todos.getAll()).single;
      expect(restored.id, id);
      expect(restored.title, 'Undo me');
      expect(restored.dueDay, '2026-03-12');
    });

    test('an empty title is refused by the DB', () async {
      await expectLater(
        todos.addTodo(title: '   '),
        throwsA(anything),
      );
    });
  });

  group('steps', () {
    Future<int> stepsHabit({int count = 4}) async {
      final habitId = await habits.createHabit(
        name: 'Morning routine',
        kind: 'count',
      );
      await steps.setSteps(habitId, [
        for (var i = 0; i < count; i++) (id: null, title: 'Step ${i + 1}'),
      ]);
      return habitId;
    }

    test('setSteps creates the list and keeps habits.target in sync', () async {
      final habitId = await stepsHabit(count: 3);
      final rows = await steps.getSteps(habitId);
      expect(rows.map((s) => s.title), ['Step 1', 'Step 2', 'Step 3']);
      expect(rows.map((s) => s.sortOrder), [0, 1, 2]);

      final habit = (await habits.getHabits()).single;
      expect(habit.target, 3);
    });

    test('setSteps renames, reorders, adds and archives', () async {
      final habitId = await stepsHabit(count: 3);
      final rows = await steps.getSteps(habitId);
      final keep = rows[0];
      final drop = rows[1];
      final moved = rows[2];

      await steps.setSteps(habitId, [
        (id: moved.id, title: 'Moved first'),
        (id: keep.id, title: 'Renamed'),
        (id: null, title: 'Brand new'),
      ]);

      final after = await steps.getSteps(habitId);
      expect(after.map((s) => s.title), [
        'Moved first',
        'Renamed',
        'Brand new',
      ]);
      expect(after.first.id, moved.id);
      expect((await habits.getHabits()).single.target, 3);

      // The dropped step is archived, not deleted: its history survives.
      final archived = await (db.select(db.habitSteps)
            ..where((t) => t.archivedAt.isNotNull()))
          .get();
      expect(archived.map((s) => s.id), [drop.id]);
    });

    test('toggling steps rewrites habit_logs.value in the same transaction',
        () async {
      final habitId = await stepsHabit(count: 4);
      final rows = await steps.getSteps(habitId);

      expect(
        await steps.toggleStep(
          habitId: habitId,
          stepId: rows[0].id,
          day: today,
        ),
        1,
      );
      expect(
        await steps.toggleStep(
          habitId: habitId,
          stepId: rows[1].id,
          day: today,
        ),
        2,
      );

      final log = await (db.select(db.habitLogs)
            ..where((t) => t.habitId.equals(habitId))
            ..where((t) => t.day.equals(today)))
          .getSingle();
      expect(log.value, 2);
      expect(
        await steps
            .watchCheckedStepIds(habitId: habitId, day: today)
            .first,
        {rows[0].id, rows[1].id},
      );

      // Un-checking the last step removes the log instead of writing a zero.
      await steps.toggleStep(habitId: habitId, stepId: rows[0].id, day: today);
      expect(
        await steps.toggleStep(habitId: habitId, stepId: rows[1].id, day: today),
        0,
      );
      expect(
        await (db.select(db.habitLogs)
              ..where((t) => t.habitId.equals(habitId))
              ..where((t) => t.day.equals(today)))
            .get(),
        isEmpty,
      );
    });

    test('steps are per day', () async {
      final habitId = await stepsHabit(count: 2);
      final rows = await steps.getSteps(habitId);
      await steps.toggleStep(
        habitId: habitId,
        stepId: rows[0].id,
        day: '2026-03-10',
      );
      expect(
        await steps.watchCheckedStepIds(habitId: habitId, day: '2026-03-10').first,
        {rows[0].id},
      );
      expect(
        await steps.watchCheckedStepIds(habitId: habitId, day: today).first,
        isEmpty,
      );
    });

    test('deleting a habit cascades its steps and step logs', () async {
      final habitId = await stepsHabit(count: 2);
      final rows = await steps.getSteps(habitId);
      await steps.toggleStep(
        habitId: habitId,
        stepId: rows[0].id,
        day: today,
      );

      await habits.deleteHabit(habitId);

      // PRAGMA foreign_keys is ON in beforeOpen; re-open applies it.
      await db.customStatement('PRAGMA foreign_keys = ON');
      expect(await db.select(db.habitSteps).get(), isEmpty);
      expect(await db.select(db.habitStepLogs).get(), isEmpty);
      expect(await db.select(db.habitLogs).get(), isEmpty);
    });
  });
}
