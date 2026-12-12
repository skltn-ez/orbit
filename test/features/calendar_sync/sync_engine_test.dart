import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/features/calendar_sync/engine/sync_engine.dart';

/// Fixed "today": Wednesday 2026-03-11 (Kathmandu).
const today = '2026-03-11';

OrbitPlanItem item({
  int id = 1,
  String name = 'DBMS',
  String kind = 'class',
  int weekdayMask = 2 | 32, // Tue + Sat
  int startMinute = 600,
  int endMinute = 690,
  String? location = 'Room 204',
  String? note = 'bring book',
  String? validFrom = '2026-01-05',
  String? validUntil = '2026-05-29',
  bool archived = false,
  String? createdDay = '2026-01-05',
}) => OrbitPlanItem(
  id: id,
  name: name,
  kind: kind,
  weekdayMask: weekdayMask,
  startMinute: startMinute,
  endMinute: endMinute,
  location: location,
  note: note,
  validFrom: validFrom,
  validUntil: validUntil,
  archived: archived,
  createdDay: createdDay,
);

OrbitPlanEvent evt({
  int id = 7,
  String name = 'Exam',
  String kind = 'exam',
  String day = '2026-03-18',
  int startMinute = 540,
  int endMinute = 660,
  String? location = 'Hall A',
  String? note = 'private note',
}) => OrbitPlanEvent(
  id: id,
  name: name,
  kind: kind,
  day: day,
  startMinute: startMinute,
  endMinute: endMinute,
  location: location,
  note: note,
);

/// A calendar event as the native side would return it after Orbit
/// wrote [write] — stamps included.
CalEvent calFromWrite(CalEventWrite w, {required int id, String? uri}) {
  return CalEvent(
    id: id,
    title: w.title,
    dtstartUtcMs: w.dtstartUtcMs,
    dtendUtcMs: w.dtstartUtcMs + w.durationMinutes * 60000,
    durationMinutes: w.durationMinutes,
    allDay: w.allDay,
    location: w.location,
    timeZone: kOrbitCalendarTimeZone,
    rrule: w.rrule,
    customAppPackage: kOrbitCalendarPackage,
    customAppUri: uri ?? w.customAppUri,
  );
}

/// Runs [computeSync] and applies the outcome to a fake calendar +
/// returns everything a second run would see. Fills create ids.
class FakeCal {
  FakeCal([List<CalEvent> seed = const []]) : events = List.of(seed);

  final List<CalEvent> events;
  int nextId = 5000;

  CalEvent? byId(int id) {
    for (final e in events) {
      if (e.id == id) return e;
    }
    return null;
  }

  void remove(int id) => events.removeWhere((e) => e.id == id);
}

/// Applies pushes to [cal]; returns the pairs map with real event ids.
Map<String, SyncPair> applyPushes(
  SyncOutcome outcome,
  FakeCal cal,
  int calendarId,
) {
  final pairs = Map<String, SyncPair>.of(outcome.pairs);
  for (final op in outcome.pushes) {
    switch (op) {
      case PushCreate(:final orbitKey, :final write):
        final id = cal.nextId++;
        cal.events.add(calFromWrite(write, id: id));
        pairs[orbitKey] = pairs[orbitKey]!.copyWith(eventId: id);
      case PushUpdate(:final eventId, :final write):
        cal.remove(eventId);
        cal.events.add(calFromWrite(write, id: eventId));
      case PushDelete(:final eventId):
        cal.remove(eventId);
      case PushReplace(:final orbitKey, :final oldEventId, :final write):
        cal.remove(oldEventId);
        final id = cal.nextId++;
        cal.events.add(calFromWrite(write, id: id));
        pairs[orbitKey] = pairs[orbitKey]!.copyWith(eventId: id);
    }
  }
  return pairs;
}

SyncOutcome run({
  List<OrbitPlanItem> items = const [],
  List<OrbitPlanEvent> events = const [],
  List<CalEvent> calendar = const [],
  List<CalInstance> instances = const [],
  Map<String, SyncPair> pairs = const {},
  Map<String, Map<String, int>> managed = const {},
  Set<String> calDeleted = const {},
  String day = today,
  SyncDirection direction = SyncDirection.both,
}) => computeSync(
  SyncInput(
    items: items,
    events: events,
    calendarEvents: calendar,
    pairs: pairs,
    today: day,
    direction: direction,
    instances: instances,
    managed: managed,
    calDeleted: calDeleted,
  ),
);

void main() {
  group('push (Orbit -> calendar)', () {
    test('unpaired weekly item creates a stamped series event', () {
      final out = run(items: [item()]);
      expect(out.pushes, hasLength(1));
      final push = out.pushes.single as PushCreate;
      expect(push.orbitKey, 'item:1');
      expect(push.write.title, 'DBMS');
      expect(push.write.customAppUri, 'orbit://plan/item/1');
      expect(push.write.rrule, 'FREQ=WEEKLY;BYDAY=TU,SA;UNTIL=20260529');
      // First matching day on/after validFrom 2026-01-05 (a Monday):
      // the mask is Tue+Sat, so anchor = Tue 2026-01-06, 10:00 KTM.
      expect(
        push.write.dtstartUtcMs,
        kathmanduWallToUtcMs('2026-01-06', 600),
      );
      expect(push.write.durationMinutes, 90);
      expect(out.pairs['item:1']!.eventId, -1);
      expect(out.counts.sent, 1);
    });

    test('unpaired one-off creates a single stamped event', () {
      final out = run(events: [evt()]);
      final push = out.pushes.single as PushCreate;
      expect(push.orbitKey, 'event:7');
      expect(push.write.rrule, isNull);
      expect(push.write.customAppUri, 'orbit://plan/event/7');
      expect(
        push.write.dtstartUtcMs,
        kathmanduWallToUtcMs('2026-03-18', 540),
      );
      expect(push.write.durationMinutes, 120);
    });

    test('mask 0 item pushes nothing', () {
      final out = run(items: [item(weekdayMask: 0)]);
      expect(out.pushes, isEmpty);
      expect(out.pairs, isEmpty);
    });

    test('note never appears in any outgoing write', () {
      final out = run(
        items: [item(note: 'SECRET-NOTE-123')],
        events: [evt(note: 'SECRET-NOTE-456')],
      );
      for (final op in out.pushes) {
        final w = switch (op) {
          PushCreate(:final write) => write,
          PushUpdate(:final write) => write,
          PushReplace(:final write) => write,
          PushDelete() => null,
        };
        if (w == null) continue;
        // CalEventWrite has no description/note field at all — the only
        // strings it can carry are title/location/uri/rrule.
        for (final s in [w.title, w.location ?? '', w.customAppUri ?? '']) {
          expect(s.contains('SECRET-NOTE'), isFalse);
        }
      }
      expect(out.pushes, hasLength(2));
    });

    test('name edit pushes an in-place update, not a recreate', () {
      final it = item();
      final cal = calFromWrite(
        writeForItem(it, today)!,
        id: 42,
      );
      final pairs = {
        'item:1': SyncPair(
          orbitKey: 'item:1',
          eventId: 42,
          os: orbitItemSnapshot(
            name: it.name,
            weekdayMask: it.weekdayMask,
            startMinute: it.startMinute,
            endMinute: it.endMinute,
            location: it.location,
            validFrom: it.validFrom,
            validUntil: it.validUntil,
          ),
          cs: calSnapshot(mappingFromItem(it)),
        ),
      };
      final edited = item(name: 'Database Systems');
      final out = run(items: [edited], calendar: [cal], pairs: pairs);
      expect(out.pushes, hasLength(1));
      final push = out.pushes.single as PushUpdate;
      expect(push.eventId, 42);
      expect(push.write.title, 'Database Systems');
      expect(out.counts.sent, 1);
    });

    test('note-only change pushes nothing', () {
      final it = item();
      final cal = calFromWrite(writeForItem(it, today)!, id: 42);
      final pairs = {
        'item:1': SyncPair(
          orbitKey: 'item:1',
          eventId: 42,
          os: orbitItemSnapshot(
            name: it.name,
            weekdayMask: it.weekdayMask,
            startMinute: it.startMinute,
            endMinute: it.endMinute,
            location: it.location,
            validFrom: it.validFrom,
            validUntil: it.validUntil,
          ),
          cs: calSnapshot(mappingFromItem(it)),
        ),
      };
      final out = run(
        items: [item(note: 'changed note only')],
        calendar: [cal],
        pairs: pairs,
      );
      expect(out.pushes, isEmpty);
      expect(out.mutations, isEmpty);
    });

    test('weekday mask change recreates the series', () {
      final it = item();
      final cal = calFromWrite(writeForItem(it, today)!, id: 42);
      final pairs = {
        'item:1': SyncPair(
          orbitKey: 'item:1',
          eventId: 42,
          os: orbitItemSnapshot(
            name: it.name,
            weekdayMask: it.weekdayMask,
            startMinute: it.startMinute,
            endMinute: it.endMinute,
            location: it.location,
            validFrom: it.validFrom,
            validUntil: it.validUntil,
          ),
          cs: calSnapshot(mappingFromItem(it)),
        ),
      };
      final out = run(
        items: [item(weekdayMask: 4 | 16)], // Wed + Fri
        calendar: [cal],
        pairs: pairs,
      );
      expect(out.pushes, hasLength(1));
      final push = out.pushes.single as PushReplace;
      expect(push.oldEventId, 42);
      expect(push.write.rrule, 'FREQ=WEEKLY;BYDAY=WE,FR;UNTIL=20260529');
    });

    test('archived item deletes its event', () {
      final it = item();
      final cal = calFromWrite(writeForItem(it, today)!, id: 42);
      final pairs = {
        'item:1': SyncPair(
          orbitKey: 'item:1',
          eventId: 42,
          os: 'x',
          cs: 'y',
        ),
      };
      final out = run(items: [item(archived: true)], calendar: [cal], pairs: pairs);
      expect(out.pushes.single, isA<PushDelete>());
      expect(out.pairs, isNot(contains('item:1')));
    });
  });

  group('pull (calendar -> Orbit)', () {
    SyncPair syncedPair(OrbitPlanItem it, int eventId) => SyncPair(
      orbitKey: 'item:1',
      eventId: eventId,
      os: orbitItemSnapshot(
        name: it.name,
        weekdayMask: it.weekdayMask,
        startMinute: it.startMinute,
        endMinute: it.endMinute,
        location: it.location,
        validFrom: it.validFrom,
        validUntil: it.validUntil,
      ),
      cs: calSnapshot(mappingFromItem(it)),
    );

    test('calendar-side title/time edit pulls into Orbit', () {
      final it = item();
      final cal = CalEvent(
        id: 42,
        title: 'DBMS moved',
        dtstartUtcMs: kathmanduWallToUtcMs('2026-03-10', 660), // Tue 11:00
        dtendUtcMs: kathmanduWallToUtcMs('2026-03-10', 750), // 12:30
        location: 'Room 305',
        rrule: 'FREQ=WEEKLY;BYDAY=TU,SA;UNTIL=20260529',
      );
      final out = run(
        items: [it],
        calendar: [cal],
        pairs: {'item:1': syncedPair(it, 42)},
      );
      expect(out.pushes, isEmpty);
      expect(out.mutations, hasLength(1));
      final m = out.mutations.single as MutUpdateItem;
      expect(m.id, 1);
      expect(m.name, 'DBMS moved');
      expect(m.startMinute, 660);
      expect(m.endMinute, 750);
      expect(m.location, 'Room 305');
      expect(m.weekdayMask, 2 | 32);
      expect(m.validUntil, '2026-05-29');
    });

    test('calendar event deleted -> weekly item archived', () {
      final it = item();
      final out = run(
        items: [it],
        calendar: const [],
        pairs: {'item:1': syncedPair(it, 42)},
      );
      expect(out.mutations.single, isA<MutArchiveItem>());
      expect(out.counts.removed, 1);
      expect(out.pairs, isNot(contains('item:1')));
    });

    test('calendar event deleted -> one-off row deleted', () {
      final e = evt();
      final cal = calFromWrite(writeForEvent(e), id: 42);
      final out = run(
        events: [e],
        calendar: [cal],
        pairs: {
          'event:7': SyncPair(
            orbitKey: 'event:7',
            eventId: 42,
            os: orbitEventSnapshot(
              name: e.name,
              day: e.day,
              startMinute: e.startMinute,
              endMinute: e.endMinute,
              location: e.location,
            ),
            cs: calSnapshot(mappingFromEvent(e)),
          ),
        },
      );
      expect(out.mutations, isEmpty);
      expect(out.pushes, isEmpty);
      // Sanity: paired and unchanged -> nothing.
      final out2 = run(
        events: [e],
        calendar: const [],
        pairs: {
          'event:7': SyncPair(
            orbitKey: 'event:7',
            eventId: 42,
            os: 'x',
            cs: 'y',
          ),
        },
      );
      expect(out2.mutations.single, isA<MutDeleteEventRow>());
      expect(out2.counts.removed, 1);
    });

    test('both sides changed -> conflict, Orbit wins', () {
      final it = item();
      // Calendar side moved: renamed + new location, same times/days.
      final cal = CalEvent(
        id: 42,
        title: 'Renamed in calendar',
        dtstartUtcMs: kathmanduWallToUtcMs('2026-01-06', 600),
        dtendUtcMs: kathmanduWallToUtcMs('2026-01-06', 690),
        location: 'Room 999',
        rrule: 'FREQ=WEEKLY;BYDAY=TU,SA;UNTIL=20260529',
      );
      final edited = item(name: 'Renamed in Orbit');
      final out = run(
        items: [edited],
        calendar: [cal],
        pairs: {'item:1': syncedPair(it, 42)},
      );
      expect(out.counts.conflicts, 1);
      expect(out.mutations, isEmpty);
      expect(out.pushes.single, isA<PushUpdate>());
      expect((out.pushes.single as PushUpdate).write.title, 'Renamed in Orbit');
    });
  });

  group('import (calendar -> Orbit, unstamped)', () {
    CalEvent foreign({
      int id = 100,
      String title = 'Dentist',
      String? rrule,
      bool allDay = false,
      String? recurrenceId,
    }) {
      final start = kathmanduWallToUtcMs('2026-03-20', 540);
      return CalEvent(
        id: id,
        title: title,
        dtstartUtcMs: start,
        dtendUtcMs: start + 60 * 60000,
        allDay: allDay,
        location: 'Clinic',
        rrule: rrule,
        recurrenceId: recurrenceId,
      );
    }

    test('single timed event imports as a one-off', () {
      final out = run(calendar: [foreign()]);
      expect(out.mutations, hasLength(1));
      final m = out.mutations.single as MutCreateEventRow;
      expect(m.name, 'Dentist');
      expect(m.day, '2026-03-20');
      expect(m.startMinute, 540);
      expect(m.endMinute, 600);
      expect(m.location, 'Clinic');
      expect(m.calendarEventId, 100);
      expect(out.counts.imported, 1);
    });

    test('simple weekly RRULE imports as a weekly item', () {
      final out = run(
        calendar: [
          foreign(
            id: 101,
            title: 'Yoga',
            rrule: 'FREQ=WEEKLY;BYDAY=MO,WE;UNTIL=20260630',
          ),
        ],
      );
      final m = out.mutations.single as MutCreateItem;
      expect(m.name, 'Yoga');
      expect(m.weekdayMask, 1 | 4);
      expect(m.validUntil, '2026-06-30');
      expect(m.startMinute, 540);
      expect(m.endMinute, 600);
      expect(out.counts.imported, 1);
    });

    test('COUNT rrule resolves validUntil', () {
      // DTSTART Fri 2026-03-20, BYDAY=FR, COUNT=3 -> 3rd Fri = 2026-04-03.
      final out = run(
        calendar: [
          foreign(
            id: 102,
            title: 'Call mom',
            rrule: 'FREQ=WEEKLY;BYDAY=FR;COUNT=3',
          ),
        ],
      );
      final m = out.mutations.single as MutCreateItem;
      expect(m.weekdayMask, 16);
      expect(m.validUntil, '2026-04-03');
    });

    test('complex recurrence expands through instances, not a weekly item',
        () {
      // No instances in the window -> counted as outside-window skips,
      // never imported as plan_items.
      final out = run(
        calendar: [
          foreign(
            id: 103,
            title: 'Complex',
            rrule: 'FREQ=MONTHLY;BYDAY=1FR',
          ),
          foreign(id: 104, title: 'Biweekly', rrule: 'FREQ=WEEKLY;INTERVAL=2;BYDAY=MO'),
        ],
      );
      expect(out.mutations, isEmpty);
      expect(out.counts.skipped, 2);
      expect(out.counts.skipReasons, {kSkipWindow: 2});
    });

    test('all-day events import as managed rows; exceptions stay skipped',
        () {
      final out = run(
        calendar: [
          CalEvent(
            id: 105,
            title: 'Holiday',
            dtstartUtcMs: DateTime.utc(2026, 3, 20).millisecondsSinceEpoch,
            dtendUtcMs: DateTime.utc(2026, 3, 22).millisecondsSinceEpoch,
            allDay: true,
          ),
          foreign(id: 106, title: 'Moved once', recurrenceId: '20260320T054000Z'),
        ],
      );
      expect(out.mutations, hasLength(2));
      expect(out.mutations.every((m) => m is MutCreateManagedEvent), isTrue);
      expect(out.counts.imported, 2);
      expect(out.counts.skipped, 1);
      expect(out.counts.skipReasons, {kSkipOccurrence: 1});
    });

    test('ended series outside the window is skipped', () {
      final out = run(
        calendar: [
          foreign(
            id: 107,
            title: 'Old class',
            rrule: 'FREQ=WEEKLY;BYDAY=MO;UNTIL=20260101',
          ),
        ],
      );
      expect(out.mutations, isEmpty);
      expect(out.counts.skipped, 1);
    });
  });

  group('skip reasons', () {
    CalEvent skipped({
      required int id,
      bool allDay = false,
      String? rrule,
      bool hasExdate = false,
      String? recurrenceId,
      int? dtendOffsetMs = 60 * 60000,
      bool hasEnd = true,
      String day = '2026-03-20',
      int startMinute = 540,
    }) {
      final start = kathmanduWallToUtcMs(day, startMinute);
      return CalEvent(
        id: id,
        title: 'Skip me',
        dtstartUtcMs: start,
        dtendUtcMs: hasEnd ? start + dtendOffsetMs! : null,
        allDay: allDay,
        rrule: rrule,
        hasExdate: hasExdate,
        recurrenceId: recurrenceId,
      );
    }

    test('each unmappable shape lands in its bucket', () {
      final out = run(
        calendar: [
          // All-day now imports (managed rows) — covered elsewhere.
          skipped(id: 2, recurrenceId: '20260320T054000Z'),
          // Recurring shapes the engine cannot hold expand via
          // Instances; with none in the window they count as 'window'.
          skipped(id: 3, rrule: 'FREQ=MONTHLY;BYMONTHDAY=1'),
          skipped(id: 4, rrule: 'FREQ=WEEKLY;BYDAY=MO', hasExdate: true),
          // 23:00 -> 01:00 next day crosses midnight.
          skipped(id: 5, startMinute: 1380, dtendOffsetMs: 2 * 3600 * 1000),
          // No end at all.
          skipped(id: 6, hasEnd: false),
          // Single event far outside the import window.
          skipped(id: 7, day: '2030-01-01'),
          // Ended weekly series outside the window.
          skipped(
            id: 8,
            rrule: 'FREQ=WEEKLY;BYDAY=MO;UNTIL=20260101',
            day: '2025-12-01',
          ),
        ],
      );
      expect(out.counts.skipped, 7);
      expect(out.counts.skipReasons, {
        kSkipOccurrence: 1,
        kSkipMidnight: 1,
        kSkipUnmappable: 1,
        kSkipWindow: 4,
      });
      expect(out.mutations, isEmpty);
    });

    test('a clean import leaves skipReasons empty', () {
      final out = run(
        calendar: [
          CalEvent(
            id: 9,
            title: 'Dentist',
            dtstartUtcMs: kathmanduWallToUtcMs('2026-03-20', 540),
            dtendUtcMs: kathmanduWallToUtcMs('2026-03-20', 600),
          ),
        ],
      );
      expect(out.counts.skipped, 0);
      expect(out.counts.skipReasons, isEmpty);
    });
  });

  group('direction', () {
    /// Pair + stamped calendar event for [it], synced snapshots.
    (SyncPair, CalEvent) syncedPairAndCal(OrbitPlanItem it, int eventId) {
      final cal = calFromWrite(writeForItem(it, today)!, id: eventId);
      return (
        SyncPair(
          orbitKey: it.orbitKey,
          eventId: eventId,
          os: orbitItemSnapshot(
            name: it.name,
            weekdayMask: it.weekdayMask,
            startMinute: it.startMinute,
            endMinute: it.endMinute,
            location: it.location,
            validFrom: it.validFrom,
            validUntil: it.validUntil,
          ),
          cs: calSnapshot(mappingFromItem(it)),
        ),
        cal,
      );
    }

    CalEvent renamed(CalEvent cal, String title) => CalEvent(
      id: cal.id,
      title: title,
      dtstartUtcMs: cal.dtstartUtcMs,
      dtendUtcMs: cal.dtendUtcMs,
      durationMinutes: cal.durationMinutes,
      location: cal.location,
      rrule: cal.rrule,
      customAppPackage: cal.customAppPackage,
      customAppUri: cal.customAppUri,
    );

    test('send pushes Orbit->calendar and never imports or pulls', () {
      final solo = item(id: 1);
      final quiet = item(id: 2, name: 'Quiet');
      final gone = item(id: 3, name: 'Gone');
      final old6 = item(id: 6, name: 'Orbit v1');
      final new6 = item(id: 6, name: 'Orbit v2');

      final (pair2, cal2) = syncedPairAndCal(quiet, 77);
      final (pair6, cal6) = syncedPairAndCal(old6, 66);
      final pair3 = SyncPair(
        orbitKey: 'item:3',
        eventId: 88,
        os: 'x',
        cs: 'y',
      );
      final orphan = CalEvent(
        id: 400,
        title: 'Orphan',
        dtstartUtcMs: kathmanduWallToUtcMs('2026-03-20', 540),
        dtendUtcMs: kathmanduWallToUtcMs('2026-03-20', 600),
        customAppPackage: kOrbitCalendarPackage,
        customAppUri: 'orbit://plan/item/99',
      );
      final foreign = CalEvent(
        id: 300,
        title: 'Dentist',
        dtstartUtcMs: kathmanduWallToUtcMs('2026-03-20', 540),
        dtendUtcMs: kathmanduWallToUtcMs('2026-03-20', 600),
      );

      final out = run(
        items: [solo, quiet, gone, new6],
        events: [evt(id: 7)],
        calendar: [
          renamed(cal2, 'Renamed in calendar'),
          cal6,
          orphan,
          foreign,
        ],
        pairs: {'item:2': pair2, 'item:3': pair3, 'item:6': pair6},
        direction: SyncDirection.send,
      );

      // The forbidden side is completely silent.
      expect(out.mutations, isEmpty);
      expect(out.counts.imported, 0);
      expect(out.counts.skipped, 0);

      expect(out.pushes, hasLength(5));
      expect(out.counts.sent, 5);
      expect(
        out.pushes.whereType<PushCreate>().map((p) => p.orbitKey),
        containsAll(['item:1', 'item:3', 'event:7']),
      );
      expect(
        (out.pushes.whereType<PushUpdate>().single).orbitKey,
        'item:6',
      );
      expect(out.pushes.whereType<PushDelete>().single.eventId, 400);
      // The calendar-deleted pair was recreated, not archived.
      expect(out.pairs['item:3'], isNotNull);
    });

    test('fetch pulls calendar->Orbit and never pushes', () {
      final solo = item(id: 1);
      final mine = item(id: 2, name: 'Mine');
      final fromCal = item(id: 3, name: 'FromCal');
      final owned = item(id: 4, name: 'Owned');
      final imp = evt(id: 9, name: 'Imp');
      final soloEvt = evt(id: 7, name: 'SoloEvt');

      final (pair2, cal2) = syncedPairAndCal(mine, 77);
      // Imported pairs: event deleted in calendar -> Orbit row archived;
      // Orbit-owned pair with deleted event -> row untouched.
      final pair3 = SyncPair(
        orbitKey: 'item:3',
        eventId: 88,
        os: 'x',
        cs: 'y',
        imported: true,
      );
      final pair4 = SyncPair(
        orbitKey: 'item:4',
        eventId: 99,
        os: 'x',
        cs: 'y',
      );
      final impCal = CalEvent(
        id: 100,
        title: 'Imp (moved)',
        dtstartUtcMs: kathmanduWallToUtcMs('2026-03-20', 540),
        dtendUtcMs: kathmanduWallToUtcMs('2026-03-20', 660),
      );
      final impPair = SyncPair(
        orbitKey: 'event:9',
        eventId: 100,
        os: orbitEventSnapshot(
          name: 'Imp',
          day: '2026-03-18',
          startMinute: 540,
          endMinute: 660,
          location: 'Hall A',
        ),
        cs: calSnapshot(mappingFromEvent(imp)),
        imported: true,
      );
      final foreign = CalEvent(
        id: 300,
        title: 'Dentist',
        dtstartUtcMs: kathmanduWallToUtcMs('2026-03-20', 540),
        dtendUtcMs: kathmanduWallToUtcMs('2026-03-20', 600),
      );

      final out = run(
        items: [solo, mine, fromCal, owned],
        events: [imp, soloEvt],
        calendar: [renamed(cal2, 'Renamed in calendar'), impCal, foreign],
        pairs: {
          'item:2': pair2,
          'item:3': pair3,
          'item:4': pair4,
          'event:9': impPair,
        },
        direction: SyncDirection.fetch,
      );

      // Fetch never emits a push op.
      expect(out.pushes, isEmpty);
      expect(out.counts.sent, 0);

      // Allowed side still works: import, pull, archive of imported row.
      expect(out.mutations, hasLength(3));
      expect(
        out.mutations.whereType<MutCreateEventRow>().single.calendarEventId,
        300,
      );
      final pull = out.mutations.whereType<MutUpdateEventRow>().single;
      expect(pull.id, 9);
      expect(pull.name, 'Imp (moved)');
      expect(out.mutations.whereType<MutArchiveItem>().single.id, 3);
      expect(out.counts.imported, 1);
      expect(out.counts.removed, 1);

      // Orbit-owned rows are frozen: unpaired rows stay unpaired, the
      // stamped pair keeps its old snapshots, the dead pair is dropped
      // without touching the Orbit row.
      expect(out.pairs, isNot(contains('item:1')));
      expect(out.pairs, isNot(contains('event:7')));
      expect(out.pairs['item:2']!.os, pair2.os);
      expect(out.pairs, isNot(contains('item:3')));
      expect(out.pairs, isNot(contains('item:4')));
    });
  });

  group('managed calendar-owned rows', () {
    /// All-day event covering [days] UTC dates from 2026-03-20.
    CalEvent allDayCal({
      int id = 200,
      String title = 'Holiday',
      int startDayOffset = 0,
      int dayCount = 1,
      String? location = 'Home',
    }) {
      final start = DateTime.utc(2026, 3, 20 + startDayOffset);
      final end = DateTime.utc(2026, 3, 20 + startDayOffset + dayCount);
      return CalEvent(
        id: id,
        title: title,
        dtstartUtcMs: start.millisecondsSinceEpoch,
        dtendUtcMs: end.millisecondsSinceEpoch,
        allDay: true,
        location: location,
      );
    }

    /// The Orbit rows + managed state a previous sync would have left
    /// for [days] covered days of [calId].
    (List<OrbitPlanEvent>, Map<String, Map<String, int>>) managedRows({
      required int calId,
      required List<String> days,
      int firstId = 50,
      String name = 'Holiday',
      String? location = 'Home',
    }) {
      final events = <OrbitPlanEvent>[];
      final occs = <String, int>{};
      for (var i = 0; i < days.length; i++) {
        final id = firstId + i;
        events.add(
          evt(
            id: id,
            name: name,
            day: days[i],
            startMinute: 0,
            endMinute: 1440,
            location: location,
          ),
        );
        occs[days[i]] = id;
      }
      return (events, {'a:$calId': occs});
    }

    test('multi-day all-day maps to one full-day row per UTC day', () {
      final out = run(calendar: [allDayCal(dayCount: 3)]);
      expect(out.mutations, hasLength(3));
      final creates = out.mutations.cast<MutCreateManagedEvent>().toList();
      expect(
        creates.map((m) => m.day),
        ['2026-03-20', '2026-03-21', '2026-03-22'],
      );
      for (final m in creates) {
        expect(m.seriesKey, 'a:200');
        expect(m.startMinute, 0);
        expect(m.endMinute, 1440);
        expect(m.name, 'Holiday');
        expect(m.location, 'Home');
      }
      expect(out.counts.imported, 3);
      expect(out.pushes, isEmpty);
    });

    test('a shrunk all-day event removes the days it no longer covers',
        () {
      final (events, managed) = managedRows(
        calId: 200,
        days: ['2026-03-20', '2026-03-21', '2026-03-22'],
      );
      // Same event now covers only two days.
      final out = run(
        events: events,
        calendar: [allDayCal(dayCount: 2)],
        managed: managed,
      );
      expect(out.mutations, hasLength(1));
      final del = out.mutations.single as MutDeleteEventRow;
      expect(del.id, 52); // 2026-03-22
      expect(out.counts.removed, 1);
      expect(out.managed['a:200']!.keys, ['2026-03-20', '2026-03-21']);
    });

    test('an Orbit delete of one day is remembered, not re-imported', () {
      final (events, managed) = managedRows(
        calId: 200,
        days: ['2026-03-20', '2026-03-21'],
      );
      // The user deleted the 03-21 row in Orbit: it is gone from events.
      final out = run(
        events: [events.first],
        calendar: [allDayCal(dayCount: 2)],
        managed: managed,
      );
      expect(out.mutations, isEmpty);
      expect(out.counts.imported, 0);
      expect(out.calDeleted, {'a:200|2026-03-21'});
      expect(out.managed['a:200']!.keys, ['2026-03-20']);

      // Next run: still not re-imported.
      final again = run(
        events: [events.first],
        calendar: [allDayCal(dayCount: 2)],
        managed: out.managed,
        calDeleted: out.calDeleted,
      );
      expect(again.mutations, isEmpty);
      expect(again.counts.imported, 0);
    });

    test('title and location edits update every owned row', () {
      final (events, managed) = managedRows(
        calId: 200,
        days: ['2026-03-20', '2026-03-21'],
      );
      final out = run(
        events: events,
        calendar: [allDayCal(dayCount: 2, title: 'Holiday (moved)', location: null)],
        managed: managed,
      );
      expect(out.mutations, hasLength(2));
      final updates = out.mutations.cast<MutUpdateEventRow>().toList();
      expect(updates.map((m) => m.id), [50, 51]);
      for (final m in updates) {
        expect(m.name, 'Holiday (moved)');
        expect(m.clearLocation, isTrue);
      }
    });

    test('the calendar event going away removes all its rows', () {
      final (events, managed) = managedRows(
        calId: 200,
        days: ['2026-03-20', '2026-03-21'],
      );
      final out = run(events: events, calendar: const [], managed: managed);
      expect(out.mutations, hasLength(2));
      expect(
        out.mutations.every((m) => m is MutDeleteEventRow),
        isTrue,
      );
      expect(out.counts.removed, 2);
      expect(out.managed, isEmpty);
      expect(out.calDeleted, isEmpty);
    });

    test('managed rows are never pushed back to the calendar', () {
      final (events, managed) = managedRows(
        calId: 200,
        days: ['2026-03-20'],
      );
      // An Orbit-side edit is overwritten, not pushed: the row's name
      // differs from the calendar title, so a pull mutation restores it.
      final edited = [
        evt(
          id: 50,
          name: 'Renamed in Orbit',
          day: '2026-03-20',
          startMinute: 0,
          endMinute: 1440,
        ),
      ];
      final out = run(
        events: edited,
        calendar: [allDayCal()],
        managed: managed,
      );
      expect(out.pushes, isEmpty);
      expect(out.mutations.single, isA<MutUpdateEventRow>());
      expect((out.mutations.single as MutUpdateEventRow).name, 'Holiday');
    });

    test('instances expand a monthly series into timed one-off rows', () {
      final begin1 = DateTime.utc(2026, 3, 20, 10, 30);
      final begin2 = DateTime.utc(2026, 4, 20, 10, 30);
      final cal = CalEvent(
        id: 300,
        title: 'Rent',
        dtstartUtcMs: begin1.millisecondsSinceEpoch,
        dtendUtcMs: begin1.add(const Duration(minutes: 15)).millisecondsSinceEpoch,
        durationMinutes: 15,
        rrule: 'FREQ=MONTHLY;INTERVAL=2;WKST=MO',
      );
      final out = run(
        calendar: [cal],
        instances: [
          CalInstance(
            eventId: 300,
            beginUtcMs: begin1.millisecondsSinceEpoch,
            endUtcMs: begin1.add(const Duration(minutes: 15)).millisecondsSinceEpoch,
            title: 'Rent',
          ),
          CalInstance(
            eventId: 300,
            beginUtcMs: begin2.millisecondsSinceEpoch,
            endUtcMs: begin2.add(const Duration(minutes: 15)).millisecondsSinceEpoch,
            title: 'Rent',
          ),
        ],
      );
      expect(out.mutations, hasLength(2));
      final creates = out.mutations.cast<MutCreateManagedEvent>().toList();
      expect(creates.first.seriesKey, 'i:300@${begin1.millisecondsSinceEpoch}');
      expect(creates.first.day, '2026-03-20'); // 10:30 UTC = 16:15 KTM
      expect(creates.first.startMinute, 16 * 60 + 15);
      expect(creates.first.endMinute, 16 * 60 + 30);
      expect(creates.last.day, '2026-04-20');
      expect(out.counts.imported, 2);
    });

    test('a gone series removes all of its occurrences', () {
      final begin = DateTime.utc(2026, 3, 20, 10, 30).millisecondsSinceEpoch;
      final (events, managed) = (
        [
          evt(
            id: 60,
            name: 'Rent',
            day: '2026-03-20',
            startMinute: 975,
            endMinute: 990,
          ),
        ],
        {
          'i:300@$begin': {'$begin': 60},
        },
      );
      // The series event is gone from the calendar read entirely.
      final out = run(events: events, calendar: const [], managed: managed);
      expect(out.mutations.single, isA<MutDeleteEventRow>());
      expect((out.mutations.single as MutDeleteEventRow).id, 60);
      expect(out.managed, isEmpty);
    });

    test('send mode leaves managed rows and state alone', () {
      final (events, managed) = managedRows(
        calId: 200,
        days: ['2026-03-20'],
      );
      final out = run(
        events: events,
        calendar: [allDayCal(dayCount: 2)], // grew a day
        managed: managed,
        direction: SyncDirection.send,
      );
      expect(out.mutations, isEmpty);
      expect(out.pushes, isEmpty);
      expect(out.managed, managed);
      expect(out.counts.imported, 0);
    });
  });

  group('idempotency and re-match', () {
    test('second run after a full sync emits nothing', () {
      final cal = FakeCal();
      final it = item();
      final e = evt();

      final first = run(items: [it], events: [e]);
      final pairs = applyPushes(first, cal, 1);
      expect(first.pushes, hasLength(2));

      // Simulate the stored state a real sync would persist.
      final second = run(
        items: [it],
        events: [e],
        calendar: cal.events,
        pairs: pairs,
      );
      expect(second.pushes, isEmpty);
      expect(second.mutations, isEmpty);
      expect(second.counts.sent, 0);
      expect(second.counts.imported, 0);
      expect(second.counts.skipped, 0);
    });

    test('restore re-matches by CUSTOM_APP_URI without duplicates', () {
      // State lost (fresh install/restore): no pairs, but the calendar
      // events still carry Orbit's stamps.
      final it = item();
      final calEvent = calFromWrite(writeForItem(it, today)!, id: 42);
      final out = run(items: [it], calendar: [calEvent], pairs: {});
      expect(out.pushes, isEmpty);
      expect(out.mutations, isEmpty);
      expect(out.pairs['item:1']!.eventId, 42);
    });

    test('imported pair: untouched import is not re-written', () {
      // First sync imports a foreign event.
      final foreign = CalEvent(
        id: 100,
        title: 'Dentist',
        dtstartUtcMs: kathmanduWallToUtcMs('2026-03-20', 540),
        dtendUtcMs: kathmanduWallToUtcMs('2026-03-20', 600),
        location: 'Clinic',
      );
      final first = run(calendar: [foreign]);
      final m = first.mutations.single as MutCreateEventRow;
      // The service registers the pair after insert; emulate it.
      final pairs = {
        'event:9': SyncPair(
          orbitKey: 'event:9',
          eventId: 100,
          os: m.importOs,
          cs: m.importCs,
          imported: true,
        ),
      };
      final importedEvent = OrbitPlanEvent(
        id: 9,
        name: m.name,
        kind: 'other',
        day: m.day,
        startMinute: m.startMinute,
        endMinute: m.endMinute,
        location: m.location,
      );
      final second = run(
        events: [importedEvent],
        calendar: [foreign],
        pairs: pairs,
      );
      expect(second.pushes, isEmpty);
      expect(second.mutations, isEmpty);
      expect(second.counts.imported, 0);
    });

    test('user edit of an imported row pushes and stamps the event', () {
      final foreign = CalEvent(
        id: 100,
        title: 'Dentist',
        dtstartUtcMs: kathmanduWallToUtcMs('2026-03-20', 540),
        dtendUtcMs: kathmanduWallToUtcMs('2026-03-20', 600),
        location: 'Clinic',
      );
      final importedEvent = OrbitPlanEvent(
        id: 9,
        name: 'Dentist',
        kind: 'other',
        day: '2026-03-20',
        startMinute: 540,
        endMinute: 600,
        location: 'Clinic',
      );
      final pairs = {
        'event:9': SyncPair(
          orbitKey: 'event:9',
          eventId: 100,
          os: orbitEventSnapshot(
            name: 'Dentist',
            day: '2026-03-20',
            startMinute: 540,
            endMinute: 600,
            location: 'Clinic',
          ),
          cs: calSnapshot(mappingFromEvent(importedEvent)),
          imported: true,
        ),
      };
      final edited = OrbitPlanEvent(
        id: 9,
        name: 'Dentist (moved)',
        kind: 'other',
        day: '2026-03-20',
        startMinute: 600,
        endMinute: 660,
        location: 'Clinic',
      );
      final out = run(events: [edited], calendar: [foreign], pairs: pairs);
      expect(out.pushes, hasLength(1));
      final push = out.pushes.single as PushUpdate;
      expect(push.eventId, 100);
      expect(push.write.customAppUri, 'orbit://plan/event/9');
      expect(push.write.title, 'Dentist (moved)');
    });
  });
}
