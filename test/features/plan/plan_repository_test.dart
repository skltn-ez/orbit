import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/features/plan/data/plan_repository.dart';

/// Fixed instant: 2026-03-10 18:16 UTC = 2026-03-11 00:01 NPT (Wednesday).
void main() {
  final fixedInstant = DateTime.utc(2026, 3, 10, 18, 16);

  late AppDatabase db;
  late ProviderContainer container;
  late PlanRepository plan;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(() => fixedInstant),
      ],
    );
    plan = container.read(planRepositoryProvider);
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  group('weekly items', () {
    test('addItem stores every field and stamps createdAt', () async {
      final id = await plan.addItem(
        name: 'DBMS',
        kind: 'class',
        weekdayMask: 65, // Sun + Tue
        startMinute: 600,
        endMinute: 690,
        location: 'Room 204',
        note: 'bring lab manual',
        validFrom: '2026-01-05',
        validUntil: '2026-05-29',
        sortOrder: 2,
      );

      final item = (await plan.getItems()).single;
      expect(item.id, id);
      expect(item.name, 'DBMS');
      expect(item.kind, 'class');
      expect(item.weekdayMask, 65);
      expect(item.startMinute, 600);
      expect(item.endMinute, 690);
      expect(item.location, 'Room 204');
      expect(item.note, 'bring lab manual');
      expect(item.validFrom, '2026-01-05');
      expect(item.validUntil, '2026-05-29');
      expect(item.sortOrder, 2);
      expect(item.archivedAt, isNull);
      expect(item.createdAt, fixedInstant.millisecondsSinceEpoch);
    });

    test('optional columns default to NULL', () async {
      await plan.addItem(
        name: 'Gym',
        kind: 'training',
        weekdayMask: 21, // Mon + Wed + Fri
        startMinute: 1095,
        endMinute: 1155,
      );
      final item = (await plan.getItems()).single;
      expect(item.location, isNull);
      expect(item.note, isNull);
      expect(item.validFrom, isNull);
      expect(item.validUntil, isNull);
      expect(item.sortOrder, 0);
    });

    test('watchItems emits new rows and orders by sortOrder then start', () async {
      final seen = <List<PlanItem>>[];
      final sub = plan.watchItems().listen(seen.add);
      addTearDown(sub.cancel);

      await plan.addItem(
        name: 'Late',
        kind: 'class',
        weekdayMask: 1,
        startMinute: 900,
        endMinute: 960,
      );
      await plan.addItem(
        name: 'Early',
        kind: 'class',
        weekdayMask: 1,
        startMinute: 600,
        endMinute: 660,
        sortOrder: 1,
      );
      await pumpEventQueue();

      final last = seen.last;
      expect(last.map((i) => i.name), ['Late', 'Early']);
    });

    test('updateItem changes fields and can clear the semester window', () async {
      final id = await plan.addItem(
        name: 'DBMS',
        kind: 'class',
        weekdayMask: 65,
        startMinute: 600,
        endMinute: 690,
        validFrom: '2026-01-05',
        validUntil: '2026-05-29',
        location: 'Room 204',
      );

      await plan.updateItem(
        id,
        name: 'DBMS II',
        kind: 'exam',
        weekdayMask: 3,
        startMinute: 630,
        endMinute: 720,
        location: const Value(null),
        validFrom: const Value(null),
      );

      final item = (await plan.getItems()).single;
      expect(item.name, 'DBMS II');
      expect(item.kind, 'exam');
      expect(item.weekdayMask, 3);
      expect(item.startMinute, 630);
      expect(item.endMinute, 720);
      // Value(null) clears; omitted fields keep their value.
      expect(item.location, isNull);
      expect(item.validFrom, isNull);
      expect(item.validUntil, '2026-05-29');
    });

    test('archiveItem hides the row and unarchive brings it back', () async {
      final id = await plan.addItem(
        name: 'Gym',
        kind: 'training',
        weekdayMask: 21,
        startMinute: 1095,
        endMinute: 1155,
      );

      await plan.archiveItem(id);
      expect(await plan.getItems(), isEmpty);
      expect(await plan.getItems(includeArchived: true), hasLength(1));
      final archived = (await plan.getItems(includeArchived: true)).single;
      expect(archived.archivedAt, fixedInstant.millisecondsSinceEpoch);

      await plan.unarchiveItem(id);
      final restored = (await plan.getItems()).single;
      expect(restored.archivedAt, isNull);
      expect(restored.name, 'Gym');
    });

    test('deleteItem removes the row for good', () async {
      final id = await plan.addItem(
        name: 'Gym',
        kind: 'training',
        weekdayMask: 21,
        startMinute: 1095,
        endMinute: 1155,
      );
      await plan.deleteItem(id);
      expect(await plan.getItems(includeArchived: true), isEmpty);
    });

    test('CHECK: end must be after start', () async {
      await expectLater(
        plan.addItem(
          name: 'Bad',
          kind: 'class',
          weekdayMask: 1,
          startMinute: 600,
          endMinute: 600,
        ),
        throwsA(isA<SqliteException>()),
      );
    });

    test('CHECK: unknown kind is rejected', () async {
      await expectLater(
        plan.addItem(
          name: 'Bad',
          kind: 'lecture',
          weekdayMask: 1,
          startMinute: 600,
          endMinute: 660,
        ),
        throwsA(isA<SqliteException>()),
      );
    });

    test('CHECK: an entry with no weekdays is rejected', () async {
      // weekday_mask is 1..127 now: a row with no days would never show up
      // anywhere, so the schema refuses it instead of storing a dead row.
      await expectLater(
        plan.addItem(
          name: 'Nowhere',
          kind: 'class',
          weekdayMask: 0,
          startMinute: 600,
          endMinute: 660,
        ),
        throwsA(isA<SqliteException>()),
      );
      expect(await plan.getItems(includeArchived: true), isEmpty);
    });

    test('CHECK: minute ranges are enforced', () async {
      await expectLater(
        plan.addItem(
          name: 'Bad',
          kind: 'class',
          weekdayMask: 1,
          startMinute: -1,
          endMinute: 660,
        ),
        throwsA(isA<SqliteException>()),
      );
      await expectLater(
        plan.addItem(
          name: 'Bad',
          kind: 'class',
          weekdayMask: 1,
          startMinute: 600,
          endMinute: 1441,
        ),
        throwsA(isA<SqliteException>()),
      );
      await expectLater(
        plan.addItem(
          name: 'Bad',
          kind: 'class',
          weekdayMask: 128,
          startMinute: 600,
          endMinute: 660,
        ),
        throwsA(isA<SqliteException>()),
      );
    });
  });

  group('one-off events', () {
    test('addEvent stores every field, newest day last', () async {
      final examId = await plan.addEvent(
        name: 'Database exam',
        kind: 'exam',
        day: '2026-03-11',
        startMinute: 540,
        endMinute: 660,
        location: 'Hall A',
        note: 'seating 14',
      );
      await plan.addEvent(
        name: 'Dentist',
        kind: 'other',
        day: '2026-03-09',
        startMinute: 1080,
        endMinute: 1140,
      );

      final events = await plan.getEvents();
      expect(events.map((e) => e.name), ['Dentist', 'Database exam']);
      final exam = events.last;
      expect(exam.id, examId);
      expect(exam.kind, 'exam');
      expect(exam.day, '2026-03-11');
      expect(exam.startMinute, 540);
      expect(exam.endMinute, 660);
      expect(exam.location, 'Hall A');
      expect(exam.note, 'seating 14');
      expect(exam.createdAt, fixedInstant.millisecondsSinceEpoch);
    });

    test('watchEvents emits the inserted row', () async {
      final seen = <List<PlanEvent>>[];
      final sub = plan.watchEvents().listen(seen.add);
      addTearDown(sub.cancel);

      await plan.addEvent(
        name: 'Viva',
        kind: 'exam',
        day: '2026-03-12',
        startMinute: 600,
        endMinute: 660,
      );
      await pumpEventQueue();
      expect(seen.last.single.name, 'Viva');
    });

    test('updateEvent moves the day, time and kind', () async {
      final id = await plan.addEvent(
        name: 'Database exam',
        kind: 'exam',
        day: '2026-03-11',
        startMinute: 540,
        endMinute: 660,
        location: 'Hall A',
      );

      await plan.updateEvent(
        id,
        day: '2026-03-12',
        startMinute: 600,
        endMinute: 720,
        kind: 'other',
        location: const Value(null),
      );

      final event = (await plan.getEvents()).single;
      expect(event.day, '2026-03-12');
      expect(event.startMinute, 600);
      expect(event.endMinute, 720);
      expect(event.kind, 'other');
      expect(event.location, isNull);
      expect(event.name, 'Database exam');
    });

    test('deleteEvent removes the row', () async {
      final id = await plan.addEvent(
        name: 'Dentist',
        kind: 'other',
        day: '2026-03-09',
        startMinute: 1080,
        endMinute: 1140,
      );
      await plan.deleteEvent(id);
      expect(await plan.getEvents(), isEmpty);
    });

    test('CHECK: end must be after start', () async {
      await expectLater(
        plan.addEvent(
          name: 'Bad',
          kind: 'exam',
          day: '2026-03-11',
          startMinute: 660,
          endMinute: 660,
        ),
        throwsA(isA<SqliteException>()),
      );
    });
  });
}
