import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/features/plan/data/plan_repository.dart';
import 'package:orbit/features/plan/providers/plan_providers.dart';

/// Fixed instant: 2026-03-10 18:16 UTC = 2026-03-11 00:01 NPT (Wednesday).
/// "Now" is 00:01 on Wed 2026-03-11, so minute of day is 1.
void main() {
  final fixedInstant = DateTime.utc(2026, 3, 10, 18, 16);
  const today = '2026-03-11';
  const monday = '2026-03-09';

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

  Future<List<PlanOccurrence>> readDay(String day) async {
    final sub = container.listen(dayPlanProvider(day), (_, _) {});
    addTearDown(sub.close);
    await pumpEventQueue();
    return container.read(dayPlanProvider(day)).value!.occurrences;
  }

  test('today + now-minute come from the injected clock', () {
    expect(container.read(planTodayProvider), today);
    expect(container.read(planNowMinuteProvider), 1);
  });

  test('dayPlanProvider is empty with no data', () async {
    final sub = container.listen(dayPlanProvider(today), (_, _) {});
    addTearDown(sub.close);
    await pumpEventQueue();
    final day = container.read(dayPlanProvider(today)).value!;
    expect(day.day, today);
    expect(day.occurrences, isEmpty);
    expect(day.conflicts, isEmpty);
    expect(day.isOverlapping, isFalse);
  });

  test('dayPlanProvider shows a weekly class only on its weekday', () async {
    await plan.addItem(
      name: 'DBMS',
      kind: 'class',
      weekdayMask: 64, // Sunday only
      startMinute: 600,
      endMinute: 690,
      location: 'Room 204',
    );
    final sub = container.listen(dayPlanProvider('2026-03-15'), (_, _) {});
    addTearDown(sub.close);
    await pumpEventQueue();

    // Sun 2026-03-15 → shown.
    final sunday = container.read(dayPlanProvider('2026-03-15')).value!;
    expect(sunday.occurrences.single.name, 'DBMS');
    expect(sunday.occurrences.single.kind, PlanKind.classSession);

    // Wed 2026-03-11 → not shown (listen first so the family is alive).
    final sub2 = container.listen(dayPlanProvider(today), (_, _) {});
    addTearDown(sub2.close);
    await pumpEventQueue();
    expect(container.read(dayPlanProvider(today)).value!.occurrences, isEmpty);
  });

  test('one-off event + weekly item combine with overlaps flagged', () async {
    await plan.addItem(
      name: 'Gym',
      kind: 'training',
      weekdayMask: 4, // Wednesday
      startMinute: 630,
      endMinute: 690,
    );
    await plan.addEvent(
      name: 'Database exam',
      kind: 'exam',
      day: today,
      startMinute: 540,
      endMinute: 660,
    );

    final sub = container.listen(dayPlanProvider(today), (_, _) {});
    addTearDown(sub.close);
    await pumpEventQueue();
    final day = container.read(dayPlanProvider(today)).value!;

    expect(day.occurrences.map((o) => o.name), ['Database exam', 'Gym']);
    expect(day.conflicts, hasLength(1));
    expect(day.isOverlapping, isTrue);
    expect(day.conflictsOf(day.occurrences.first), isTrue);
    expect(day.conflictsOf(day.occurrences.last), isTrue);
  });

  test('touching blocks produce no conflict', () async {
    await plan.addEvent(
      name: 'A',
      kind: 'class',
      day: today,
      startMinute: 600,
      endMinute: 660,
    );
    await plan.addEvent(
      name: 'B',
      kind: 'class',
      day: today,
      startMinute: 660,
      endMinute: 720,
    );
    final sub = container.listen(dayPlanProvider(today), (_, _) {});
    addTearDown(sub.close);
    await pumpEventQueue();
    final day = container.read(dayPlanProvider(today)).value!;
    expect(day.occurrences, hasLength(2));
    expect(day.conflicts, isEmpty);
  });

  test('archived items stop producing occurrences', () async {
    final id = await plan.addItem(
      name: 'Gym',
      kind: 'training',
      weekdayMask: 4,
      startMinute: 1095,
      endMinute: 1155,
    );
    expect(await readDay(today), hasLength(1));

    await plan.archiveItem(id);
    await pumpEventQueue();
    final sub = container.listen(dayPlanProvider(today), (_, _) {});
    addTearDown(sub.close);
    await pumpEventQueue();
    expect(container.read(dayPlanProvider(today)).value!.occurrences, isEmpty);
  });

  test('semester bounds gate the weekly item', () async {
    await plan.addItem(
      name: 'DBMS',
      kind: 'class',
      weekdayMask: 4, // Wednesday
      startMinute: 600,
      endMinute: 690,
      validFrom: '2026-03-11',
      validUntil: '2026-03-11',
    );
    expect(await readDay(today), hasLength(1));

    for (final day in ['2026-03-04', '2026-03-18']) {
      final sub = container.listen(dayPlanProvider(day), (_, _) {});
      addTearDown(sub.close);
      await pumpEventQueue();
      expect(container.read(dayPlanProvider(day)).value!.occurrences, isEmpty);
    }
  });

  test('weekPlanProvider returns Mon..Sun in day order', () async {
    await plan.addItem(
      name: 'Gym',
      kind: 'training',
      weekdayMask: 5, // Mon + Wed
      startMinute: 1095,
      endMinute: 1155,
    );
    await plan.addEvent(
      name: 'Exam',
      kind: 'exam',
      day: '2026-03-13', // Friday
      startMinute: 540,
      endMinute: 660,
    );

    final sub = container.listen(weekPlanProvider(monday), (_, _) {});
    addTearDown(sub.close);
    await pumpEventQueue();
    final week = container.read(weekPlanProvider(monday)).value!;
    expect(week.map((o) => '${o.day} ${o.name}'), [
      '2026-03-09 Gym',
      '2026-03-11 Gym',
      '2026-03-13 Exam',
    ]);
  });

  test('planNowUpProvider keeps the running block on the card', () async {
    await plan.addItem(
      name: 'Morning',
      kind: 'class',
      weekdayMask: 4,
      startMinute: 0, // 00:00-01:00 — running at the fixed 00:01
      endMinute: 60,
    );
    await plan.addItem(
      name: 'Gym',
      kind: 'training',
      weekdayMask: 4,
      startMinute: 1095,
      endMinute: 1155,
    );
    final sub = container.listen(planNowUpProvider, (_, _) {});
    addTearDown(sub.close);
    await pumpEventQueue();
    final up = container.read(planNowUpProvider).value!;
    expect(up.occurrence.name, 'Morning');
    expect(up.isRunning, isTrue);
  });

  group('currentOrNextUp', () {
    PlanItemInfo item(int id, String name, int start, int end) => PlanItemInfo(
      id: id,
      name: name,
      kind: 'class',
      weekdayMask: 127,
      startMinute: start,
      endMinute: end,
    );

    test('before, during and after a block', () {
      final items = [item(1, 'Math', 600, 660), item(2, 'Gym', 660, 720)];
      const noEvents = <PlanEventInfo>[];

      // 09:59 — before: Math is next, not running.
      final before = currentOrNextUp(items, noEvents, today, 599)!;
      expect(before.occurrence.name, 'Math');
      expect(before.isRunning, isFalse);

      // 10:00 — the block runs from its start minute (half-open).
      final during = currentOrNextUp(items, noEvents, today, 600)!;
      expect(during.occurrence.name, 'Math');
      expect(during.isRunning, isTrue);

      // 10:30 — still running.
      final midway = currentOrNextUp(items, noEvents, today, 630)!;
      expect(midway.occurrence.name, 'Math');
      expect(midway.isRunning, isTrue);

      // 11:00 — Math ended; Gym runs.
      final after = currentOrNextUp(items, noEvents, today, 660)!;
      expect(after.occurrence.name, 'Gym');
      expect(after.isRunning, isTrue);

      // 12:00 — nothing left.
      expect(currentOrNextUp(items, noEvents, today, 720), isNull);
    });

    test('a full-day event is never "next up" or "running"', () {
      const allDay = PlanEventInfo(
        id: 9,
        name: 'Holiday',
        kind: 'other',
        day: '2026-03-11',
        startMinute: 0,
        endMinute: 1440,
      );
      const noItems = <PlanItemInfo>[];
      // Alone: nothing timed left -> null even mid-day.
      expect(currentOrNextUp(noItems, const [allDay], today, 600), isNull);
      // With a timed block it is skipped, running or not.
      final items = [
        PlanItemInfo(
          id: 1,
          name: 'Gym',
          kind: 'training',
          weekdayMask: 127,
          startMinute: 1095,
          endMinute: 1155,
        ),
      ];
      final up = currentOrNextUp(items, const [allDay], today, 600)!;
      expect(up.occurrence.name, 'Gym');
      expect(up.isRunning, isFalse);
    });
  });

  test('planNowUpProvider is null when nothing is left today', () async {
    await plan.addEvent(
      name: 'Early',
      kind: 'class',
      day: today,
      startMinute: 0,
      endMinute: 1, // over by the fixed 00:01 — nothing is left
    );
    final sub = container.listen(planNowUpProvider, (_, _) {});
    addTearDown(sub.close);
    await pumpEventQueue();
    expect(container.read(planNowUpProvider).value, isNull);
  });

  test('upcomingExamsProvider lists exam kinds in the next 30 days', () async {
    await plan.addEvent(
      name: 'Database exam',
      kind: 'exam',
      day: today,
      startMinute: 540,
      endMinute: 660,
    );
    await plan.addEvent(
      name: 'Viva',
      kind: 'exam',
      day: '2026-03-21',
      startMinute: 600,
      endMinute: 660,
    );
    await plan.addItem(
      name: 'Weekly quiz',
      kind: 'exam',
      weekdayMask: 4, // Wednesday
      startMinute: 480,
      endMinute: 540,
    );
    // Not an exam, and one exam beyond the window.
    await plan.addEvent(
      name: 'Lab',
      kind: 'class',
      day: '2026-03-12',
      startMinute: 600,
      endMinute: 660,
    );
    await plan.addEvent(
      name: 'Far exam',
      kind: 'exam',
      day: '2026-04-20',
      startMinute: 600,
      endMinute: 660,
    );
    // An exam in the past.
    await plan.addEvent(
      name: 'Old exam',
      kind: 'exam',
      day: '2026-03-01',
      startMinute: 600,
      endMinute: 660,
    );

    final sub = container.listen(upcomingExamsProvider, (_, _) {});
    addTearDown(sub.close);
    await pumpEventQueue();
    final exams = container.read(upcomingExamsProvider).value!;

    expect(exams.map((e) => '${e.occurrence.name}@${e.daysAhead}'), [
      'Weekly quiz@0',
      'Database exam@0',
      'Weekly quiz@7',
      'Viva@10',
      'Weekly quiz@14',
      'Weekly quiz@21',
      'Weekly quiz@28',
    ]);
  });

  test('raw item + event providers expose the rows', () async {
    final itemsSub = container.listen(planItemsProvider, (_, _) {});
    addTearDown(itemsSub.close);
    final eventsSub = container.listen(planEventsProvider, (_, _) {});
    addTearDown(eventsSub.close);

    await plan.addItem(
      name: 'Gym',
      kind: 'training',
      weekdayMask: 21,
      startMinute: 1095,
      endMinute: 1155,
    );
    await plan.addEvent(
      name: 'Exam',
      kind: 'exam',
      day: today,
      startMinute: 540,
      endMinute: 660,
    );
    await pumpEventQueue();

    expect(container.read(planItemsProvider).value!.single.name, 'Gym');
    expect(container.read(planEventsProvider).value!.single.name, 'Exam');
  });

  group('planNextAheadProvider', () {
    test('running block still shows as running today', () async {
      await plan.addItem(
        name: 'Morning Block',
        kind: 'class',
        weekdayMask: 4, // Wednesday
        startMinute: 0, // 00:00-01:00, running at 00:01
        endMinute: 60,
      );
      final sub = container.listen(planNextAheadProvider, (_, _) {});
      addTearDown(sub.close);
      await pumpEventQueue();
      final ahead = container.read(planNextAheadProvider).value!;
      expect(ahead.occurrence.name, 'Morning Block');
      expect(ahead.isRunning, isTrue);
      expect(ahead.daysAhead, 0);
    });

    test('item today wins over tomorrow', () async {
      await plan.addEvent(
        name: 'Evening Class',
        kind: 'class',
        day: today,
        startMinute: 600,
        endMinute: 660,
      );
      await plan.addEvent(
        name: 'Tomorrow Exam',
        kind: 'exam',
        day: '2026-03-12',
        startMinute: 540,
        endMinute: 600,
      );
      final sub = container.listen(planNextAheadProvider, (_, _) {});
      addTearDown(sub.close);
      await pumpEventQueue();
      final ahead = container.read(planNextAheadProvider).value!;
      expect(ahead.occurrence.name, 'Evening Class');
      expect(ahead.daysAhead, 0);
    });

    test('one-off exam tomorrow shows when nothing left today', () async {
      await plan.addEvent(
        name: 'Tomorrow Exam',
        kind: 'exam',
        day: '2026-03-12',
        startMinute: 540,
        endMinute: 600,
      );
      final sub = container.listen(planNextAheadProvider, (_, _) {});
      addTearDown(sub.close);
      await pumpEventQueue();
      final ahead = container.read(planNextAheadProvider).value!;
      expect(ahead.occurrence.name, 'Tomorrow Exam');
      expect(ahead.daysAhead, 1);
      expect(ahead.isRunning, isFalse);
    });

    test('weekly class in 3 days shows when nothing sooner', () async {
      // Today is Wednesday 2026-03-11. 3 days ahead is Saturday 2026-03-14 (mask 32 = Saturday).
      await plan.addItem(
        name: 'Saturday Workshop',
        kind: 'class',
        weekdayMask: 32,
        startMinute: 600,
        endMinute: 660,
      );
      final sub = container.listen(planNextAheadProvider, (_, _) {});
      addTearDown(sub.close);
      await pumpEventQueue();
      final ahead = container.read(planNextAheadProvider).value!;
      expect(ahead.occurrence.name, 'Saturday Workshop');
      expect(ahead.daysAhead, 3);
    });

    test('item 8 days ahead is not returned', () async {
      // 8 days ahead is Thursday 2026-03-19
      await plan.addEvent(
        name: 'Far Event',
        kind: 'other',
        day: '2026-03-19',
        startMinute: 600,
        endMinute: 660,
      );
      final sub = container.listen(planNextAheadProvider, (_, _) {});
      addTearDown(sub.close);
      await pumpEventQueue();
      expect(container.read(planNextAheadProvider).value, isNull);
    });

    test('nothing in 7 days returns null', () async {
      final sub = container.listen(planNextAheadProvider, (_, _) {});
      addTearDown(sub.close);
      await pumpEventQueue();
      expect(container.read(planNextAheadProvider).value, isNull);
    });

    test('item 7 days ahead is returned', () async {
      // 7 days ahead is Wednesday 2026-03-18
      await plan.addEvent(
        name: 'Next Week Event',
        kind: 'other',
        day: '2026-03-18',
        startMinute: 600,
        endMinute: 660,
      );
      final sub = container.listen(planNextAheadProvider, (_, _) {});
      addTearDown(sub.close);
      await pumpEventQueue();
      final ahead = container.read(planNextAheadProvider).value!;
      expect(ahead.occurrence.name, 'Next Week Event');
      expect(ahead.daysAhead, 7);
    });
  });


  testWidgets('the day view rolls to the new day at midnight', (tester) async {
    // 23:59 NPT on Wed 2026-03-11.
    var now = DateTime.utc(2026, 3, 11, 18, 14);
    final tickContainer = ProviderContainer(
      overrides: [clockProvider.overrideWithValue(() => now)],
    );
    final seen = <String>[];
    final sub = tickContainer.listen(
      planTodayProvider,
      (_, next) => seen.add(next),
      fireImmediately: true,
    );

    await tester.pump();
    expect(seen, ['2026-03-11']);

    // 00:01 NPT, Thursday 12th — the minute tick crosses midnight.
    now = DateTime.utc(2026, 3, 11, 18, 16);
    await tester.pump(const Duration(minutes: 2));
    expect(seen.last, '2026-03-12');

    // Cancel the tick before the test ends: a live timer would fail as
    // "still pending" and must not leak into the next test.
    sub.close();
    tickContainer.dispose();
    await tester.pump();
  });
}
