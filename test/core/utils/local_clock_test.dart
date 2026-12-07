import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/utils/local_clock.dart';

void main() {
  group('orbitNow / orbitToday (Asia/Kathmandu, UTC+5:45)', () {
    test('converts a UTC instant to KTM wall-clock fields', () {
      // 2026-01-01 18:30 UTC == 2026-01-02 00:15 KTM (next day).
      final instant = DateTime.utc(2026, 1, 1, 18, 30);
      final now = orbitNow(instant);
      expect(now.year, 2026);
      expect(now.month, 1);
      expect(now.day, 2);
      expect(now.hour, 0);
      expect(now.minute, 15);
      expect(now.isUtc, isFalse);
    });

    test('orbitToday returns local midnight of the KTM date', () {
      // 10:00 UTC == 15:45 KTM on the same day.
      final today = orbitToday(DateTime.utc(2026, 6, 15, 10, 0));
      expect(today.year, 2026);
      expect(today.month, 6);
      expect(today.day, 15);
      expect(today.hour, 0);
      expect(today.minute, 0);
      expect(today.second, 0);
    });

    test('orbitDateKey formats YYYY-MM-DD', () {
      expect(
        orbitDateKey(DateTime.utc(2026, 12, 7, 0, 0)),
        '2026-12-07',
      );
    });
  });
}
