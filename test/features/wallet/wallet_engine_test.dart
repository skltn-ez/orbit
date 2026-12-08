import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/time/kathmandu_day.dart';
import 'package:orbit/features/wallet/engine/wallet_engine.dart';

TransactionInfo tx(
  String day,
  int paisa,
  String kind, {
  int categoryId = 1,
  String? note,
}) => TransactionInfo(
  day: day,
  amountPaisa: paisa,
  kind: kind,
  categoryId: categoryId,
  note: note,
);

void main() {
  group('month helpers', () {
    test('addMonths handles year rollover both ways', () {
      expect(addMonths('2026-03', -1), '2026-02');
      expect(addMonths('2026-01', -1), '2025-12');
      expect(addMonths('2026-12', 1), '2027-01');
      expect(addMonths('2026-06', 14), '2027-08');
    });

    test('daysInMonth respects leap years', () {
      expect(daysInMonth('2026-02'), 28);
      expect(daysInMonth('2024-02'), 29);
      expect(daysInMonth('2026-04'), 30);
      expect(daysInMonth('2026-12'), 31);
    });

    test('monthDays lists every day key ascending', () {
      final days = monthDays('2026-02');
      expect(days, hasLength(28));
      expect(days.first, '2026-02-01');
      expect(days.last, '2026-02-28');
    });

    test('monthLabel', () {
      expect(monthLabel('2026-03'), 'March 2026');
      expect(monthLabel('2025-12'), 'December 2025');
    });

    test('Kathmandu month boundary: UTC instant maps to the NPT month', () {
      // 2026-03-31 18:30 UTC = 2026-04-01 00:15 NPT -> April.
      expect(
        KathmanduDay.monthKey(DateTime.utc(2026, 3, 31, 18, 30)),
        '2026-04',
      );
      // 2026-03-31 18:10 UTC = 2026-03-31 23:55 NPT -> still March.
      expect(
        KathmanduDay.monthKey(DateTime.utc(2026, 3, 31, 18, 10)),
        '2026-03',
      );
      // And the transaction day key agrees with the month key.
      final instant = DateTime.utc(2026, 3, 31, 18, 30);
      expect(KathmanduDay.dayKey(instant), '2026-04-01');
    });
  });

  group('monthTotals', () {
    test('sums income, expense and net for the month only', () {
      final entries = [
        tx('2026-03-01', 8500000, 'income', categoryId: 8), // salary
        tx('2026-03-10', 25050, 'expense'), // tea
        tx('2026-03-31', 450000, 'expense'), // groceries (last day)
        tx('2026-04-01', 99900, 'expense'), // next month — excluded
        tx('2026-02-28', 77700, 'expense'), // prev month — excluded
      ];
      final t = monthTotals(entries, '2026-03');
      expect(t.income, 8500000);
      expect(t.expense, 475050);
      expect(t.net, 8024950);
    });

    test('empty month gives zeros', () {
      final t = monthTotals(const [], '2026-03');
      expect(t.income, 0);
      expect(t.expense, 0);
      expect(t.net, 0);
    });

    test('income-only month has negative-free net', () {
      final t = monthTotals(
        [tx('2026-03-05', 10000, 'income')],
        '2026-03',
      );
      expect(t.expense, 0);
      expect(t.net, 10000);
    });
  });

  group('categoryBreakdown', () {
    test('sorts by amount desc with share of kind total', () {
      final entries = [
        tx('2026-03-02', 10000, 'expense', categoryId: 1), // Food
        tx('2026-03-03', 50000, 'expense', categoryId: 2), // Transport
        tx('2026-03-04', 5000, 'expense', categoryId: 1), // Food again
        tx('2026-03-05', 99999, 'income', categoryId: 8), // ignored
      ];
      final b = categoryBreakdown(entries, '2026-03', 'expense');
      expect(b, hasLength(2));
      expect(b[0].categoryId, 2);
      expect(b[0].amountPaisa, 50000);
      expect(b[0].share, closeTo(50000 / 65000, 1e-9));
      expect(b[1].categoryId, 1);
      expect(b[1].amountPaisa, 15000);
      expect(b[1].share, closeTo(15000 / 65000, 1e-9));
    });

    test('empty month returns empty list', () {
      expect(categoryBreakdown(const [], '2026-03', 'expense'), isEmpty);
    });
  });

  group('budgetUsage', () {
    test('no limit -> none', () {
      for (final limit in [null, 0]) {
        final u = budgetUsage(5000, limit);
        expect(u.state, BudgetState.none);
        expect(u.ratio, 0);
      }
    });

    test('thresholds: ok < 80%, warn < 100%, over >= 100%', () {
      expect(budgetUsage(7999, 10000).state, BudgetState.ok);
      expect(budgetUsage(8000, 10000).state, BudgetState.warn);
      expect(budgetUsage(9999, 10000).state, BudgetState.warn);
      expect(budgetUsage(10000, 10000).state, BudgetState.over);
      expect(budgetUsage(10200, 10000).state, BudgetState.over);
    });

    test('ratio is unclamped and remaining can go negative', () {
      final u = budgetUsage(10200, 10000);
      expect(u.ratio, closeTo(1.02, 1e-9));
      expect(u.remaining, -200);
      final w = budgetUsage(8500, 10000);
      expect(w.remaining, 1500);
      expect(w.ratio, closeTo(0.85, 1e-9));
    });
  });

  group('dailySpendSeries', () {
    test('one value per day of the month, expense only', () {
      final entries = [
        tx('2026-02-01', 10000, 'expense'),
        tx('2026-02-01', 5000, 'expense'),
        tx('2026-02-28', 20000, 'expense'),
        tx('2026-02-15', 7000, 'income'), // income ignored
        tx('2026-03-01', 99900, 'expense'), // other month ignored
      ];
      final s = dailySpendSeries(entries, '2026-02');
      expect(s, hasLength(28));
      expect(s.first.day, '2026-02-01');
      expect(s.first.amountPaisa, 15000);
      expect(s[13].amountPaisa, 0);
      expect(s.last.day, '2026-02-28');
      expect(s.last.amountPaisa, 20000);
    });
  });

  group('compareMonths', () {
    test('delta vs previous month', () {
      final entries = [
        tx('2026-03-05', 30000, 'expense'),
        tx('2026-02-10', 20000, 'expense'),
        tx('2026-02-11', 5000, 'expense'),
      ];
      final c = compareMonths(entries, '2026-03');
      expect(c.currentExpense, 30000);
      expect(c.previousExpense, 25000);
      expect(c.deltaPaisa, 5000);
      expect(c.deltaRatio, closeTo(0.2, 1e-9));
    });

    test('previous month empty -> nulls, not zero-percent', () {
      final c = compareMonths(
        [tx('2026-03-05', 30000, 'expense')],
        '2026-03',
      );
      expect(c.currentExpense, 30000);
      expect(c.previousExpense, isNull);
      expect(c.deltaPaisa, isNull);
      expect(c.deltaRatio, isNull);
    });
  });
}
