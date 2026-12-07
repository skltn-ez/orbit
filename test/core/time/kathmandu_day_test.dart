import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/time/kathmandu_day.dart';

void main() {
  group('KathmanduDay.dayKey', () {
    test('UTC 18:14 is still 23:59 NPT — same day', () {
      // 2026-03-10 18:14 UTC + 5:45 = 2026-03-10 23:59 NPT.
      final instant = DateTime.utc(2026, 3, 10, 18, 14);
      expect(KathmanduDay.dayKey(instant), '2026-03-10');
    });

    test('UTC 18:16 crosses NPT midnight — next day', () {
      // 2026-03-10 18:16 UTC + 5:45 = 2026-03-11 00:01 NPT.
      final instant = DateTime.utc(2026, 3, 10, 18, 16);
      expect(KathmanduDay.dayKey(instant), '2026-03-11');
    });

    test('23:59 NPT stays on the same day', () {
      // 2026-06-15 18:14 UTC = 23:59 NPT.
      expect(
        KathmanduDay.dayKey(DateTime.utc(2026, 6, 15, 18, 14)),
        '2026-06-15',
      );
    });

    test('00:01 NPT is the next UTC-day boundary already crossed', () {
      // 2026-06-15 18:16 UTC = 2026-06-16 00:01 NPT.
      expect(
        KathmanduDay.dayKey(DateTime.utc(2026, 6, 15, 18, 16)),
        '2026-06-16',
      );
    });

    test('month rollover at NPT midnight', () {
      // 2026-01-31 18:20 UTC = 2026-02-01 00:05 NPT.
      final instant = DateTime.utc(2026, 1, 31, 18, 20);
      expect(KathmanduDay.dayKey(instant), '2026-02-01');
      expect(KathmanduDay.monthKey(instant), '2026-02');
    });

    test('year rollover at NPT midnight', () {
      // 2026-12-31 18:20 UTC = 2027-01-01 00:05 NPT.
      final instant = DateTime.utc(2026, 12, 31, 18, 20);
      expect(KathmanduDay.dayKey(instant), '2027-01-01');
      expect(KathmanduDay.monthKey(instant), '2027-01');
    });
  });

  group('KathmanduDay.fromDayKey / validation', () {
    test('leap day 2028-02-29 is valid', () {
      final date = KathmanduDay.fromDayKey('2028-02-29');
      expect(date, isNotNull);
      expect(date!.year, 2028);
      expect(date.month, 2);
      expect(date.day, 29);
    });

    test('non-leap 2026-02-29 is rejected', () {
      expect(KathmanduDay.fromDayKey('2026-02-29'), isNull);
      expect(KathmanduDay.isValidDayKey('2026-02-29'), isFalse);
    });

    test('malformed keys are rejected', () {
      for (final bad in ['2026-2-3', '2026/02/03', 'abc', '', '2026-13-01']) {
        expect(KathmanduDay.fromDayKey(bad), isNull, reason: bad);
      }
    });

    test('month keys validate', () {
      expect(KathmanduDay.isValidMonthKey('2026-12'), isTrue);
      expect(KathmanduDay.isValidMonthKey('2026-13'), isFalse);
      expect(KathmanduDay.isValidMonthKey('2026-12-01'), isFalse);
    });
  });

  test('wallClock returns non-UTC Kathmandu fields', () {
    final wall = KathmanduDay.wallClock(DateTime.utc(2026, 3, 10, 18, 16));
    expect(wall.isUtc, isFalse);
    expect(wall.year, 2026);
    expect(wall.month, 3);
    expect(wall.day, 11);
    expect(wall.hour, 0);
    expect(wall.minute, 1);
  });
}
