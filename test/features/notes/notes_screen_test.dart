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

/// Notes screen tests: groups, search, filters, empty states, the
/// checklist count/preview and the privacy line. Fixed clock
/// 2026-03-11 08:00 NPT (Wednesday).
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

  int msAt(int y, int m, int d, [int hour = 8]) =>
      DateTime.utc(y, m, d, hour - 5, 15).millisecondsSinceEpoch;

  Future<int> addNote({
    required String title,
    String body = '',
    bool pinned = false,
    int? habitId,
    String? dayKey,
    int? updatedAt,
  }) {
    final stamp = updatedAt ?? fixedInstant.millisecondsSinceEpoch;
    return db
        .into(db.notes)
        .insert(
          NotesCompanion.insert(
            createdAt: stamp,
            updatedAt: stamp,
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
    int? habitId,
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
        child: orbitTestFrame(child: NotesScreen(habitId: habitId)),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> search(WidgetTester tester, String text) async {
    await tester.enterText(find.byKey(const Key('notes-search')), text);
    await tester.pumpAndSettle();
  }

  testWidgets('shows Pinned / Today / This week / Earlier groups and the '
      'privacy line', (tester) async {
    final habitId = await addHabit('Morning Run');
    await addNote(
      title: 'Internship prep list',
      body: 'Resume v3, two project write-ups.',
      pinned: true,
      updatedAt: msAt(2026, 3, 9),
    );
    await addNote(
      title: 'Run felt easy',
      body: 'Kept 5:40 pace for 4 km.',
      habitId: habitId,
      updatedAt: msAt(2026, 3, 11, 7),
    );
    await addNote(
      title: 'Spending check',
      body: 'Food under Rs 600 this week.',
      dayKey: today,
      updatedAt: msAt(2026, 3, 11, 13),
    );
    await addNote(
      title: 'Knee',
      body: 'Stretch before runs.',
      updatedAt: msAt(2026, 3, 9),
    );
    await addNote(
      title: 'Lab ideas',
      body: 'Compare drift vs sqflite.',
      updatedAt: msAt(2026, 3, 1),
    );

    await pumpNotes(tester);

    expect(find.text('PINNED'), findsOneWidget);
    expect(find.text('TODAY'), findsOneWidget);
    expect(find.text('THIS WEEK'), findsOneWidget);
    expect(find.text('EARLIER'), findsOneWidget);
    expect(find.text('Internship prep list'), findsOneWidget);
    expect(find.text('Run felt easy'), findsOneWidget);
    expect(find.text('Knee'), findsOneWidget);
    expect(find.text('Morning Run'), findsOneWidget);
    expect(find.text('Wed 11 Mar'), findsOneWidget);
    final listScrollable = find.descendant(
      of: find.byType(ListView),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.byKey(const Key('notes-privacy')),
      200,
      scrollable: listScrollable,
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Notes stay on this phone. Coach never sees them.'),
      findsOneWidget,
    );
    await disposeNotes(tester);
  });

  testWidgets('search matches title and body, and shows No notes match',
      (tester) async {
    await addNote(title: 'Knee', body: 'Stretch before runs.');
    await addNote(title: 'Lab ideas', body: 'Compare drift vs sqflite.');
    await pumpNotes(tester);

    await search(tester, 'knee');
    expect(find.text('Knee'), findsOneWidget);
    expect(find.text('Lab ideas'), findsNothing);

    await search(tester, 'drift');
    expect(find.text('Lab ideas'), findsOneWidget);
    expect(find.text('Knee'), findsNothing);

    await search(tester, 'zzzz');
    expect(find.text('No notes match'), findsOneWidget);
    await disposeNotes(tester);
  });

  testWidgets('filter chips split All / Pinned / Habits / Days',
      (tester) async {
    final habitId = await addHabit('Morning Run');
    await addNote(title: 'Pinned note', pinned: true);
    await addNote(title: 'Habit note', habitId: habitId);
    await addNote(title: 'Day note', dayKey: today);
    await addNote(title: 'Plain note');
    await pumpNotes(tester);

    Future<void> tapFilter(String name) async {
      await tester.tap(find.byKey(Key('notes-filter-$name')));
      await tester.pumpAndSettle();
    }

    await tapFilter('pinned');
    expect(find.text('Pinned note'), findsOneWidget);
    expect(find.text('Plain note'), findsNothing);

    await tapFilter('habits');
    expect(find.text('Habit note'), findsOneWidget);
    expect(find.text('Pinned note'), findsNothing);

    await tapFilter('days');
    expect(find.text('Day note'), findsOneWidget);
    expect(find.text('Habit note'), findsNothing);

    await tapFilter('all');
    expect(find.text('Plain note'), findsOneWidget);
    await disposeNotes(tester);
  });

  testWidgets('shows the empty state and the no-hits state', (tester) async {
    await pumpNotes(tester);
    expect(find.text('No notes yet'), findsOneWidget);
    expect(find.text('Tap + to write one.'), findsOneWidget);

    await search(tester, 'anything');
    expect(find.text('No notes match'), findsOneWidget);
    expect(find.text('Tap + to write one.'), findsNothing);
    await disposeNotes(tester);
  });

  testWidgets('checklist bodies show a done/total count and a preview '
      'without the markers', (tester) async {
    await addNote(
      title: 'Shopping',
      body: '- [ ] buy milk\n- [x] done thing\n- [ ] eggs\n- [ ] bread',
    );
    await addNote(title: 'Plain', body: '- not a marker');
    await pumpNotes(tester);

    expect(find.text('1/4'), findsOneWidget);
    // The card preview strips the '- [ ]' markers.
    expect(find.text('buy milk\ndone thing\neggs\nbread'), findsOneWidget);
    expect(find.text('- not a marker'), findsOneWidget);
    await disposeNotes(tester);
  });

  testWidgets('privacy line is fully visible at 320 px and 1.3x text',
      (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(
      tester.platformDispatcher.clearTextScaleFactorTestValue,
    );
    await pumpNotes(tester, size: const Size(320, 900));

    final listScrollable = find.descendant(
      of: find.byType(ListView),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.byKey(const Key('notes-privacy')),
      200,
      scrollable: listScrollable,
    );
    await tester.pumpAndSettle();

    final privacy = tester.getRect(find.byKey(const Key('notes-privacy')));
    expect(privacy.left, greaterThanOrEqualTo(0));
    expect(privacy.right, lessThanOrEqualTo(320));
    expect(tester.takeException(), isNull);
    await disposeNotes(tester);
  });

  testWidgets('fits 320 px at 1.3x text with full groups', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(
      tester.platformDispatcher.clearTextScaleFactorTestValue,
    );
    await addNote(
      title: 'A fairly long note title that must ellipsise',
      body: 'Two lines of body copy that should clamp cleanly without '
          'overflowing the card on the narrowest phone at the largest font.',
      pinned: true,
      updatedAt: msAt(2026, 3, 9),
    );
    await addNote(
      title: 'Today note',
      body: 'Body.',
      updatedAt: fixedInstant.millisecondsSinceEpoch,
    );
    await addNote(
      title: 'Older note',
      body: 'Body.',
      updatedAt: msAt(2026, 3, 1),
    );

    await pumpNotes(tester, size: const Size(320, 1400));
    expect(find.text('PINNED'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await disposeNotes(tester);
  });


  testWidgets('title shows at 1.3x text on a 320px screen without overflow', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await addNote(title: 'Knee', body: 'Stretch before runs.');

    await pumpNotes(tester, size: const Size(320, 900));

    expect(find.text('Notes'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await disposeNotes(tester);
  });
}
