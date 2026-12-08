/// Pure-Dart wallet engine — month totals, category breakdown, budget
/// usage, daily spend series and month-over-month comparison.
///
/// No Flutter imports, no drift/DB imports. Inputs are plain
/// [TransactionInfo] / [CategoryBudgetInfo] snapshots; callers adapt
/// drift rows. All money is integer paisa — never doubles. Months are
/// 'YYYY-MM' keys, days are 'YYYY-MM-DD' Kathmandu day keys.
library;

/// Snapshot of the transaction fields the engine needs.
class TransactionInfo {
  const TransactionInfo({
    required this.day,
    required this.amountPaisa,
    required this.kind,
    required this.categoryId,
    this.note,
  });

  /// 'YYYY-MM-DD' in Kathmandu time.
  final String day;

  /// Always positive — [kind] carries the direction.
  final int amountPaisa;

  /// 'expense' | 'income'.
  final String kind;
  final int categoryId;
  final String? note;
}

/// Snapshot of one per-category budget row.
class CategoryBudgetInfo {
  const CategoryBudgetInfo({
    required this.categoryId,
    required this.amountPaisa,
  });

  final int categoryId;
  final int amountPaisa;
}

/// Income / expense / net for one month, all in paisa.
class MonthTotals {
  const MonthTotals({
    required this.income,
    required this.expense,
    required this.net,
  });

  final int income;
  final int expense;

  /// income - expense; negative means the month is in the red.
  final int net;
}

/// One row of the category breakdown.
class CategoryShare {
  const CategoryShare({
    required this.categoryId,
    required this.amountPaisa,
    required this.share,
  });

  final int categoryId;
  final int amountPaisa;

  /// Fraction of the kind's month total (0..1); 0 when total is 0.
  final double share;
}

/// Budget usage state — see SPEC for the thresholds.
enum BudgetState { none, ok, warn, over }

/// How much of a budget is used.
class BudgetUsage {
  const BudgetUsage({
    required this.spent,
    required this.limit,
    required this.remaining,
    required this.ratio,
    required this.state,
  });

  final int spent;
  final int limit;

  /// limit - spent; negative when over.
  final int remaining;

  /// spent / limit, UNCLAMPED (1.02 stays 1.02). 0 when there is no limit.
  final double ratio;
  final BudgetState state;
}

/// One day of expense spend for the mini chart.
class DailySpend {
  const DailySpend({required this.day, required this.amountPaisa});

  final String day;
  final int amountPaisa;
}

/// Month-over-month comparison of total spend (expense only).
class MonthComparison {
  const MonthComparison({
    required this.currentExpense,
    required this.previousExpense,
    required this.deltaPaisa,
    required this.deltaRatio,
  });

  final int currentExpense;

  /// null when the previous month had no expense transactions.
  final int? previousExpense;

  /// current - previous; null when previousExpense is null.
  final int? deltaPaisa;

  /// delta / previous; null when previousExpense is null or 0.
  final double? deltaRatio;
}

// ---------------------------------------------------------------------------
// Month helpers
// ---------------------------------------------------------------------------

DateTime _monthStart(String month) {
  final match = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(month);
  assert(match != null, 'month must be YYYY-MM');
  return DateTime(int.parse(match!.group(1)!), int.parse(match.group(2)!));
}

/// Adds [n] calendar months to a 'YYYY-MM' key (n may be negative).
String addMonths(String month, int n) {
  final d = _monthStart(month);
  final shifted = DateTime(d.year, d.month + n);
  return '${shifted.year.toString().padLeft(4, '0')}-${shifted.month.toString().padLeft(2, '0')}';
}

/// Number of days in a 'YYYY-MM' month.
int daysInMonth(String month) {
  final d = _monthStart(month);
  return DateTime(d.year, d.month + 1, 0).day;
}

/// Every day key of [month], ascending.
List<String> monthDays(String month) {
  final count = daysInMonth(month);
  return [
    for (var d = 1; d <= count; d++) '$month-${d.toString().padLeft(2, '0')}',
  ];
}

/// '2026-03' -> 'March 2026'.
String monthLabel(String month) {
  const names = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  final d = _monthStart(month);
  return '${names[d.month - 1]} ${d.year}';
}

bool _inMonth(String day, String month) => day.startsWith('$month-');

// ---------------------------------------------------------------------------
// Totals and breakdown
// ---------------------------------------------------------------------------

/// Income / expense / net for transactions whose day falls in [month].
MonthTotals monthTotals(List<TransactionInfo> entries, String month) {
  var income = 0;
  var expense = 0;
  for (final e in entries) {
    if (!_inMonth(e.day, month)) continue;
    if (e.kind == 'income') {
      income += e.amountPaisa;
    } else {
      expense += e.amountPaisa;
    }
  }
  return MonthTotals(income: income, expense: expense, net: income - expense);
}

/// Per-category totals for [kind] ('expense' | 'income') in [month],
/// sorted by amount desc. Categories with zero spend are omitted.
List<CategoryShare> categoryBreakdown(
  List<TransactionInfo> entries,
  String month,
  String kind,
) {
  final byCategory = <int, int>{};
  var total = 0;
  for (final e in entries) {
    if (e.kind != kind || !_inMonth(e.day, month)) continue;
    byCategory[e.categoryId] = (byCategory[e.categoryId] ?? 0) + e.amountPaisa;
    total += e.amountPaisa;
  }
  final result = [
    for (final MapEntry(:key, :value) in byCategory.entries)
      CategoryShare(
        categoryId: key,
        amountPaisa: value,
        share: total == 0 ? 0 : value / total,
      ),
  ]..sort((a, b) => b.amountPaisa.compareTo(a.amountPaisa));
  return result;
}

// ---------------------------------------------------------------------------
// Budgets
// ---------------------------------------------------------------------------

/// Thresholds: ok < 80%, warn 80%..99.9%, over >= 100%.
BudgetUsage budgetUsage(int spentPaisa, int? limitPaisa) {
  if (limitPaisa == null || limitPaisa <= 0) {
    return BudgetUsage(
      spent: spentPaisa,
      limit: limitPaisa ?? 0,
      remaining: limitPaisa == null ? 0 : limitPaisa - spentPaisa,
      ratio: 0,
      state: BudgetState.none,
    );
  }
  final ratio = spentPaisa / limitPaisa;
  final state = ratio >= 1.0
      ? BudgetState.over
      : ratio >= 0.8
      ? BudgetState.warn
      : BudgetState.ok;
  return BudgetUsage(
    spent: spentPaisa,
    limit: limitPaisa,
    remaining: limitPaisa - spentPaisa,
    ratio: ratio,
    state: state,
  );
}

/// Expense spend per day of [month], ascending — one value per calendar
/// day (0 for days without spend). For the summary chart.
List<DailySpend> dailySpendSeries(List<TransactionInfo> entries, String month) {
  final byDay = <String, int>{};
  for (final e in entries) {
    if (e.kind != 'expense' || !_inMonth(e.day, month)) continue;
    byDay[e.day] = (byDay[e.day] ?? 0) + e.amountPaisa;
  }
  return [
    for (final day in monthDays(month))
      DailySpend(day: day, amountPaisa: byDay[day] ?? 0),
  ];
}

// ---------------------------------------------------------------------------
// Month comparison
// ---------------------------------------------------------------------------

/// Expense totals for [month] vs [addMonths(month, -1)].
MonthComparison compareMonths(List<TransactionInfo> entries, String month) {
  final previous = addMonths(month, -1);
  var current = 0;
  var prev = 0;
  var hasPrev = false;
  for (final e in entries) {
    if (e.kind != 'expense') continue;
    if (_inMonth(e.day, month)) {
      current += e.amountPaisa;
    } else if (_inMonth(e.day, previous)) {
      prev += e.amountPaisa;
      hasPrev = true;
    }
  }
  return MonthComparison(
    currentExpense: current,
    previousExpense: hasPrev ? prev : null,
    deltaPaisa: hasPrev ? current - prev : null,
    deltaRatio: hasPrev && prev > 0 ? (current - prev) / prev : null,
  );
}
