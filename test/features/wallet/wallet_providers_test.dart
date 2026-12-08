import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/features/wallet/data/wallet_repository.dart';
import 'package:orbit/features/wallet/providers/wallet_providers.dart';

/// Fixed instant: 2026-03-10 18:16 UTC = 2026-03-11 00:01 NPT — current
/// month '2026-03'.
void main() {
  final fixedInstant = DateTime.utc(2026, 3, 10, 18, 16);

  late AppDatabase db;
  late ProviderContainer container;
  late WalletRepository repo;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(() => fixedInstant),
      ],
    );
    repo = container.read(walletRepositoryProvider);
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  Future<int> foodCategory() async {
    final cats = await repo.watchCategories(kind: 'expense').first;
    return cats.firstWhere((c) => c.name == 'Food').id;
  }

  test('currentMonthProvider follows the Kathmandu clock', () {
    expect(container.read(currentMonthProvider), '2026-03');
  });

  test('walletMonthProvider emits totals, breakdown and budgets', () async {
    final sub = container.listen(walletMonthProvider('2026-03'), (_, _) {});
    addTearDown(sub.close);

    final foodId = await foodCategory();
    await repo.addTransaction(
      day: '2026-03-05',
      amountPaisa: 25050,
      kind: 'expense',
      categoryId: foodId,
      note: 'Tea',
    );
    await repo.addTransaction(
      day: '2026-03-06',
      amountPaisa: 8500000,
      kind: 'income',
      categoryId: 8, // Salary/Tuition seed id may differ; any income cat
    );
    // Overall budget Rs 300 (30000 paisa): spent 25050 -> ~84% = warn.
    await repo.setMonthlyBudget(month: '2026-03', amountPaisa: 30000);
    // Food budget Rs 200 (20000 paisa): spent 25050 -> over.
    await repo.setCategoryBudget(
      month: '2026-03',
      categoryId: foodId,
      amountPaisa: 20000,
    );
    await pumpEventQueue();

    final month = container.read(walletMonthProvider('2026-03')).value!;
    expect(month.totals.income, 8500000);
    expect(month.totals.expense, 25050);
    expect(month.totals.net, 8474950);
    expect(month.transactions, hasLength(2));
    expect(month.expenseBreakdown.single.categoryId, foodId);
    expect(month.overallBudgetPaisa, 30000);
    expect(month.overallUsage.state.name, 'warn');
    expect(month.overallUsage.remaining, 4950);
    expect(month.categoryUsages, hasLength(1));
    expect(month.categoryUsages.single.categoryId, foodId);
    expect(month.categoryUsages.single.usage.state.name, 'over');
    expect(month.categoryBudgets[foodId], 20000);
    expect(month.dailySpend, hasLength(31));
    expect(month.comparison.currentExpense, 25050);
    expect(month.comparison.previousExpense, isNull);
  });

  test('month provider ignores other months', () async {
    final sub = container.listen(walletMonthProvider('2026-02'), (_, _) {});
    addTearDown(sub.close);

    final foodId = await foodCategory();
    await repo.addTransaction(
      day: '2026-03-05',
      amountPaisa: 25050,
      kind: 'expense',
      categoryId: foodId,
    );
    await pumpEventQueue();

    final month = container.read(walletMonthProvider('2026-02')).value!;
    expect(month.transactions, isEmpty);
    expect(month.totals.expense, 0);
    expect(month.dailySpend, hasLength(28)); // Feb 2026
  });

  test('comparison reads previous month expenses', () async {
    final sub = container.listen(walletMonthProvider('2026-03'), (_, _) {});
    addTearDown(sub.close);

    final foodId = await foodCategory();
    await repo.addTransaction(
      day: '2026-02-15',
      amountPaisa: 20000,
      kind: 'expense',
      categoryId: foodId,
    );
    await repo.addTransaction(
      day: '2026-03-05',
      amountPaisa: 30000,
      kind: 'expense',
      categoryId: foodId,
    );
    await pumpEventQueue();

    final month = container.read(walletMonthProvider('2026-03')).value!;
    expect(month.comparison.previousExpense, 20000);
    expect(month.comparison.currentExpense, 30000);
    expect(month.comparison.deltaRatio, closeTo(0.5, 1e-9));
  });
}
