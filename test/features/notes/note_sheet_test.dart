import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/features/notes/ui/notes_screen.dart';
import '../../helpers/orbit_test_harness.dart';

/// Note sheet tests: create / edit / delete / pin and the habit/day tags.
/// Fixed clock 2026-03-11 08:00 NPT (Wednesday).
void main() {
  setUp(useOrbitReducedMotion);
  final fixedInstant = DateTime.utc(2026, 3, 11, 2, 15);
  const today = '2026-03-11';

  late AppDatabase db;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
  });

  Future<void> disposeNotes(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await tester.runAsync(() => db.close());
  }

  Future<int> addNote({
    required String title,
    String body = '',
    bool pinned = false,
    int? habitId,
    String? dayKey,
  }) {
    return db
        .into(db.notes)
        .insert(
          NotesCompanion.insert(
            createdAt: fixedInstant.millisecondsSinceEpoch,
            updatedAt: fixedInstant.millisecondsSinceEpoch,
            title: Value(title),
            body: Value(body),
            pinned: Value(pinned ? 1 : 0),
            habitId: Value(habitId),
            dayKey: Value(dayKey),
          ),
        );
  }

  Future<int> addHabit(String name) => db
      .into(db.habits)
      .insert(
        HabitsCompanion.insert(
          name: name,
          kind: 'check',
          createdAt: fixedInstant.millisecondsSinceEpoch,
        ),
      );

  Future<void> pumpNotes(
    WidgetTester tester, {
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => fixedInstant),
          nowTickProvider.overrideWith((ref) => Stream.value(fixedInstant)),
        ],
        child: orbitTestFrame(child: const NotesScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openNewSheet(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('notes-new')));
    await tester.pumpAndSettle();
    expect(find.text('New note'), findsOneWidget);
  }

  Future<void> fillTitle(WidgetTester tester, String title) async {
    await tester.enterText(find.byKey(const Key('note-title')), title);
    await tester.pumpAndSettle();
  }

  Future<void> fillBody(WidgetTester tester, String body) async {
    await tester.enterText(find.byKey(const Key('note-body')), body);
    await tester.pumpAndSettle();
  }

  bool saveEnabled(WidgetTester tester) =>
      tester
          .widget<InkWell>(
            find.descendant(
              of: find.byKey(const Key('note-save')),
              matching: find.byType(InkWell),
            ),
          )
          .onTap !=
      null;

  Future<void> tapSave(WidgetTester tester) async {
    final save = find.byKey(const Key('note-save'));
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
  }

  Future<List<Note>> allNotes() => db.select(db.notes).get();

  testWidgets('create: save is disabled until title or body is written',
      (tester) async {
    await pumpNotes(tester);
    await openNewSheet(tester);

    expect(saveEnabled(tester), isFalse);
    await fillBody(tester, 'Only a body is enough.');
    expect(saveEnabled(tester), isTrue);
    await tapSave(tester);

    final notes = await allNotes();
    expect(notes, hasLength(1));
    expect(notes.single.title, '');
    expect(notes.single.body, 'Only a body is enough.');
    await disposeNotes(tester);
  });

  testWidgets('create: saves title, body and the pin toggle', (tester) async {
    await pumpNotes(tester);
    await openNewSheet(tester);

    await fillTitle(tester, 'Run felt easy');
    await fillBody(tester, 'Kept 5:40 pace for 4 km.');
    await tester.tap(find.byKey(const Key('note-pin')));
    await tester.pumpAndSettle();
    await tapSave(tester);

    final notes = await allNotes();
    expect(notes.single.title, 'Run felt easy');
    expect(notes.single.body, 'Kept 5:40 pace for 4 km.');
    expect(notes.single.pinned, 1);
    expect(find.text('PINNED'), findsOneWidget);
    await disposeNotes(tester);
  });

  testWidgets('tag: Habit stores the picked habit id', (tester) async {
    final habitId = await addHabit('Morning Run');
    await pumpNotes(tester);
    await openNewSheet(tester);

    await fillTitle(tester, 'Knee felt off');
    await tester.tap(find.text('Habit'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('note-habit-$habitId')));
    await tester.pumpAndSettle();
    await tapSave(tester);

    final note = (await allNotes()).single;
    expect(note.habitId, habitId);
    expect(note.dayKey, isNull);
    expect(find.text('Morning Run'), findsOneWidget);
    await disposeNotes(tester);
  });

  testWidgets('tag: Day defaults to today', (tester) async {
    await pumpNotes(tester);
    await openNewSheet(tester);

    await fillTitle(tester, 'Spending check');
    await tester.tap(find.text('Day'));
    await tester.pumpAndSettle();
    expect(find.text('Today'), findsOneWidget);
    await tapSave(tester);

    final note = (await allNotes()).single;
    expect(note.dayKey, today);
    expect(note.habitId, isNull);
    await disposeNotes(tester);
  });

  testWidgets('edit: changes content, pin and tag, then delete confirms',
      (tester) async {
    final habitId = await addHabit('Morning Run');
    final id = await addNote(title: 'Old title', body: 'Old body');
    await pumpNotes(tester);

    await tester.tap(find.byKey(Key('note-row-$id')));
    await tester.pumpAndSettle();
    expect(find.text('Edit note'), findsOneWidget);

    await fillTitle(tester, 'New title');
    await fillBody(tester, 'New body.');
    await tester.tap(find.byKey(const Key('note-pin')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Habit'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('note-habit-$habitId')));
    await tester.pumpAndSettle();
    await tapSave(tester);

    final updated = (await allNotes()).single;
    expect(updated.title, 'New title');
    expect(updated.body, 'New body.');
    expect(updated.pinned, 1);
    expect(updated.habitId, habitId);

    await tester.tap(find.byKey(Key('note-row-$id')));
    await tester.pumpAndSettle();
    final delete = find.byKey(const Key('note-delete'));
    await tester.ensureVisible(delete);
    await tester.pumpAndSettle();
    await tester.tap(delete);
    await tester.pumpAndSettle();
    expect(find.text('Delete note?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('note-delete-confirm')));
    await tester.pumpAndSettle();

    expect(await allNotes(), isEmpty);
    expect(find.text('No notes yet'), findsOneWidget);
    await disposeNotes(tester);
  });

  testWidgets('fits 320 px at 1.3x text with the keyboard inset',
      (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpNotes(tester, size: const Size(320, 900));
    await openNewSheet(tester);
    await fillTitle(tester, 'A long title on a small phone');
    expect(tester.takeException(), isNull);
    await disposeNotes(tester);
  });
}
