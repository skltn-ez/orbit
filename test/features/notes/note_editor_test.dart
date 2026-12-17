import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:orbit/app/orbit_app.dart';
import 'package:orbit/app/router.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/prefs/prefs_repository.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/features/notes/ui/note_editor_screen.dart';
import '../../helpers/orbit_test_harness.dart';

/// Note editor tests: autosave on back, the Save pill, checklist lines,
/// tag chips, the keyboard-pinned toolbar, delete and pin.
/// Fixed clock 2026-03-11 08:00 NPT (Wednesday).
void main() {
  setUp(useOrbitReducedMotion);
  final fixedInstant = DateTime.utc(2026, 3, 11, 2, 15);
  const today = '2026-03-11';

  late AppDatabase db;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null),
  );

  Future<void> disposeApp(WidgetTester tester) async {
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

  Future<void> openNew(GoRouter router, WidgetTester tester) async {
    router.push('/notes/new');
    await tester.pumpAndSettle();
    expect(find.byType(NoteEditorScreen), findsOneWidget);
    expect(find.byKey(const Key('note-title')), findsOneWidget);
  }

  Future<void> openNote(
    GoRouter router,
    WidgetTester tester,
    int id,
  ) async {
    router.push('/notes/$id');
    await tester.pumpAndSettle();
    expect(find.byType(NoteEditorScreen), findsOneWidget);
  }

  /// The test text-input channel strips '\n', so Enter is simulated by
  /// writing the line controller directly (the editor listens on the
  /// controllers, exactly like real IME input does).
  void setLineText(WidgetTester tester, String key, String text) {
    tester
        .widget<TextField>(find.byKey(Key(key)))
        .controller!
        .text = text;
  }

  Future<List<Note>> allNotes() => db.select(db.notes).get();

  List<MethodCall> mockHaptics() {
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          calls.add(call);
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );
    return calls;
  }

  Future<void> tapNoteHapticControls(
    GoRouter router,
    WidgetTester tester,
  ) async {
    await openNew(router, tester);
    await tester.enterText(find.byKey(const Key('note-title')), 'Haptic test');
    await tester.tap(find.byKey(const Key('note-pin')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('note-add-item')));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(LucideIcons.square));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('note-save')));
    await tester.pumpAndSettle();
  }

  testWidgets('new note -> type -> back autosaves', (tester) async {
    final router = await pumpApp(tester);
    await openNew(router, tester);

    await tester.enterText(
      find.byKey(const Key('note-title')),
      'Run felt easy',
    );
    await tester.enterText(
      find.byKey(const Key('note-line-1')),
      'Kept 5:40 pace for 4 km.',
    );
    await tester.tap(find.byKey(const Key('note-editor-back')));
    await tester.pumpAndSettle();

    final notes = await allNotes();
    expect(notes, hasLength(1));
    expect(notes.single.title, 'Run felt easy');
    expect(notes.single.body, 'Kept 5:40 pace for 4 km.');
    await disposeApp(tester);
  });

  testWidgets('empty new note -> back discards silently', (tester) async {
    final router = await pumpApp(tester);
    await openNew(router, tester);

    await tester.tap(find.byKey(const Key('note-editor-back')));
    await tester.pumpAndSettle();

    expect(await allNotes(), isEmpty);
    expect(find.text('Note saved'), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('Save pill saves and shows the snackbar', (tester) async {
    final router = await pumpApp(tester);
    await openNew(router, tester);

    await tester.enterText(find.byKey(const Key('note-title')), 'Saved');
    await tester.tap(find.byKey(const Key('note-save')));
    await tester.pumpAndSettle();

    expect(find.text('Note saved'), findsOneWidget);
    expect((await allNotes()).single.title, 'Saved');
    await disposeApp(tester);
  });

  testWidgets('pin, checkbox and Save fire selection haptics', (tester) async {
    final calls = mockHaptics();
    final router = await pumpApp(tester);
    await tapNoteHapticControls(router, tester);

    expect(
      calls.where((call) => call.method == 'HapticFeedback.vibrate'),
      hasLength(3),
    );
    await disposeApp(tester);
  });

  testWidgets('Haptics Off silences pin, checkbox and Save', (tester) async {
    final calls = mockHaptics();
    await db
        .into(db.appSettings)
        .insert(AppSettingsCompanion.insert(key: prefsHapticsKey, value: '0'));
    final router = await pumpApp(tester);
    await tapNoteHapticControls(router, tester);

    expect(
      calls.where((call) => call.method == 'HapticFeedback.vibrate'),
      isEmpty,
    );
    await disposeApp(tester);
  });

  testWidgets('list item toggle round-trips through the body text',
      (tester) async {
    final router = await pumpApp(tester);
    await openNew(router, tester);

    await tester.tap(find.byKey(const Key('note-add-item')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('note-line-2')),
      'buy milk',
    );
    await tester.tap(find.byIcon(LucideIcons.square));
    await tester.pumpAndSettle();
    expect(find.byIcon(LucideIcons.checkSquare), findsOneWidget);

    await tester.tap(find.byKey(const Key('note-save')));
    await tester.pumpAndSettle();

    expect((await allNotes()).single.body, '- [x] buy milk');
    await disposeApp(tester);
  });

  testWidgets('Enter on a list line makes a new list line; Enter on an '
      'empty list line ends the list', (tester) async {
    final router = await pumpApp(tester);
    await openNew(router, tester);

    await tester.tap(find.byKey(const Key('note-add-item')));
    await tester.pumpAndSettle();
    setLineText(tester, 'note-line-2', 'abc\n');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('note-line-3')), findsOneWidget);

    // Enter on the now-empty list line ends the list.
    setLineText(tester, 'note-line-3', '\n');
    await tester.pumpAndSettle();
    setLineText(tester, 'note-line-4', 'done');
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('note-editor-back')));
    await tester.pumpAndSettle();

    expect((await allNotes()).single.body, '- [ ] abc\n\ndone');
    await disposeApp(tester);
  });

  testWidgets('tag chips add and clear habit and day tags', (tester) async {
    final habitId = await addHabit('Morning Run');
    final router = await pumpApp(tester);
    await openNew(router, tester);

    await tester.enterText(find.byKey(const Key('note-title')), 'Tagged');

    await tester.tap(find.byKey(const Key('note-tool-habit')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('note-habit-$habitId')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('note-tag-habit-chip')), findsOneWidget);
    expect(find.text('Morning Run'), findsWidgets);

    await tester.tap(find.byKey(const Key('note-tool-day')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('note-tag-day-chip')), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);

    // The x on each chip clears its tag.
    for (final chipKey in [
      const Key('note-tag-habit-chip'),
      const Key('note-tag-day-chip'),
    ]) {
      await tester.tap(
        find.descendant(
          of: find.byKey(chipKey),
          matching: find.byType(GestureDetector),
        ),
      );
      await tester.pumpAndSettle();
    }
    expect(find.byKey(const Key('note-tag-habit-chip')), findsNothing);
    expect(find.byKey(const Key('note-tag-day-chip')), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('toolbar sits above a simulated keyboard inset',
      (tester) async {
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);
    final router = await pumpApp(tester);
    await openNew(router, tester);

    // viewInsets are physical pixels; MediaQuery and getRect are logical.
    final dpr = tester.view.devicePixelRatio;
    final height = tester.view.physicalSize.height / dpr;
    final inset = 300 / dpr;
    final rect = tester.getRect(find.byKey(const Key('note-tool-day')));
    expect(rect.bottom, lessThanOrEqualTo(height - inset));
    expect(rect.bottom, greaterThan(height - inset - 40));
    await disposeApp(tester);
  });

  testWidgets('existing note: overflow Delete confirms and removes',
      (tester) async {
    final id = await addNote(title: 'Doomed');
    final router = await pumpApp(tester);
    await openNote(router, tester, id);

    await tester.tap(find.byKey(const Key('note-overflow')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete note?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('orbit-confirm-action')));
    await tester.pumpAndSettle();

    expect(await allNotes(), isEmpty);
    await disposeApp(tester);
  });

  testWidgets('pin toggle persists through autosave on back', (tester) async {
    final id = await addNote(title: 'Pin me');
    final router = await pumpApp(tester);
    await openNote(router, tester, id);

    await tester.tap(find.byKey(const Key('note-pin')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('note-editor-back')));
    await tester.pumpAndSettle();

    final note = await db
        .select(db.notes)
        .getSingle();
    expect(note.pinned, 1);
    await disposeApp(tester);
  });

  testWidgets('day tag defaults to today from the app clock',
      (tester) async {
    final router = await pumpApp(tester);
    await openNew(router, tester);

    await tester.enterText(find.byKey(const Key('note-title')), 'Day');
    await tester.tap(find.byKey(const Key('note-tool-day')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('note-save')));
    await tester.pumpAndSettle();

    expect((await allNotes()).single.dayKey, today);
    await disposeApp(tester);
  });
}
