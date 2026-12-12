import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:orbit/app/orbit_app.dart';
import 'package:orbit/app/router.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/features/habits/ui/habit_detail_screen.dart';
import 'package:orbit/features/notes/ui/note_editor_screen.dart';
import 'package:orbit/features/notes/ui/notes_screen.dart';
import '../../helpers/orbit_test_harness.dart';

/// Notes entry points: Today header button, speed dial Note item, the
/// habit detail "Notes on this habit" section and the list rows — all
/// opening the full-screen editor routes.
void main() {
  setUp(useOrbitReducedMotion);
  final fixedInstant = DateTime.utc(2026, 3, 11, 2, 15);

  late AppDatabase db;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
  });

  Future<void> disposeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await tester.runAsync(() => db.close());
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

  Future<int> addNote({
    required String title,
    int? habitId,
  }) =>
      db
          .into(db.notes)
          .insert(
            NotesCompanion.insert(
              createdAt: fixedInstant.millisecondsSinceEpoch,
              updatedAt: fixedInstant.millisecondsSinceEpoch,
              title: Value(title),
              habitId: Value(habitId),
            ),
          );

  Future<GoRouter> pumpApp(WidgetTester tester) async {
    final router = buildOrbitRouter();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => fixedInstant),
          nowTickProvider.overrideWith((ref) => Stream.value(fixedInstant)),
        ],
        child: OrbitApp(router: router),
      ),
    );
    await tester.pumpAndSettle();
    return router;
  }

  testWidgets('Today header Notes button opens the Notes screen',
      (tester) async {
    await pumpApp(tester);
    expect(find.byKey(const Key('today-notes')), findsOneWidget);
    await tester.tap(find.byKey(const Key('today-notes')));
    await tester.pumpAndSettle();

    expect(find.byType(NotesScreen), findsOneWidget);
    expect(find.byKey(const Key('notes-search')), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('speed dial Note item opens the new-note editor',
      (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const Key('create-menu-open')));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Note'));
    await tester.pumpAndSettle();
    expect(find.byType(NoteEditorScreen), findsOneWidget);
    expect(find.byKey(const Key('note-title')), findsOneWidget);
    expect(find.byKey(const Key('note-save')), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('habit detail lists its notes and See all scopes Notes',
      (tester) async {
    final runId = await addHabit('Morning Run');
    final otherId = await addHabit('Reading');
    await addNote(title: 'Run felt easy', habitId: runId);
    await addNote(title: 'Other habit note', habitId: otherId);
    final router = await pumpApp(tester);

    router.push('/habit/$runId');
    await tester.pumpAndSettle();

    final detailScroll = find.descendant(
      of: find.byType(HabitDetailScreen),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.byKey(const Key('habit-notes-see-all')),
      250,
      scrollable: detailScroll.first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Notes on this habit'), findsOneWidget);
    expect(find.text('Run felt easy'), findsOneWidget);
    expect(find.text('Other habit note'), findsNothing);

    await tester.tap(find.byKey(const Key('habit-notes-see-all')));
    await tester.pumpAndSettle();
    expect(find.byType(NotesScreen), findsOneWidget);
    expect(find.text('Run felt easy'), findsOneWidget);
    expect(find.text('Other habit note'), findsNothing);

    await disposeApp(tester);
  });

  testWidgets('tapping a habit note opens the note editor', (tester) async {
    final habitId = await addHabit('Morning Run');
    final noteId = await addNote(title: 'Knee note', habitId: habitId);
    final router = await pumpApp(tester);

    router.push('/habit/$habitId');
    await tester.pumpAndSettle();

    final detailScroll = find.descendant(
      of: find.byType(HabitDetailScreen),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.byKey(Key('habit-note-$noteId')),
      250,
      scrollable: detailScroll.first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('habit-note-$noteId')));
    await tester.pumpAndSettle();

    expect(find.byType(NoteEditorScreen), findsOneWidget);
    expect(find.byKey(const Key('note-overflow')), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('tapping a notes row opens the note editor', (tester) async {
    final noteId = await addNote(title: 'Knee');
    final router = await pumpApp(tester);

    router.push('/notes');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('note-row-$noteId')));
    await tester.pumpAndSettle();

    expect(find.byType(NoteEditorScreen), findsOneWidget);
    expect(find.byKey(const Key('note-title')), findsOneWidget);
    expect(find.byKey(const Key('note-overflow')), findsOneWidget);
    await disposeApp(tester);
  });
}
