import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/time/week_start.dart';

void main() {
  group('weekWeekdays', () {
    test('Mon-start lists Mon..Sun', () {
      expect(weekWeekdays(DateTime.monday), [1, 2, 3, 4, 5, 6, 7]);
    });

    test('Sun-start lists Sun..Sat', () {
      expect(weekWeekdays(DateTime.sunday), [7, 1, 2, 3, 4, 5, 6]);
    });

    test('Sat-start lists Sat..Fri', () {
      expect(weekWeekdays(DateTime.saturday), [6, 7, 1, 2, 3, 4, 5]);
    });
  });

  group('startOfWeek', () {
    // Wednesday 11 Mar 2026.
    final wed = DateTime(2026, 3, 11);

    test('Mon-start: the Monday of the same week', () {
      expect(startOfWeek(wed, DateTime.monday), DateTime(2026, 3, 9));
    });

    test('Sun-start: the Sunday before', () {
      expect(startOfWeek(wed, DateTime.sunday), DateTime(2026, 3, 8));
    });

    test('Sat-start: the Saturday before', () {
      expect(startOfWeek(wed, DateTime.saturday), DateTime(2026, 3, 7));
    });

    test('every weekday lands on a day with the right weekday', () {
      for (var first = 1; first <= 7; first++) {
        for (var day = 1; day <= 28; day++) {
          final d = DateTime(2026, 3, day);
          final start = startOfWeek(d, first);
          expect(start.weekday, first, reason: 'first=$first day=$day');
          expect(start.isAfter(d), isFalse);
          expect(d.difference(start).inDays, lessThan(7));
        }
      }
    });

    test('month boundary: Sunday 1 Mar 2026 with Sun start is itself', () {
      expect(startOfWeek(DateTime(2026, 3, 1), DateTime.sunday),
          DateTime(2026, 3, 1));
      // With Mon start that same Sunday belongs to the week of Mon 23 Feb.
      expect(startOfWeek(DateTime(2026, 3, 1), DateTime.monday),
          DateTime(2026, 2, 23));
    });
  });

  group('startOfWeekKey', () {
    test('Wed 2026-03-11: Mon / Sun / Sat starts', () {
      expect(startOfWeekKey('2026-03-11', DateTime.monday), '2026-03-09');
      expect(startOfWeekKey('2026-03-11', DateTime.sunday), '2026-03-08');
      expect(startOfWeekKey('2026-03-11', DateTime.saturday), '2026-03-07');
    });

    test('year boundary: Thu 1 Jan 2026 with Mon start is Mon 29 Dec 2025', () {
      expect(startOfWeekKey('2026-01-01', DateTime.monday), '2025-12-29');
      expect(startOfWeekKey('2026-01-01', DateTime.sunday), '2025-12-28');
    });

    test('every weekday x every start round-trips through weekRowOf', () {
      // One full Mon..Sun of March 2026.
      for (var first = 1; first <= 7; first++) {
        for (var day = 9; day <= 15; day++) {
          final key = '2026-03-${day.toString().padLeft(2, '0')}';
          final row = weekRowOf(key, first);
          expect(row, inInclusiveRange(0, 6));
          // The start day itself is row 0.
          expect(weekRowOf(startOfWeekKey(key, first), first), 0);
        }
      }
    });
  });

  group('weekRowOf', () {
    test('Sun-start puts Sunday at row 0 and Monday at row 1', () {
      expect(weekRowOf('2026-03-08', DateTime.sunday), 0); // Sunday
      expect(weekRowOf('2026-03-09', DateTime.sunday), 1); // Monday
      expect(weekRowOf('2026-03-14', DateTime.sunday), 6); // Saturday
    });

    test('Mon-start is the classic Mon=0..Sun=6', () {
      expect(weekRowOf('2026-03-09', DateTime.monday), 0);
      expect(weekRowOf('2026-03-15', DateTime.monday), 6);
    });
  });
}
