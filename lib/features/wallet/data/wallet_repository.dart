import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart';
import '../../../core/db/providers.dart';
import '../../../core/time/clock.dart';

/// CRUD + watch streams for the Wallet tab: categories, transactions and
/// monthly budgets. All money is integer paisa.
class WalletRepository {
  WalletRepository(this._db, this._clock);

  final AppDatabase _db;
  final Clock _clock;

  int get _nowMs => _clock().millisecondsSinceEpoch;

  // ---- categories ----

  /// Categories (unarchived by default), by kind then sort order.
  Stream<List<MoneyCategory>> watchCategories({
    String? kind,
    bool includeArchived = false,
  }) {
    final query = _db.select(_db.moneyCategories)
      ..orderBy([
        (t) => OrderingTerm.asc(t.kind),
        (t) => OrderingTerm.asc(t.sortOrder),
        (t) => OrderingTerm.asc(t.id),
      ]);
    if (kind != null) query.where((t) => t.kind.equals(kind));
    if (!includeArchived) query.where((t) => t.archivedAt.isNull());
    return query.watch();
  }

  Future<int> addCategory({
    required String name,
    String? icon,
    required String kind,
    int sortOrder = 0,
  }) {
    return _db
        .into(_db.moneyCategories)
        .insert(
          MoneyCategoriesCompanion.insert(
            name: name,
            icon: Value(icon),
            kind: kind,
            sortOrder: Value(sortOrder),
          ),
        );
  }

  Future<void> archiveCategory(int id) {
    return (_db.update(_db.moneyCategories)..where((t) => t.id.equals(id)))
        .write(MoneyCategoriesCompanion(archivedAt: Value(_nowMs)));
  }

  Future<void> unarchiveCategory(int id) {
    return (_db.update(_db.moneyCategories)..where((t) => t.id.equals(id)))
        .write(const MoneyCategoriesCompanion(archivedAt: Value(null)));
  }

  /// Renames / re-icons / reorders a category. Null fields stay unchanged.
  Future<void> updateCategory(
    int id, {
    String? name,
    String? icon,
    int? sortOrder,
  }) {
    return (_db.update(
      _db.moneyCategories,
    )..where((t) => t.id.equals(id))).write(
      MoneyCategoriesCompanion(
        name: name == null ? const Value.absent() : Value(name),
        icon: icon == null ? const Value.absent() : Value(icon),
        sortOrder: sortOrder == null ? const Value.absent() : Value(sortOrder),
      ),
    );
  }

  /// Hard delete — fails (restrict) while transactions reference it.
  Future<void> deleteCategory(int id) {
    return (_db.delete(
      _db.moneyCategories,
    )..where((t) => t.id.equals(id))).go();
  }

  // ---- transactions ----

  /// Transactions, newest day first; optionally one day or one kind.
  Stream<List<Transaction>> watchTransactions({String? day, String? kind}) {
    final query = _db.select(_db.transactions)
      ..orderBy([
        (t) => OrderingTerm.desc(t.day),
        (t) => OrderingTerm.desc(t.id),
      ]);
    if (day != null) query.where((t) => t.day.equals(day));
    if (kind != null) query.where((t) => t.kind.equals(kind));
    return query.watch();
  }

  /// Records a transaction. [amountPaisa] must be positive; [kind] is
  /// 'expense' or 'income'.
  Future<int> addTransaction({
    required String day,
    required int amountPaisa,
    required String kind,
    required int categoryId,
    String? note,
  }) {
    return _db
        .into(_db.transactions)
        .insert(
          TransactionsCompanion.insert(
            day: day,
            amountPaisa: amountPaisa,
            kind: kind,
            categoryId: categoryId,
            note: Value(note),
            createdAt: _nowMs,
          ),
        );
  }

  /// Updates a transaction. Null scalar params mean "leave unchanged".
  /// [note] is a drift [Value] so callers can clear it with
  /// `const Value(null)` — same convention as `updateFoodEntry`.
  Future<void> updateTransaction(
    int id, {
    String? day,
    int? amountPaisa,
    String? kind,
    int? categoryId,
    Value<String?>? note,
  }) {
    return (_db.update(_db.transactions)..where((t) => t.id.equals(id))).write(
      TransactionsCompanion(
        day: day == null ? const Value.absent() : Value(day),
        amountPaisa: amountPaisa == null
            ? const Value.absent()
            : Value(amountPaisa),
        kind: kind == null ? const Value.absent() : Value(kind),
        categoryId: categoryId == null
            ? const Value.absent()
            : Value(categoryId),
        note: note ?? const Value.absent(),
      ),
    );
  }

  Future<void> deleteTransaction(int id) {
    return (_db.delete(_db.transactions)..where((t) => t.id.equals(id))).go();
  }

  // ---- monthly budgets ----

  /// All budgets keyed by 'YYYY-MM'.
  Stream<List<MonthlyBudget>> watchMonthlyBudgets() {
    return (_db.select(
      _db.monthlyBudgets,
    )..orderBy([(t) => OrderingTerm.asc(t.month)])).watch();
  }

  Stream<MonthlyBudget?> watchMonthlyBudget(String month) {
    return (_db.select(_db.monthlyBudgets)
          ..where((t) => t.month.equals(month))
          ..limit(1))
        .watchSingleOrNull();
  }

  /// One-shot read of the budget for [month] — used by copy-last-month,
  /// where a watch stream's first emission is not guaranteed.
  Future<MonthlyBudget?> getMonthlyBudget(String month) {
    return (_db.select(_db.monthlyBudgets)
          ..where((t) => t.month.equals(month))
          ..limit(1))
        .getSingleOrNull();
  }

  /// Sets (or replaces) the budget for [month] ('YYYY-MM').
  Future<void> setMonthlyBudget({
    required String month,
    required int amountPaisa,
  }) {
    return _db
        .into(_db.monthlyBudgets)
        .insert(
          MonthlyBudgetsCompanion.insert(
            month: month,
            amountPaisa: amountPaisa,
          ),
          mode: InsertMode.insertOrReplace,
        );
  }

  Future<void> deleteMonthlyBudget(String month) {
    return (_db.delete(
      _db.monthlyBudgets,
    )..where((t) => t.month.equals(month))).go();
  }

  // ---- per-category budgets (schema v3) ----

  /// One-shot read of per-category budgets for [month].
  Future<List<CategoryBudget>> getCategoryBudgets(String month) {
    return (_db.select(_db.categoryBudgets)
          ..where((t) => t.month.equals(month)))
        .get();
  }

  /// All per-category budgets for [month] ('YYYY-MM').
  Stream<List<CategoryBudget>> watchCategoryBudgets(String month) {
    return (_db.select(
      _db.categoryBudgets,
    )..where((t) => t.month.equals(month))).watch();
  }

  /// Every per-category budget row across all months — used by the manage
  /// screen to know which categories a delete would be blocked by.
  Stream<List<CategoryBudget>> watchAllCategoryBudgets() {
    return _db.select(_db.categoryBudgets).watch();
  }

  /// Sets (or replaces) the budget for [categoryId] in [month].
  Future<void> setCategoryBudget({
    required String month,
    required int categoryId,
    required int amountPaisa,
  }) {
    return _db
        .into(_db.categoryBudgets)
        .insert(
          CategoryBudgetsCompanion.insert(
            month: month,
            categoryId: categoryId,
            amountPaisa: amountPaisa,
          ),
          mode: InsertMode.insertOrReplace,
        );
  }

  Future<void> deleteCategoryBudget({
    required String month,
    required int categoryId,
  }) {
    return (_db.delete(_db.categoryBudgets)..where(
          (t) => t.month.equals(month) & t.categoryId.equals(categoryId),
        ))
        .go();
  }
}

final walletRepositoryProvider = Provider<WalletRepository>(
  (ref) => WalletRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(clockProvider),
  ),
);
