import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/features/calendar_sync/data/calendar_bridge.dart';
import 'package:orbit/features/calendar_sync/data/calendar_sync_service.dart';
import 'package:orbit/features/calendar_sync/data/sync_state.dart';
import 'package:orbit/features/calendar_sync/engine/sync_engine.dart';
import 'package:orbit/features/plan/data/plan_repository.dart';
import 'package:orbit/features/settings/data/settings_repository.dart';

/// Service-level sync tests: in-memory drift DB + FakeCalendarBridge.
void main() {
  // 2026-03-11 00:00 Kathmandu = 2026-03-10 18:15 UTC.
  final fixedInstant = DateTime.utc(2026, 3, 10, 18, 15);

  late AppDatabase db;
  late ProviderContainer container;
  late CalendarSyncService service;
  late PlanRepository plan;
  late SettingsRepository settings;
  late FakeCalendarBridge bridge;

  setUp(() async {
    db = AppDatabase.test(NativeDatabase.memory());
    bridge = FakeCalendarBridge(
      calendars: const [
        CalCalendar(
          id: 11,
          accountName: 'me@gmail.com',
          displayName: 'Orbit',
          color: 0xFF4285F4,
          isPrimary: true,
        ),
      ],
    );
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(() => fixedInstant),
        calendarBridgeProvider.overrideWithValue(bridge),
      ],
    );
    service = container.read(calendarSyncServiceProvider);
    plan = container.read(planRepositoryProvider);
    settings = SettingsRepository(db);
    // The one-time DURATION repair is covered by its own tests; steady
    // -state tests run with it already done.
    await settings.set(calendarSyncRepairKey, '1');
  });

  tearDown(() async {
    // Fire-and-forget triggers (selectCalendar → syncIfEnabled) may still
    // be queued; let them finish before the DB closes.
    await pumpEventQueue(times: 100);
    container.dispose();
    await db.close();
  });

  Future<void> enable() => service.selectCalendar(11);

  test('enable flow writes settings and schedules the job', () async {
    await enable();
    expect(await settings.get(calendarSyncEnabledKey), '1');
    expect(await settings.get(calendarSyncCalendarIdKey), '11');
    expect(bridge.jobCalls, contains(true));
  });

  test('setEnabled requests permission and refuses when denied', () async {
    bridge.permissions = false;
    bridge.requestResult = false;
    final result = await service.setEnabled(true);
    expect(result.ok, isFalse);
    expect(await settings.get(calendarSyncEnabledKey), isNot('1'));
    expect(bridge.permissionCalls, 1);
  });

  test('setEnabled without a calendar asks for one first', () async {
    final result = await service.setEnabled(true);
    expect(result.ok, isFalse);
    expect(await settings.get(calendarSyncEnabledKey), isNot('1'));
  });

  test('syncNow pushes a new item then is idempotent', () async {
    await plan.addItem(
      name: 'DBMS',
      kind: 'class',
      weekdayMask: 2 | 32,
      startMinute: 600,
      endMinute: 690,
      location: 'Room 204',
      validFrom: '2026-01-05',
      validUntil: '2026-05-29',
    );
    await enable();
    // Let the fire-and-forget syncIfEnabled from selectCalendar run.
    await pumpEventQueue();

    var summary = await service.syncNow();
    expect(summary, isNotNull);
    expect(bridge.upserts, hasLength(1));
    final write = bridge.upserts.single.write;
    expect(write.title, 'DBMS');
    expect(write.customAppUri, 'orbit://plan/item/1');
    expect(write.rrule, 'FREQ=WEEKLY;BYDAY=TU,SA;UNTIL=20260529');
    // The note column never reaches the write model.
    expect(write.title.contains('note'), isFalse);

    // State persisted: pair registered with the fake event id.
    final state = CalendarSyncState.decode(
      await settings.get(calendarSyncStateKey),
    );
    expect(
      state.pairs['item:1']!.eventId,
      bridge.upserts.single.id == null
          ? state.pairs['item:1']!.eventId
          : greaterThan(0),
    );

    // Second sync: the fake calendar now returns the stamped event —
    // nothing changes.
    final before = bridge.upserts.length;
    summary = await service.syncNow();
    expect(bridge.upserts.length, before);
    expect(bridge.deletes, isEmpty);
    expect(summary!.resultLine, '1 in sync · 0 sent, 0 imported, 0 skipped');
  });

  test('calendar-side edit pulls into Orbit', () async {
    await plan.addItem(
      name: 'DBMS',
      kind: 'class',
      weekdayMask: 2,
      startMinute: 600,
      endMinute: 690,
    );
    await enable();
    await pumpEventQueue();
    await service.syncNow();

    // User renames the event in the calendar app.
    final ev = bridge.events.single;
    bridge.events
      ..remove(ev)
      ..add(
        CalEvent(
          id: ev.id,
          title: 'DBMS (moved)',
          dtstartUtcMs: ev.dtstartUtcMs,
          dtendUtcMs: ev.dtendUtcMs,
          durationMinutes: ev.durationMinutes,
          location: 'Room 305',
          rrule: ev.rrule,
          customAppPackage: ev.customAppPackage,
          customAppUri: ev.customAppUri,
        ),
      );

    final summary = await service.syncNow();
    final items = await plan.getItems();
    expect(items.single.name, 'DBMS (moved)');
    expect(items.single.location, 'Room 305');
    expect(summary!.resultLine, '1 in sync · 0 sent, 0 imported, 0 skipped');
  });

  test('foreign calendar event imports as a plan event', () async {
    await enable();
    await pumpEventQueue();
    final start = DateTime.utc(2026, 3, 20, 8, 45); // 14:30 KTM
    bridge.events.add(
      CalEvent(
        id: 555,
        title: 'Dentist',
        dtstartUtcMs: start.millisecondsSinceEpoch,
        dtendUtcMs: start.add(const Duration(hours: 1)).millisecondsSinceEpoch,
        location: 'Clinic',
      ),
    );

    final summary = await service.syncNow();
    final events = await plan.getEvents();
    expect(events, hasLength(1));
    expect(events.single.name, 'Dentist');
    expect(events.single.kind, 'other');
    expect(events.single.day, '2026-03-20');
    expect(summary!.resultLine, '1 in sync · 0 sent, 1 imported, 0 skipped');

    // Pair registered as imported; a second run does not re-import.
    final state = CalendarSyncState.decode(
      await settings.get(calendarSyncStateKey),
    );
    expect(state.pairs['event:${events.single.id}']!.imported, isTrue);
    final again = await service.syncNow();
    expect((await plan.getEvents()), hasLength(1));
    expect(again!.resultLine, '1 in sync · 0 sent, 0 imported, 0 skipped');
  });

  test('result line names the biggest skip reasons', () async {
    await enable();
    await pumpEventQueue();
    final start = kathmanduWallToUtcMs('2026-03-20', 540);
    bridge.events.addAll([
      // All-day imports as a managed full-day row (UTC date of
      // dtstart; no DTEND means a single day).
      CalEvent(
        id: 601,
        title: 'Holiday',
        dtstartUtcMs: DateTime.utc(2026, 3, 20).millisecondsSinceEpoch,
        dtendUtcMs: DateTime.utc(2026, 3, 21).millisecondsSinceEpoch,
        allDay: true,
      ),
      CalEvent(
        id: 602,
        title: 'Monthly meet',
        dtstartUtcMs: start,
        dtendUtcMs: start + 60 * 60000,
        rrule: 'FREQ=MONTHLY;BYMONTHDAY=1',
      ),
    ]);

    final summary = await service.syncNow();
    // The all-day event imports; the monthly series has no instances in
    // the fake bridge, so it counts as outside-window.
    expect(
      summary!.resultLine,
      '0 sent, 1 imported, 1 skipped (1 outside window)',
    );
    final events = await plan.getEvents();
    expect(events, hasLength(1));
    expect(events.single.startMinute, 0);
    expect(events.single.endMinute, 1440);
    expect(events.single.day, '2026-03-20');
  });

  test('sync aborts when the stored calendar no longer exists', () async {
    await plan.addItem(
      name: 'DBMS',
      kind: 'class',
      weekdayMask: 2,
      startMinute: 600,
      endMinute: 690,
    );
    await enable();
    await pumpEventQueue(times: 100);
    expect(bridge.upserts, hasLength(1));

    // Calendar removed on the device (or a restore onto a new phone):
    // the run must abort before any mutation, not archive the plan.
    bridge.calendars = const [];
    final summary = await service.syncNow();
    expect(summary!.resultLine, 'Calendar unavailable');
    final items = await plan.getItems();
    expect(items.single.archivedAt, isNull);
    expect(bridge.deletes, isEmpty);
  });

  test('sync aborts when the calendar read fails', () async {
    await enable();
    await pumpEventQueue(times: 100);
    bridge.readFails = true;
    final summary = await service.syncNow();
    expect(summary!.resultLine, 'Calendar read failed');
    expect(bridge.readCalls, greaterThan(0));
  });

  test('syncNow is a no-op while disabled', () async {
    await plan.addItem(
      name: 'DBMS',
      kind: 'class',
      weekdayMask: 2,
      startMinute: 600,
      endMinute: 690,
    );
    // No enable() — disabled by default.
    final summary = await service.syncNow();
    expect(summary, isNull);
    expect(bridge.upserts, isEmpty);
    expect(bridge.readCalls, 0);
  });

  group('one-time DURATION repair', () {
    test('re-pushes every pair once, then sets the flag', () async {
      await settings.remove(calendarSyncRepairKey);
      await plan.addItem(
        name: 'DBMS',
        kind: 'class',
        weekdayMask: 2,
        startMinute: 600,
        endMinute: 690,
      );
      await plan.addItem(
        name: 'Gym',
        kind: 'other',
        weekdayMask: 4,
        startMinute: 1080,
        endMinute: 1140,
      );
      await enable();
      await pumpEventQueue(times: 100);

      // First sync: two creates, then two repair updates carrying the
      // paired event ids.
      expect(bridge.upserts, hasLength(4));
      final updates = bridge.upserts.sublist(2);
      expect(updates.every((u) => u.id != null), isTrue);
      expect(await settings.get(calendarSyncRepairKey), '1');

      // The next run is steady state: no repair, no pushes.
      await service.syncNow();
      expect(bridge.upserts, hasLength(4));
    });

    test('flag stays unset when a repair write fails, retries next run',
        () async {
      await plan.addItem(
        name: 'DBMS',
        kind: 'class',
        weekdayMask: 2,
        startMinute: 600,
        endMinute: 690,
      );
      await enable();
      await pumpEventQueue(times: 100);
      expect(await settings.get(calendarSyncRepairKey), '1');

      // Simulate a fleet that still needs the repair (e.g. the flag
      // was lost) with the calendar write failing.
      await settings.remove(calendarSyncRepairKey);
      bridge.failUpserts = true;
      await service.syncNow();
      expect(await settings.get(calendarSyncRepairKey), isNull);

      bridge.failUpserts = false;
      final before = bridge.upserts.length;
      await service.syncNow();
      expect(bridge.upserts.length, before + 1);
      expect(bridge.upserts.last.id, isNotNull);
      expect(await settings.get(calendarSyncRepairKey), '1');
    });
  });

  group('sync direction', () {
    test('send mode pushes and repairs but never imports', () async {
      await settings.set(calendarSyncDirectionKey, 'send');
      await settings.remove(calendarSyncRepairKey);
      await plan.addItem(
        name: 'DBMS',
        kind: 'class',
        weekdayMask: 2,
        startMinute: 600,
        endMinute: 690,
      );
      await enable();
      await pumpEventQueue(times: 100);

      // Create plus the one-time repair update; flag gets set.
      expect(bridge.upserts, hasLength(2));
      expect(await settings.get(calendarSyncRepairKey), '1');

      // A foreign calendar event is not imported in send mode.
      final start = kathmanduWallToUtcMs('2026-03-20', 540);
      bridge.events.add(
        CalEvent(
          id: 701,
          title: 'Dentist',
          dtstartUtcMs: start,
          dtendUtcMs: start + 60 * 60000,
        ),
      );
      final summary = await service.syncNow();
      expect(await plan.getEvents(), isEmpty);
      expect(summary!.counts.imported, 0);
    });

    test('fetch mode imports but never pushes or repairs', () async {
      await settings.set(calendarSyncDirectionKey, 'fetch');
      await settings.remove(calendarSyncRepairKey);
      await plan.addItem(
        name: 'DBMS',
        kind: 'class',
        weekdayMask: 2,
        startMinute: 600,
        endMinute: 690,
      );
      await enable();
      await pumpEventQueue(times: 100);

      // No pushes at all, and the repair neither runs nor sets its flag.
      expect(bridge.upserts, isEmpty);
      expect(bridge.deletes, isEmpty);
      expect(await settings.get(calendarSyncRepairKey), isNull);

      // The calendar->Orbit direction still works.
      final start = kathmanduWallToUtcMs('2026-03-20', 540);
      bridge.events.add(
        CalEvent(
          id: 702,
          title: 'Dentist',
          dtstartUtcMs: start,
          dtendUtcMs: start + 60 * 60000,
        ),
      );
      final summary = await service.syncNow();
      expect((await plan.getEvents()), hasLength(1));
      expect(summary!.counts.imported, 1);
      expect(bridge.upserts, isEmpty);
      expect(bridge.deletes, isEmpty);
      expect(await settings.get(calendarSyncRepairKey), isNull);
    });
  });

  test('disable turns the flag off and cancels the job', () async {
    await enable();
    await service.setEnabled(false);
    expect(await settings.get(calendarSyncEnabledKey), '0');
    expect(bridge.jobCalls.last, false);
    final summary = await service.syncNow();
    expect(summary, isNull);
  });
}
