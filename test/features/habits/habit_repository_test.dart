import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/features/habits/data/habit_repository.dart';

void main() {
  // Fixed clock: 2026-03-10 18:16 UTC = 2026-03-11 00:01 NPT.
  final fixedInstant = DateTime.utc(2026, 3, 10, 18, 16);
  late AppDatabase db;
  late HabitRepository repo;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
    repo = HabitRepository(db, () => fixedInstant);
  });

  tearDown(() => db.close());

  test('createHabit stores fields and clock-based createdAt', () async {
    final id = await repo.createHabit(
      name: 'Water',
      icon: 'glass-water',
      kind: 'count',
      target: 8,
      unit: 'glasses',
      scheduleMask: 127,
    );
    final habit = await (db.select(
      db.habits,
    )..where((t) => t.id.equals(id))).getSingle();
    expect(habit.name, 'Water');
    expect(habit.kind, 'count');
    expect(habit.target, 8);
    expect(habit.unit, 'glasses');
    expect(habit.scheduleMask, 127);
    expect(habit.createdAt, fixedInstant.millisecondsSinceEpoch);
    expect(habit.archivedAt, isNull);
  });

  test('watchHabits emits and hides archived by default', () async {
    final emissions = <List<Habit>>[];
    final sub = repo.watchHabits().listen(emissions.add);
    addTearDown(sub.cancel);

    final id = await repo.createHabit(name: 'Gym', kind: 'check');
    await repo.createHabit(name: 'Old', kind: 'check');
    await repo.archiveHabit(id == 1 ? 2 : 1); // archive the other one

    await pumpEventQueue();
    final latest = emissions.last;
    expect(latest, hasLength(1));
    expect(latest.single.name, 'Gym');
  });

  test('upsertHabitLog writes one row per habit+day', () async {
    final habitId = await repo.createHabit(name: 'Gym', kind: 'check');
    await repo.upsertHabitLog(
      habitId: habitId,
      day: '2026-03-11',
      value: 1,
    );
    await repo.upsertHabitLog(
      habitId: habitId,
      day: '2026-03-11',
      value: 1,
      note: 'updated',
    );
    final logs = await db.select(db.habitLogs).get();
    expect(logs, hasLength(1));
    expect(logs.single.note, 'updated');
    expect(logs.single.createdAt, fixedInstant.millisecondsSinceEpoch);
  });

  test('watchLogsForDay emits across habits', () async {
    final a = await repo.createHabit(name: 'A', kind: 'check');
    final b = await repo.createHabit(name: 'B', kind: 'check');
    final emissions = <List<HabitLog>>[];
    final sub = repo.watchLogsForDay('2026-03-11').listen(emissions.add);
    addTearDown(sub.cancel);

    await repo.upsertHabitLog(habitId: a, day: '2026-03-11', value: 1);
    await repo.upsertHabitLog(habitId: b, day: '2026-03-10', value: 1);
    await repo.upsertHabitLog(habitId: b, day: '2026-03-11', value: 1);
    await pumpEventQueue();

    expect(emissions.last, hasLength(2));
    expect(emissions.last.map((l) => l.habitId), containsAll([a, b]));
  });

  test('deleteHabit removes logs via cascade', () async {
    final habitId = await repo.createHabit(name: 'Gym', kind: 'check');
    await repo.upsertHabitLog(habitId: habitId, day: '2026-03-11', value: 1);
    await repo.deleteHabit(habitId);
    expect(await db.select(db.habitLogs).get(), isEmpty);
  });

  test('reorderHabits writes sortOrder by list position', () async {
    final a = await repo.createHabit(name: 'A', kind: 'check');
    final b = await repo.createHabit(name: 'B', kind: 'check');
    final c = await repo.createHabit(name: 'C', kind: 'check');
    await repo.reorderHabits([c, a, b]);
    final habits = await repo.getHabits();
    final byName = {for (final h in habits) h.name: h.sortOrder};
    expect(byName['C'], 0);
    expect(byName['A'], 1);
    expect(byName['B'], 2);
  });

  test('archive/unarchive round-trips', () async {
    final id = await repo.createHabit(name: 'Gym', kind: 'check');
    await repo.archiveHabit(id);
    var habits = await repo.getHabits();
    expect(habits.single.archivedAt, isNotNull);
    await repo.unarchiveHabit(id);
    habits = await repo.getHabits();
    expect(habits.single.archivedAt, isNull);
  });
}
