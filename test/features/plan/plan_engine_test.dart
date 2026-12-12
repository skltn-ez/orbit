import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/features/plan/engine/plan_engine.dart';

/// Fixed week used throughout:
///   Mon 2026-03-09 … Sun 2026-03-15
/// and a week that crosses a month boundary:
///   Mon 2026-03-30 … Sun 2026-04-05
const monday = '2026-03-09';
const tuesday = '2026-03-10';
const wednesday = '2026-03-11';
const friday = '2026-03-13';
const sunday = '2026-03-15';

const maskMon = 1; // 1 << 0
const maskTue = 2; // 1 << 1
const maskWed = 4;
const maskFri = 16;
const maskSun = 64;

PlanItemInfo classItem({
  int id = 1,
  String name = 'DBMS',
  String kind = 'class',
  int weekdayMask = maskSun | maskTue,
  int startMinute = 600, // 10:00
  int endMinute = 690, // 11:30
  String? validFrom,
  String? validUntil,
  int? archivedAtMs,
  String? location = 'Room 204',
}) => PlanItemInfo(
  id: id,
  name: name,
  kind: kind,
  weekdayMask: weekdayMask,
  startMinute: startMinute,
  endMinute: endMinute,
  validFrom: validFrom,
  validUntil: validUntil,
  archivedAtMs: archivedAtMs,
  location: location,
);

PlanItemInfo gym({int id = 2}) => classItem(
  id: id,
  name: 'Gym',
  kind: 'training',
  weekdayMask: maskMon | maskWed | maskFri,
  startMinute: 1095, // 18:15
  endMinute: 1155, // 19:15
  location: null,
);

PlanEventInfo event({
  int id = 10,
  String name = 'Database exam',
  String kind = 'exam',
  String day = wednesday,
  int startMinute = 540, // 09:00
  int endMinute = 660, // 11:00
}) => PlanEventInfo(
  id: id,
  name: name,
  kind: kind,
  day: day,
  startMinute: startMinute,
  endMinute: endMinute,
);

void main() {
  group('occurrencesForDay', () {
    test('empty inputs produce nothing', () {
      expect(occurrencesForDay(const [], const [], monday), isEmpty);
      expect(occurrencesForWeek(const [], const [], monday), isEmpty);
      expect(nextUp(const [], const [], monday, 0), isNull);
      expect(planConflicts(const []), isEmpty);
    });

    test('single weekly item appears only on its weekday', () {
      final items = [classItem(weekdayMask: maskTue)];
      expect(occurrencesForDay(items, const [], tuesday), hasLength(1));
      expect(occurrencesForDay(items, const [], monday), isEmpty);
      expect(occurrencesForDay(items, const [], wednesday), isEmpty);
    });

    test('recurring item on several weekdays', () {
      final items = [
        classItem(weekdayMask: maskSun | maskTue | maskFri),
      ];
      final week = occurrencesForWeek(items, const [], monday);
      expect(week.map((o) => o.day), [tuesday, friday, sunday]);
      expect(week.every((o) => o.name == 'DBMS'), isTrue);
    });

    test('one-off on a recurring day: both, in time order', () {
      final items = [classItem(weekdayMask: maskWed)]; // 10:00-11:30
      final events = [event()]; // 09:00-11:00
      final day = occurrencesForDay(items, events, wednesday);
      expect(day, hasLength(2));
      expect(day.first.name, 'Database exam');
      expect(day.last.name, 'DBMS');
      expect(day.first.source, PlanSource.oneOff);
      expect(day.last.source, PlanSource.weekly);

      // The one-off never repeats next week.
      final nextWeek = occurrencesForDay(items, events, '2026-03-18');
      expect(nextWeek, hasLength(1));
      expect(nextWeek.single.source, PlanSource.weekly);
    });

    test('archived weekly items never produce occurrences', () {
      final items = [classItem(weekdayMask: 127, archivedAtMs: 1770000000000)];
      expect(occurrencesForDay(items, const [], tuesday), isEmpty);
    });

    test('mask 0 (no days) is never active', () {
      final items = [classItem(weekdayMask: 0)];
      expect(occurrencesForWeek(items, const [], monday), isEmpty);
    });
  });

  group('semester boundaries', () {
    final bounded = classItem(
      weekdayMask: 127,
      validFrom: '2026-03-09',
      validUntil: '2026-03-13',
    );

    test('active on the first and last day, inactive around them', () {
      expect(planItemActiveOn(bounded, '2026-03-08'), isFalse);
      expect(planItemActiveOn(bounded, '2026-03-09'), isTrue);
      expect(planItemActiveOn(bounded, '2026-03-11'), isTrue);
      expect(planItemActiveOn(bounded, '2026-03-13'), isTrue);
      expect(planItemActiveOn(bounded, '2026-03-14'), isFalse);
    });

    test('open-ended windows', () {
      final fromOnly = classItem(weekdayMask: 127, validFrom: '2026-03-09');
      expect(planItemActiveOn(fromOnly, '2026-03-08'), isFalse);
      expect(planItemActiveOn(fromOnly, '2030-01-01'), isTrue);

      final untilOnly = classItem(weekdayMask: 127, validUntil: '2026-03-09');
      expect(planItemActiveOn(untilOnly, '2026-03-09'), isTrue);
      expect(planItemActiveOn(untilOnly, '2026-03-10'), isFalse);

      final unbounded = classItem(weekdayMask: 127);
      expect(planItemActiveOn(unbounded, '1990-01-01'), isTrue);
      expect(planItemActiveOn(unbounded, '2099-12-31'), isTrue);
    });

    test('week view hides out-of-semester days', () {
      final items = [
        classItem(weekdayMask: 127, validFrom: '2026-03-11'),
      ];
      final week = occurrencesForWeek(items, const [], monday);
      expect(week.map((o) => o.day), [
        wednesday,
        '2026-03-12',
        friday,
        '2026-03-14',
        sunday,
      ]);
    });

    test('degenerate window (until before from) is never active', () {
      final broken = classItem(
        weekdayMask: 127,
        validFrom: '2026-03-13',
        validUntil: '2026-03-09',
      );
      expect(planItemActiveOn(broken, '2026-03-11'), isFalse);
      expect(occurrencesForWeek([broken], const [], monday), isEmpty);
    });
  });

  group('conflicts', () {
    test('overlapping blocks conflict', () {
      final items = [
        classItem(
          id: 1,
          name: 'Class',
          weekdayMask: maskWed,
          startMinute: 540,
          endMinute: 660,
        ), // 09:00-11:00
        classItem(
          id: 2,
          name: 'Gym',
          kind: 'training',
          weekdayMask: maskWed,
          startMinute: 630,
          endMinute: 690,
        ), // 10:30-11:30
      ];
      final occurrences = occurrencesForDay(items, const [], wednesday);
      final conflicts = planConflicts(occurrences);
      expect(conflicts, hasLength(1));
      expect(conflicts.single.a.name, 'Class');
      expect(conflicts.single.b.name, 'Gym');
    });

    test('touching blocks are not a conflict', () {
      final items = [
        classItem(
          id: 1,
          name: 'First',
          weekdayMask: maskWed,
          startMinute: 600,
          endMinute: 660,
        ), // 10:00-11:00
        classItem(
          id: 2,
          name: 'Second',
          weekdayMask: maskWed,
          startMinute: 660,
          endMinute: 720,
        ), // 11:00-12:00
      ];
      final occurrences = occurrencesForDay(items, const [], wednesday);
      expect(occurrences, hasLength(2));
      expect(planConflicts(occurrences), isEmpty);
    });

    test('full-day strips never conflict', () {
      final events = [
        PlanEventInfo(
          id: 9,
          name: 'Holiday',
          kind: 'other',
          day: wednesday,
          startMinute: 0,
          endMinute: 1440,
        ),
      ];
      final items = [
        classItem(
          id: 1,
          name: 'Class',
          weekdayMask: maskWed,
          startMinute: 540,
          endMinute: 660,
        ),
      ];
      final occurrences = occurrencesForDay(items, events, wednesday);
      expect(occurrences, hasLength(2));
      expect(planConflicts(occurrences), isEmpty);
    });

    test('identical blocks conflict; three mutually overlapping = 3 pairs', () {
      PlanItemInfo block(int id, int start, int end) => classItem(
        id: id,
        name: 'Block $id',
        weekdayMask: maskWed,
        startMinute: start,
        endMinute: end,
      );

      final same = occurrencesForDay(
        [block(1, 600, 660), block(2, 600, 660)],
        const [],
        wednesday,
      );
      expect(planConflicts(same), hasLength(1));

      final triple = occurrencesForDay(
        [block(1, 540, 720), block(2, 600, 780), block(3, 660, 840)],
        const [],
        wednesday,
      );
      expect(planConflicts(triple), hasLength(3));
    });

    test('occurrences on different days never conflict', () {
      final items = [
        classItem(id: 1, name: 'A', weekdayMask: maskMon),
        classItem(id: 2, name: 'B', weekdayMask: maskTue),
      ];
      final week = occurrencesForWeek(items, const [], monday);
      expect(planConflicts(week), isEmpty);
    });
  });

  group('nextUp', () {
    test('daily example: next up on a Wednesday at noon', () {
      final items = [gym()];
      final events = [event()];
      final next = nextUp(items, events, wednesday, 12 * 60);
      expect(next, isNotNull);
      expect(next!.name, 'Gym');
      expect(formatMinutes(next.startMinute), '18:15');
    });

    test('nothing left at 23:59', () {
      final items = [gym()];
      expect(nextUp(items, const [], wednesday, 23 * 60 + 59), isNull);
    });

    test('a block starting exactly now is not "next up"', () {
      final items = [
        classItem(
          id: 1,
          name: 'First',
          weekdayMask: maskWed,
          startMinute: 600,
          endMinute: 660,
        ),
        classItem(
          id: 2,
          name: 'Second',
          weekdayMask: maskWed,
          startMinute: 660,
          endMinute: 720,
        ),
      ];
      final next = nextUp(items, const [], wednesday, 600);
      expect(next?.name, 'Second');
    });

    test('only past blocks today -> null', () {
      final items = [
        classItem(
          weekdayMask: maskWed,
          startMinute: 540,
          endMinute: 600,
        ),
      ];
      expect(nextUp(items, const [], wednesday, 14 * 60), isNull);
    });

    test('empty day -> null even at 00:00', () {
      expect(nextUp(const [], const [], wednesday, 0), isNull);
      // A Wednesday item does not leak into Monday.
      expect(nextUp([gym()], const [], monday, 0)?.name, 'Gym');
      expect(nextUp([gym()], const [], tuesday, 0), isNull);
    });

    test('picks the earliest remaining, not the first in the list', () {
      final items = [
        classItem(
          id: 1,
          name: 'Late',
          weekdayMask: maskWed,
          startMinute: 1140,
          endMinute: 1200,
        ),
        classItem(
          id: 2,
          name: 'Early',
          weekdayMask: maskWed,
          startMinute: 720,
          endMinute: 780,
        ),
      ];
      expect(nextUp(items, const [], wednesday, 0)?.name, 'Early');
      expect(nextUp(items, const [], wednesday, 800)?.name, 'Late');
    });
  });

  group('week view', () {
    test('weekDayKeys is Monday..Sunday', () {
      expect(weekDayKeys(monday), [
        '2026-03-09',
        '2026-03-10',
        '2026-03-11',
        '2026-03-12',
        '2026-03-13',
        '2026-03-14',
        '2026-03-15',
      ]);
      // Any day of the week resolves to the same week.
      expect(weekDayKeys(wednesday), weekDayKeys(monday));
      expect(weekDayKeys(sunday), weekDayKeys(monday));
    });

    test('weekDayKeys follows firstWeekday', () {
      // Wed 2026-03-11: Sun-start week is Mar 8..14, Sat-start Mar 7..13.
      expect(weekDayKeys(wednesday, firstWeekday: DateTime.sunday), [
        '2026-03-08',
        '2026-03-09',
        '2026-03-10',
        '2026-03-11',
        '2026-03-12',
        '2026-03-13',
        '2026-03-14',
      ]);
      expect(weekDayKeys(wednesday, firstWeekday: DateTime.saturday), [
        '2026-03-07',
        '2026-03-08',
        '2026-03-09',
        '2026-03-10',
        '2026-03-11',
        '2026-03-12',
        '2026-03-13',
      ]);
      // Any day inside the week resolves to the same week — but the start
      // weekday itself opens the NEXT week under that start (Mar 15 is a
      // Sunday, so it begins Mar 15..21, not Mar 8..14).
      expect(
        weekDayKeys(friday, firstWeekday: DateTime.sunday),
        weekDayKeys(wednesday, firstWeekday: DateTime.sunday),
      );
      expect(
        weekDayKeys(sunday, firstWeekday: DateTime.sunday).first,
        '2026-03-15',
      );
    });

    test('week spanning a month boundary', () {
      final items = [
        classItem(id: 1, name: 'March class', weekdayMask: maskTue),
        classItem(id: 2, name: 'April class', weekdayMask: maskFri),
      ];
      final week = occurrencesForWeek(items, const [], '2026-03-30');
      final keys = week.map((o) => o.day).toList();
      expect(keys, ['2026-03-31', '2026-04-03']);
      expect(week.first.name, 'March class');
      expect(week.last.name, 'April class');
      expect(weekDayKeys('2026-03-30').first, '2026-03-30');
      expect(weekDayKeys('2026-03-30').last, '2026-04-05');
    });

    test('worked example week: classes, gyms and one exam', () {
      final items = [
        classItem(weekdayMask: maskSun | maskTue),
        gym(),
      ];
      final events = [event()];
      final week = occurrencesForWeek(items, events, monday);
      expect(week.map((o) => o.day), [
        monday,
        tuesday,
        wednesday,
        wednesday,
        friday,
        sunday,
      ]);
      // Same content, checked by day without relying on global order.
      expect(
        week.where((o) => o.day == wednesday).map((o) => o.name),
        ['Database exam', 'Gym'],
      );
      expect(week.where((o) => o.kind == PlanKind.training), hasLength(3));
      expect(week.where((o) => o.kind == PlanKind.exam), hasLength(1));
      expect(planConflicts(week), isEmpty);
    });
  });

  group('formatting and kinds', () {
    test('formatMinutes pads and handles midnight', () {
      expect(formatMinutes(0), '00:00');
      expect(formatMinutes(545), '09:05');
      expect(formatMinutes(1440), '24:00');
    });

    test('minutesOfDayOf', () {
      expect(minutesOfDayOf(9, 5), 545);
      expect(minutesOfDayOf(23, 59), 1439);
    });

    test('kind mapping is total', () {
      expect(planKindFromString('class'), PlanKind.classSession);
      expect(planKindFromString('training'), PlanKind.training);
      expect(planKindFromString('exam'), PlanKind.exam);
      expect(planKindFromString('other'), PlanKind.other);
      expect(planKindFromString('something-new'), PlanKind.other);
    });

    test('occurrence duration is end - start', () {
      final o = occurrencesForDay(
        [classItem(startMinute: 600, endMinute: 690)],
        const [],
        tuesday,
      ).single;
      expect(o.durationMinutes, 90);
    });
  });
}
