import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/kathmandu_day.dart';
import '../../wallet/data/wallet_repository.dart';
import '../engine/wallet_engine.dart';

export '../engine/wallet_engine.dart'
    show
        BudgetState,
        BudgetUsage,
        CategoryBudgetInfo,
        CategoryShare,
        DailySpend,
        MonthComparison,
        MonthTotals,
        TransactionInfo,
        addMonths,
        budgetUsage,
        categoryBreakdown,
        dailySpendSeries,
        daysInMonth,
        monthDays,
        monthLabel,
        monthTotals,
        compareMonths;

TransactionInfo _txInfo(Transaction t) => TransactionInfo(
  day: t.day,
  amountPaisa: t.amountPaisa,
  kind: t.kind,
  categoryId: t.categoryId,
  note: t.note,
);

/// Combines two watch streams "latest of each" — same pattern as
/// `habit_providers._combineLatest` / fuel (DECISIONS #18): drift watch
/// streams never complete, so `Stream.asyncExpand` would stall.
Stream<R> _combineLatest<A, B, R>(
  Stream<A> streamA,
  Stream<B> streamB,
  R Function(A a, B b) combine,
) {
  late StreamController<R> controller;
  late StreamSubscription<A> subA;
  late StreamSubscription<B> subB;
  A? valueA;
  B? valueB;
  var hasA = false;
  var hasB = false;

  void tryEmit() {
    if (hasA && hasB) {
      controller.add(combine(valueA as A, valueB as B));
    }
  }

  controller = StreamController<R>(
    onListen: () {
      subA = streamA.listen((v) {
        valueA = v;
        hasA = true;
        tryEmit();
      });
      subB = streamB.listen((v) {
        valueB = v;
        hasB = true;
        tryEmit();
      });
    },
    onCancel: () async {
      await subA.cancel();
      await subB.cancel();
    },
  );
  return controller.stream;
}

/// Unarchived categories for transaction pickers, by kind then order.
final walletCategoriesProvider = StreamProvider<List<MoneyCategory>>(
  (ref) => ref.watch(walletRepositoryProvider).watchCategories(),
);

/// All categories including archived (manage screen).
final allWalletCategoriesProvider = StreamProvider<List<MoneyCategory>>(
  (ref) => ref
      .watch(walletRepositoryProvider)
      .watchCategories(includeArchived: true),
);

/// Everything the Wallet tab needs for one viewed month.
class WalletMonth {
  const WalletMonth({
    required this.transactions,
    required this.totals,
    required this.expenseBreakdown,
    required this.incomeBreakdown,
    required this.overallBudgetPaisa,
    required this.overallUsage,
    required this.categoryBudgets,
    required this.categoryUsages,
    required this.dailySpend,
    required this.comparison,
  });

  /// Transactions in the month, newest first.
  final List<Transaction> transactions;
  final MonthTotals totals;

  /// Expense / income per category, sorted desc (engine [CategoryShare]).
  final List<CategoryShare> expenseBreakdown;
  final List<CategoryShare> incomeBreakdown;

  /// Overall monthly budget in paisa (null = unset).
  final int? overallBudgetPaisa;

  /// Overall budget usage (state none when unset).
  final BudgetUsage overallUsage;

  /// Per-category budgets: categoryId -> limit paisa (this month only).
  final Map<int, int> categoryBudgets;

  /// Budget usage per budgeted expense category, sorted by spent desc.
  final List<({int categoryId, BudgetUsage usage})> categoryUsages;

  /// Expense spend per day of the month, ascending.
  final List<DailySpend> dailySpend;

  /// This month vs previous month expense totals.
  final MonthComparison comparison;
}

/// Transactions + budgets + categories combined for [month].
final walletMonthProvider = StreamProvider.family<WalletMonth, String>((
  ref,
  month,
) {
  final repo = ref.watch(walletRepositoryProvider);
  final budgetsAndCats = _combineLatest(
    repo.watchMonthlyBudget(month),
    _combineLatest(
      repo.watchCategoryBudgets(month),
      repo.watchCategories(kind: 'expense'),
      (catBudgets, cats) => (catBudgets: catBudgets, cats: cats),
    ),
    (budget, inner) =>
        (budget: budget, catBudgets: inner.catBudgets, cats: inner.cats),
  );
  return _combineLatest(
    repo.watchTransactions(),
    budgetsAndCats,
    (transactions, aux) => (transactions: transactions, aux: aux),
  ).map((pair) {
    final transactions = [
      for (final t in pair.transactions)
        if (t.day.startsWith('$month-')) t,
    ];
    final infos = [for (final t in transactions) _txInfo(t)];
    final allInfos = [for (final t in pair.transactions) _txInfo(t)];
    final totals = monthTotals(infos, month);
    final aux = pair.aux;
    final catBudgets = {
      for (final b in aux.catBudgets) b.categoryId: b.amountPaisa,
    };
    final spentByCategory = <int, int>{};
    for (final share in categoryBreakdown(infos, month, 'expense')) {
      spentByCategory[share.categoryId] = share.amountPaisa;
    }
    final usages = [
      for (final cat in aux.cats)
        if (catBudgets.containsKey(cat.id))
          (
            categoryId: cat.id,
            usage: budgetUsage(
              spentByCategory[cat.id] ?? 0,
              catBudgets[cat.id],
            ),
          ),
    ]..sort((a, b) => b.usage.spent.compareTo(a.usage.spent));
    return WalletMonth(
      transactions: transactions,
      totals: totals,
      expenseBreakdown: categoryBreakdown(infos, month, 'expense'),
      incomeBreakdown: categoryBreakdown(infos, month, 'income'),
      overallBudgetPaisa: aux.budget?.amountPaisa,
      overallUsage: budgetUsage(totals.expense, aux.budget?.amountPaisa),
      categoryBudgets: catBudgets,
      categoryUsages: usages,
      dailySpend: dailySpendSeries(infos, month),
      comparison: compareMonths(allInfos, month),
    );
  });
});

/// Budget rows for the manage screen: overall limit + per-category map.
class WalletManageBudgets {
  const WalletManageBudgets({
    required this.overallPaisa,
    required this.categoryPaisa,
  });

  final int? overallPaisa;
  final Map<int, int> categoryPaisa;
}

final walletBudgetsManageProvider =
    StreamProvider.family<WalletManageBudgets, String>((ref, month) {
      final repo = ref.watch(walletRepositoryProvider);
      return _combineLatest(
        repo.watchMonthlyBudget(month),
        repo.watchCategoryBudgets(month),
        (overall, cats) => WalletManageBudgets(
          overallPaisa: overall?.amountPaisa,
          categoryPaisa: {for (final c in cats) c.categoryId: c.amountPaisa},
        ),
      );
    });

/// All-time usage of each category: enough to decide whether a hard delete
/// is safe (transactions or any month's budget row block it).
class WalletCategoryUsage {
  const WalletCategoryUsage({
    required this.transactionCount,
    required this.monthEntryCount,
    required this.budgetedCategoryIds,
  });

  /// categoryId -> number of transactions ever recorded against it.
  final Map<int, int> transactionCount;

  /// categoryId -> number of transactions this calendar month (Kathmandu).
  final Map<int, int> monthEntryCount;

  /// Categories with at least one per-category budget row (any month).
  final Set<int> budgetedCategoryIds;

  bool isInUse(int categoryId) =>
      (transactionCount[categoryId] ?? 0) > 0 ||
      budgetedCategoryIds.contains(categoryId);

  int entriesFor(int categoryId) => transactionCount[categoryId] ?? 0;

  int entriesThisMonth(int categoryId) => monthEntryCount[categoryId] ?? 0;
}

final walletCategoryUsageProvider = StreamProvider<WalletCategoryUsage>((ref) {
  final repo = ref.watch(walletRepositoryProvider);
  final month = ref.watch(currentMonthProvider);
  return _combineLatest(
    repo.watchTransactions(),
    repo.watchAllCategoryBudgets(),
    (transactions, budgets) {
      final counts = <int, int>{};
      final monthCounts = <int, int>{};
      for (final t in transactions) {
        counts[t.categoryId] = (counts[t.categoryId] ?? 0) + 1;
        if (t.day.startsWith('$month-')) {
          monthCounts[t.categoryId] = (monthCounts[t.categoryId] ?? 0) + 1;
        }
      }
      return WalletCategoryUsage(
        transactionCount: counts,
        monthEntryCount: monthCounts,
        budgetedCategoryIds: {for (final b in budgets) b.categoryId},
      );
    },
  );
});

/// Current month key in Kathmandu time.
final currentMonthProvider = Provider<String>(
  (ref) => KathmanduDay.monthKey(ref.watch(clockProvider)()),
);
