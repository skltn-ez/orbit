import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/features/wallet/data/wallet_repository.dart';

void main() {
  late AppDatabase db;
  late WalletRepository repo;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
    repo = WalletRepository(db, () => DateTime.utc(2026, 3, 10, 12));
  });

  tearDown(() => db.close());

  Future<int> seedCategory({String kind = 'expense', String name = 'Food'}) =>
      repo.addCategory(name: name, kind: kind);

  test('seeded defaults exist on fresh database', () async {
    final categories = await repo
        .watchCategories(includeArchived: true)
        .first;
    expect(categories, hasLength(9));
    expect(
      categories.where((c) => c.kind == 'expense').map((c) => c.name),
      containsAll([
        'Food',
        'Transport',
        'Bills',
        'Shopping',
        'Health',
        'Education',
        'Other',
      ]),
    );
  });

  test('addTransaction stores paisa and createdAt', () async {
    final categoryId = await seedCategory();
    final id = await repo.addTransaction(
      day: '2026-03-10',
      amountPaisa: 123450,
      kind: 'expense',
      categoryId: categoryId,
      note: 'Groceries',
    );
    final tx = await (db.select(
      db.transactions,
    )..where((t) => t.id.equals(id))).getSingle();
    expect(tx.amountPaisa, 123450);
    expect(tx.kind, 'expense');
    expect(tx.note, 'Groceries');
    expect(tx.createdAt, DateTime.utc(2026, 3, 10, 12).millisecondsSinceEpoch);
  });

  test('watchTransactions filters by day and kind', () async {
    final expenseCat = await seedCategory(kind: 'expense');
    final incomeCat = await seedCategory(kind: 'income', name: 'Salary/Tuition');
    await repo.addTransaction(
      day: '2026-03-10',
      amountPaisa: 100,
      kind: 'expense',
      categoryId: expenseCat,
    );
    await repo.addTransaction(
      day: '2026-03-11',
      amountPaisa: 5000,
      kind: 'income',
      categoryId: incomeCat,
    );
    await repo.addTransaction(
      day: '2026-03-10',
      amountPaisa: 200,
      kind: 'income',
      categoryId: incomeCat,
    );

    final dayExpenses = await repo
        .watchTransactions(day: '2026-03-10', kind: 'expense')
        .first;
    expect(dayExpenses, hasLength(1));
    expect(dayExpenses.single.amountPaisa, 100);
  });

  test('archiveCategory hides it from default watch', () async {
    final id = await seedCategory(name: 'Temp');
    await repo.archiveCategory(id);
    final visible = await repo.watchCategories().first;
    expect(visible.map((c) => c.name), isNot(contains('Temp')));
    final all = await repo.watchCategories(includeArchived: true).first;
    expect(all, hasLength(10));
    await repo.unarchiveCategory(id);
    final restored = await repo.watchCategories().first;
    expect(restored.map((c) => c.name), contains('Temp'));
  });

  test('setMonthlyBudget upserts by month', () async {
    await repo.setMonthlyBudget(month: '2026-03', amountPaisa: 500000);
    await repo.setMonthlyBudget(month: '2026-03', amountPaisa: 600000);
    await repo.setMonthlyBudget(month: '2026-04', amountPaisa: 700000);
    final budgets = await repo.watchMonthlyBudgets().first;
    expect(budgets, hasLength(2));
    final march = budgets.singleWhere((b) => b.month == '2026-03');
    expect(march.amountPaisa, 600000);
  });

  test('deleting a category with a budget row fails and deletes nothing', () async {
    final categoryId = await seedCategory(name: 'Pets');
    await repo.setCategoryBudget(
      month: '2026-03',
      categoryId: categoryId,
      amountPaisa: 5000,
    );

    // category_budgets.category_id is ON DELETE RESTRICT, so the delete must
    // throw rather than silently cascade the budget away.
    await expectLater(
      repo.deleteCategory(categoryId),
      throwsA(isA<Exception>()),
    );

    final categories = await repo.watchCategories(includeArchived: true).first;
    expect(categories.map((c) => c.id), contains(categoryId));
    final budgets = await repo.watchCategoryBudgets('2026-03').first;
    expect(budgets, hasLength(1));
    expect(budgets.single.categoryId, categoryId);
  });

  test('deleteTransaction removes the row', () async {
    final categoryId = await seedCategory();
    final id = await repo.addTransaction(
      day: '2026-03-10',
      amountPaisa: 100,
      kind: 'expense',
      categoryId: categoryId,
    );
    await repo.deleteTransaction(id);
    expect(await db.select(db.transactions).get(), isEmpty);
  });
}
