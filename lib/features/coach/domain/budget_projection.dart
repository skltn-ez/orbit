/// Pure-Dart month-end spend projection for the `budget_projection` Coach
/// card (docs/redesign/REDESIGN-SPEC.md section 5 — "Cards with parameters").
///
/// Projects where the month lands if spending continues at the current
/// pace: `spent * daysInMonth / dayOfMonth`, all in integer paisa. The
/// model supplies no numbers — the card reads them from the wallet engine.
library;

import '../../wallet/engine/wallet_engine.dart';

/// The projection result, all money in integer paisa.
class BudgetProjection {
  const BudgetProjection({
    required this.spentPaisa,
    required this.budgetPaisa,
    required this.projectedPaisa,
    required this.overByPaisa,
    required this.dailyPacePaisa,
    required this.elapsedDays,
    required this.daysInMonth,
    required this.daysLeft,
    required this.state,
  });

  /// Expense total so far this month.
  final int spentPaisa;

  /// The month's overall budget, or null when unset.
  final int? budgetPaisa;

  /// Month-end spend at the current pace (rounded to paisa).
  final int projectedPaisa;

  /// projectedPaisa - budgetPaisa; null when no budget is set. Negative
  /// means the pace lands under budget.
  final int? overByPaisa;

  /// spentPaisa / elapsedDays, rounded to paisa — display pace only.
  final int dailyPacePaisa;

  /// Day-of-month of [todayDay] (1..daysInMonth).
  final int elapsedDays;
  final int daysInMonth;

  /// daysInMonth - elapsedDays.
  final int daysLeft;

  /// Budget state of the PROJECTION vs the budget (same thresholds as
  /// [budgetUsage]); [BudgetState.none] when no budget is set.
  final BudgetState state;
}

/// Projects [spentPaisa] (this month's expense so far) to month end.
///
/// [month] is 'YYYY-MM', [todayDay] is 'YYYY-MM-DD' — both Kathmandu local
/// dates. Returns null when [todayDay] does not fall inside [month] (the
/// card then shows nothing rather than a wrong projection).
BudgetProjection? computeBudgetProjection({
  required int spentPaisa,
  required int? budgetPaisa,
  required String month,
  required String todayDay,
}) {
  if (!todayDay.startsWith('$month-')) return null;
  final dim = daysInMonth(month);
  final elapsed = int.parse(todayDay.substring(8, 10));
  if (elapsed < 1 || elapsed > dim) return null;

  final projected = (spentPaisa * dim / elapsed).round();
  return BudgetProjection(
    spentPaisa: spentPaisa,
    budgetPaisa: budgetPaisa,
    projectedPaisa: projected,
    overByPaisa: budgetPaisa == null ? null : projected - budgetPaisa,
    dailyPacePaisa: (spentPaisa / elapsed).round(),
    elapsedDays: elapsed,
    daysInMonth: dim,
    daysLeft: dim - elapsed,
    state: budgetUsage(projected, budgetPaisa).state,
  );
}
