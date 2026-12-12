import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/features/coach/domain/budget_projection.dart';
import 'package:orbit/features/wallet/engine/wallet_engine.dart';

void main() {
  group('computeBudgetProjection', () {
    test('projects spend at the current pace to month end', () {
      // Rs 1,000 spent over 11 days of a 31-day month.
      final p = computeBudgetProjection(
        spentPaisa: 100000,
        budgetPaisa: 200000,
        month: '2026-03',
        todayDay: '2026-03-11',
      )!;
      expect(p.elapsedDays, 11);
      expect(p.daysInMonth, 31);
      expect(p.daysLeft, 20);
      expect(p.projectedPaisa, (100000 * 31 / 11).round());
      expect(p.dailyPacePaisa, (100000 / 11).round());
      expect(p.overByPaisa, p.projectedPaisa - 200000);
      expect(p.overByPaisa, greaterThan(0));
      expect(p.state, BudgetState.over);
    });

    test('an under-budget pace reports a negative overBy', () {
      final p = computeBudgetProjection(
        spentPaisa: 50000,
        budgetPaisa: 200000,
        month: '2026-03',
        todayDay: '2026-03-11',
      )!;
      expect(p.overByPaisa, lessThan(0));
      expect(p.state, isNot(BudgetState.over));
    });

    test('no budget means no overBy and state none', () {
      final p = computeBudgetProjection(
        spentPaisa: 100000,
        budgetPaisa: null,
        month: '2026-03',
        todayDay: '2026-03-11',
      )!;
      expect(p.overByPaisa, isNull);
      expect(p.state, BudgetState.none);
    });

    test('zero spend projects zero', () {
      final p = computeBudgetProjection(
        spentPaisa: 0,
        budgetPaisa: 100000,
        month: '2026-03',
        todayDay: '2026-03-11',
      )!;
      expect(p.projectedPaisa, 0);
      expect(p.overByPaisa, -100000);
      expect(p.state, BudgetState.ok);
    });

    test('a today outside the month returns null', () {
      expect(
        computeBudgetProjection(
          spentPaisa: 100000,
          budgetPaisa: null,
          month: '2026-03',
          todayDay: '2026-04-01',
        ),
        isNull,
      );
    });
  });
}
