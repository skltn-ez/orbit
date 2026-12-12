import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/features/notes/data/notes_repository.dart';

/// Repository tests on an in-memory DB. The clock is mutable so a test can
/// move "now" between writes and check the timestamps.
void main() {
  late AppDatabase db;
  late NotesRepository repo;
  late DateTime now;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
    now = DateTime.utc(2026, 3, 11, 2, 15);
    repo = NotesRepository(db, () => now);
  });

  tearDown(() => db.close());

  Future<int> createHabit(String name) {
    return db
        .into(db.habits)
        .insert(
          HabitsCompanion.insert(
            name: name,
            kind: 'check',
            createdAt: now.millisecondsSinceEpoch,
          ),
        );
  }

  test('createNote stores fields and clock timestamps', () async {
    final id = await repo.createNote(
      title: 'Run felt easy',
      body: 'Kept 5:40 pace for 4 km.',
      pinned: true,
      dayKey: '2026-03-11',
    );
    final note = await repo.getNote(id);
    expect(note, isNotNull);
    expect(note!.title, 'Run felt easy');
    expect(note.body, 'Kept 5:40 pace for 4 km.');
    expect(note.pinned, 1);
    expect(note.dayKey, '2026-03-11');
    expect(note.habitId, isNull);
    expect(note.createdAt, now.millisecondsSinceEpoch);
    expect(note.updatedAt, now.millisecondsSinceEpoch);
  });

  test('updateNote changes content, tag, pin and bumps updatedAt', () async {
    final id = await repo.createNote(title: 'Old', body: 'Old body');
    now = now.add(const Duration(minutes: 5));
    await repo.updateNote(
      id,
      title: 'New',
      body: 'New body',
      pinned: true,
      habitId: null,
      dayKey: '2026-03-10',
    );
    final note = await repo.getNote(id);
    expect(note!.title, 'New');
    expect(note.body, 'New body');
    expect(note.pinned, 1);
    expect(note.dayKey, '2026-03-10');
    expect(note.updatedAt, now.millisecondsSinceEpoch);
  });

  test('setPinned toggles without moving updatedAt', () async {
    final id = await repo.createNote(title: 'A', body: 'B');
    now = now.add(const Duration(minutes: 5));
    await repo.setPinned(id, true);
    final note = await repo.getNote(id);
    expect(note!.pinned, 1);
    expect(note.updatedAt, now.subtract(const Duration(minutes: 5))
        .millisecondsSinceEpoch);
    await repo.setPinned(id, false);
    expect((await repo.getNote(id))!.pinned, 0);
  });

  test('watchNotes is newest edit first', () async {
    now = DateTime.utc(2026, 3, 9, 2, 15);
    await repo.createNote(title: 'Oldest', body: '');
    now = DateTime.utc(2026, 3, 10, 2, 15);
    await repo.createNote(title: 'Middle', body: '');
    now = DateTime.utc(2026, 3, 11, 2, 15);
    await repo.createNote(title: 'Newest', body: '');

    final notes = await repo.watchNotes().first;
    expect(notes.map((n) => n.title), ['Newest', 'Middle', 'Oldest']);
  });

  test('search matches title and body, case-insensitively', () async {
    await repo.createNote(title: 'Knee', body: 'Stretch before runs.');
    await repo.createNote(title: 'Lab ideas', body: 'Compare drift vs sqflite.');
    await repo.createNote(title: 'Spending check', body: 'Food under Rs 600.');

    final byTitle = await repo.watchNotes(search: 'knee').first;
    expect(byTitle.map((n) => n.title), ['Knee']);

    final byBody = await repo.watchNotes(search: 'DRIFT').first;
    expect(byBody.map((n) => n.title), ['Lab ideas']);
  });

  test('filters split all / pinned / habits / days', () async {
    final habitId = await createHabit('Morning Run');
    await repo.createNote(title: 'Pinned', body: '', pinned: true);
    await repo.createNote(title: 'Habit', body: '', habitId: habitId);
    await repo.createNote(title: 'Day', body: '', dayKey: '2026-03-11');
    await repo.createNote(title: 'Plain', body: '');

    Future<List<String>> titles(NoteFilter filter) async =>
        (await repo.watchNotes(filter: filter).first)
            .map((n) => n.title)
            .toList();

    expect(await titles(NoteFilter.all), hasLength(4));
    expect(await titles(NoteFilter.pinned), ['Pinned']);
    expect(await titles(NoteFilter.habits), ['Habit']);
    expect(await titles(NoteFilter.days), ['Day']);
  });

  test('habitId narrows the stream to one habit', () async {
    final run = await createHabit('Morning Run');
    final knee = await createHabit('Knee');
    await repo.createNote(title: 'Run note', body: '', habitId: run);
    await repo.createNote(title: 'Knee note', body: '', habitId: knee);
    await repo.createNote(title: 'Plain', body: '');

    final notes = await repo.watchNotes(habitId: run).first;
    expect(notes.map((n) => n.title), ['Run note']);
  });

  test('deleteNote removes the row', () async {
    final id = await repo.createNote(title: 'Gone', body: '');
    await repo.deleteNote(id);
    expect(await repo.getNote(id), isNull);
    expect(await repo.watchNotes().first, isEmpty);
  });
}
