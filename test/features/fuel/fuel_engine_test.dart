import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/time/kathmandu_day.dart';
import 'package:orbit/features/fuel/engine/fuel_engine.dart';

/// Engine tests use plain day keys — no clock needed. Reference "today":
/// Wed 2026-03-11 (Kathmandu). The fixed test instant used elsewhere is
/// 2026-03-10 18:16 UTC = 2026-03-11 00:01 NPT.
void main() {
  const today = '2026-03-11'; // Wednesday

  FoodEntryInfo food(
    String day,
    int kcal, {
    String meal = 'lunch',
    String name = 'Item',
    double? proteinG,
    double? carbsG,
    double? fatG,
  }) => FoodEntryInfo(
    day: day,
    meal: meal,
    name: name,
    kcal: kcal,
    proteinG: proteinG,
    carbsG: carbsG,
    fatG: fatG,
  );

  WeightEntryInfo weigh(String day, int grams) =>
      WeightEntryInfo(day: day, weightGrams: grams);

  group('kcalForDay', () {
    test('sums only that day; remaining can go negative', () {
      final entries = [
        food('2026-03-11', 350, meal: 'breakfast', name: 'Poha'),
        food('2026-03-11', 650, name: 'Dal bhat'),
        food('2026-03-11', 200, meal: 'snack', name: 'Chips'),
        food('2026-03-10', 999, name: 'Yesterday'),
      ];
      final stats = kcalForDay(entries, '2026-03-11', targetKcal: 2000);
      expect(stats.eaten, 1200);
      expect(stats.target, 2000);
      expect(stats.remaining, 800);

      final over = kcalForDay(
        [...entries, food('2026-03-11', 900)],
        '2026-03-11',
        targetKcal: 2000,
      );
      expect(over.eaten, 2100);
      expect(over.remaining, -100);
    });

    test('no target -> remaining null; empty day -> eaten 0', () {
      final stats = kcalForDay(const [], '2026-03-11');
      expect(stats.eaten, 0);
      expect(stats.target, isNull);
      expect(stats.remaining, isNull);

      final noTarget = kcalForDay(
        [food('2026-03-11', 500)],
        '2026-03-11',
      );
      expect(noTarget.remaining, isNull);
    });
  });

  group('averageKcal', () {
    test('only days with entries count; empty days are not zero', () {
      final entries = [
        food('2026-03-09', 1000), // Mon
        food('2026-03-09', 500), // same day -> 1500
        food('2026-03-11', 2000), // Wed; Tue has nothing
      ];
      // Range Mon-Wed: logged days are Mon (1500) and Wed (2000) -> 1750.
      final avg = averageKcal(entries, '2026-03-09', '2026-03-11', today);
      expect(avg, 1750.0);
    });

    test('range with no logged days -> null; future days ignored', () {
      final entries = [food('2026-03-20', 3000)]; // future
      expect(
        averageKcal(entries, '2026-03-09', '2026-03-11', today),
        isNull,
      );
      expect(
        averageKcal(
          [food('2026-03-11', 1000)],
          '2026-03-01',
          '2026-03-31',
          today,
        ),
        1000.0,
      );
    });
  });

  group('onTargetDays', () {
    // target 2000, ±10% => [1800, 2200] inclusive.
    test('boundary: exactly +/-10% counts, outside does not', () {
      final entries = [
        food('2026-03-09', 1800), // exactly -10% -> on target
        food('2026-03-10', 2200), // exactly +10% -> on target
        food('2026-03-11', 2201), // just over -> not
      ];
      expect(
        onTargetDays(entries, 2000, '2026-03-09', '2026-03-11', today),
        2,
      );
    });

    test('multiple entries on one day sum before comparing', () {
      final entries = [
        food('2026-03-10', 1000),
        food('2026-03-10', 1000), // day total 2000 -> on target
        food('2026-03-10', 100), // wait: same day sums to 2100 -> still on
      ];
      // 1000+1000+100 = 2100 -> within +10% -> on target (1 day).
      expect(
        onTargetDays(entries, 2000, '2026-03-09', '2026-03-11', today),
        1,
      );
    });

    test('days after today and days without entries do not count', () {
      final entries = [
        food('2026-03-11', 2000),
        food('2026-03-12', 2000), // future relative to today
      ];
      expect(
        onTargetDays(entries, 2000, '2026-03-09', '2026-03-13', today),
        1,
      );
    });
  });

  group('latestWeight / weightOnOrBefore', () {
    test('latest = max day; onOrBefore respects the cutoff', () {
      final entries = [
        weigh('2026-03-08', 70500),
        weigh('2026-03-11', 70200),
        weigh('2026-03-10', 70300),
      ];
      expect(latestWeight(entries)!.weightGrams, 70200);
      expect(latestWeight(entries)!.day, '2026-03-11');
      expect(
        weightOnOrBefore(entries, '2026-03-10')!.weightGrams,
        70300,
      );
      expect(weightOnOrBefore(entries, '2026-03-07'), isNull);
      expect(latestWeight(const []), isNull);
    });
  });

  group('weightChangeGrams', () {
    test('latest minus nearest weigh-in within +/-3 days of ref', () {
      // today Wed 03-11; ref for 7d ago = Mon 03-04; nearest entry 03-05
      // (dist 1) at 71000; latest 03-11 at 70200 -> -800.
      final entries = [
        weigh('2026-03-05', 71000),
        weigh('2026-03-11', 70200),
      ];
      expect(weightChangeGrams(entries, today, 7), -800);
      // 30d ago ref = 2026-02-09; nothing within +/-3 days -> null.
      expect(weightChangeGrams(entries, today, 30), isNull);
    });

    test('nearest wins; tie goes to earlier day; edge of window ok', () {
      // ref = 03-04 (7d before 03-11). Candidates: 03-01 (dist 3) and
      // 03-07 (dist 3) tie -> earlier (03-01) wins.
      final entries = [
        weigh('2026-03-01', 70000),
        weigh('2026-03-07', 72000),
        weigh('2026-03-11', 71000),
      ];
      expect(weightChangeGrams(entries, today, 7), 1000); // 71000-70000

      // Just outside window: only 02-28 (dist 4 from 03-04) -> null.
      final outside = [
        weigh('2026-02-28', 69000),
        weigh('2026-03-11', 71000),
      ];
      expect(weightChangeGrams(outside, today, 7), isNull);
    });

    test('no weigh-ins at all -> null', () {
      expect(weightChangeGrams(const [], today, 7), isNull);
    });
  });

  group('weightSeries / movingAverageGrams / minMaxGrams', () {
    test('series sorted, range-filtered', () {
      final entries = [
        weigh('2026-03-12', 70100), // out of range
        weigh('2026-03-10', 70300),
        weigh('2026-03-09', 70500),
        weigh('2026-03-01', 71000), // out of range
      ];
      final s = weightSeries(entries, '2026-03-09', '2026-03-11');
      expect(s.map((p) => p.day), ['2026-03-09', '2026-03-10']);
      expect(s.map((p) => p.weightGrams), [70500, 70300]);
    });

    test('moving average: trailing window, shorter at the start', () {
      final s = weightSeries(
        [
          weigh('2026-03-09', 70000),
          weigh('2026-03-10', 70200),
          weigh('2026-03-11', 70400),
        ],
        '2026-03-01',
        '2026-03-31',
      );
      final ma = movingAverageGrams(s, window: 2);
      expect(ma, [70000.0, 70100.0, 70300.0]);
      final ma7 = movingAverageGrams(s);
      expect(ma7, [70000.0, 70100.0, 70200.0]);
    });

    test('minMax over series; empty -> nulls', () {
      final s = weightSeries(
        [weigh('2026-03-09', 70500), weigh('2026-03-11', 70000)],
        '2026-03-01',
        '2026-03-31',
      );
      final mm = minMaxGrams(s);
      expect(mm.minGrams, 70000);
      expect(mm.maxGrams, 70500);
      final empty = minMaxGrams(const []);
      expect(empty.minGrams, isNull);
      expect(empty.maxGrams, isNull);
    });
  });

  group('day-key edge cases', () {
    test('addDays crosses month/year/leap boundaries', () {
      expect(addDays('2026-03-31', 1), '2026-04-01');
      expect(addDays('2026-12-31', 1), '2027-01-01');
      expect(addDays('2024-02-28', 1), '2024-02-29');
      expect(addDays('2026-03-11', -1), '2026-03-10');
    });

    test('Kathmandu day boundary: 18:15Z is still the previous day', () {
      // NPT = UTC+5:45. 2026-03-10 18:15 UTC = 2026-03-11 00:00 NPT.
      // 18:14 UTC = 23:59 NPT on 03-10; 18:16 UTC = 00:01 NPT on 03-11.
      // The engine only sees day keys, so this pins the contract: callers
      // must produce '2026-03-10' vs '2026-03-11' via KathmanduDay.
      final before = KathmanduDay.dayKey(DateTime.utc(2026, 3, 10, 18, 14));
      final after = KathmanduDay.dayKey(DateTime.utc(2026, 3, 10, 18, 16));
      expect(before, '2026-03-10');
      expect(after, '2026-03-11');
    });
  });

  group('weight kg helpers', () {
    test('parseWeightKg: "72.4" -> 72400, comma ok, bounds enforced', () {
      expect(parseWeightKg('72.4'), 72400);
      expect(parseWeightKg('72,4'), 72400);
      expect(parseWeightKg(' 80 '), 80000);
      expect(parseWeightKg('19.9'), isNull);
      expect(parseWeightKg('300.1'), isNull);
      expect(parseWeightKg('abc'), isNull);
      expect(parseWeightKg(''), isNull);
      expect(parseWeightKg('20'), 20000);
      expect(parseWeightKg('300'), 300000);
    });

    test('formatWeightKg: one decimal', () {
      expect(formatWeightKg(72400), '72.4');
      expect(formatWeightKg(70000), '70.0');
      expect(formatWeightKg(70540), '70.5');
    });
  });
}
