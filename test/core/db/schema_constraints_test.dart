import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/db/app_database.dart';

/// CHECK constraints, UNIQUE constraints and foreign-key behaviour enforced
/// by the v2 schema.
void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
  });

  tearDown(() => db.close());

  Future<int> addHabit() => db
      .into(db.habits)
      .insert(
        HabitsCompanion.insert(name: 'Water', kind: 'check', createdAt: 0),
      );

  test('duplicate habit log for same habit+day is rejected', () async {
    final habitId = await addHabit();
    await db
        .into(db.habitLogs)
        .insert(
          HabitLogsCompanion.insert(
            habitId: habitId,
            day: '2026-03-10',
            value: 1,
            createdAt: 0,
          ),
        );
    await expectLater(
      db
          .into(db.habitLogs)
          .insert(
            HabitLogsCompanion.insert(
              habitId: habitId,
              day: '2026-03-10',
              value: 2,
              createdAt: 0,
            ),
          ),
      throwsA(isA<SqliteException>()),
    );
    // A different day is fine.
    await db
        .into(db.habitLogs)
        .insert(
          HabitLogsCompanion.insert(
            habitId: habitId,
            day: '2026-03-11',
            value: 1,
            createdAt: 0,
          ),
        );
  });

  test('bad habit kind enum is rejected', () async {
    await expectLater(
      db
          .into(db.habits)
          .insert(
            HabitsCompanion.insert(name: 'X', kind: 'bogus', createdAt: 0),
          ),
      throwsA(isA<SqliteException>()),
    );
  });

  test('bad meal enum is rejected', () async {
    await expectLater(
      db
          .into(db.foodEntries)
          .insert(
            FoodEntriesCompanion.insert(
              day: '2026-03-10',
              meal: 'brunch',
              name: 'X',
              kcal: 1,
              createdAt: 0,
            ),
          ),
      throwsA(isA<SqliteException>()),
    );
  });

  test('negative transaction amount is rejected', () async {
    final categoryId = await db
        .into(db.moneyCategories)
        .insert(
          MoneyCategoriesCompanion.insert(name: 'Food', kind: 'expense'),
        );
    await expectLater(
      db
          .into(db.transactions)
          .insert(
            TransactionsCompanion.insert(
              day: '2026-03-10',
              amountPaisa: -100,
              kind: 'expense',
              categoryId: categoryId,
              createdAt: 0,
            ),
          ),
      throwsA(isA<SqliteException>()),
    );
  });

  test('zero transaction amount is rejected', () async {
    final categoryId = await db
        .into(db.moneyCategories)
        .insert(
          MoneyCategoriesCompanion.insert(name: 'Food', kind: 'expense'),
        );
    await expectLater(
      db
          .into(db.transactions)
          .insert(
            TransactionsCompanion.insert(
              day: '2026-03-10',
              amountPaisa: 0,
              kind: 'expense',
              categoryId: categoryId,
              createdAt: 0,
            ),
          ),
      throwsA(isA<SqliteException>()),
    );
  });

  test('negative monthly budget is rejected', () async {
    await expectLater(
      db
          .into(db.monthlyBudgets)
          .insert(
            MonthlyBudgetsCompanion.insert(
              month: '2026-03',
              amountPaisa: -1,
            ),
          ),
      throwsA(isA<SqliteException>()),
    );
  });

  test('duplicate weight day is rejected', () async {
    await db
        .into(db.weightEntries)
        .insert(WeightEntriesCompanion.insert(day: '2026-03-10', weightGrams: 70000));
    await expectLater(
      db
          .into(db.weightEntries)
          .insert(WeightEntriesCompanion.insert(day: '2026-03-10', weightGrams: 71000)),
      throwsA(isA<SqliteException>()),
    );
  });

  test('profile allows only id = 1', () async {
    await db
        .into(db.profile)
        .insert(ProfileCompanion.insert(id: const Value(1), name: const Value('Sira')));
    await expectLater(
      db
          .into(db.profile)
          .insert(ProfileCompanion.insert(id: const Value(2))),
      throwsA(isA<SqliteException>()),
    );
  });

  test('deleting a habit cascades to its logs', () async {
    final habitId = await addHabit();
    await db
        .into(db.habitLogs)
        .insert(
          HabitLogsCompanion.insert(
            habitId: habitId,
            day: '2026-03-10',
            value: 1,
            createdAt: 0,
          ),
        );
    await (db.delete(db.habits)..where((t) => t.id.equals(habitId))).go();
    final logs = await db.select(db.habitLogs).get();
    expect(logs, isEmpty);
  });

  test('deleting a referenced category is restricted', () async {
    final categoryId = await db
        .into(db.moneyCategories)
        .insert(
          MoneyCategoriesCompanion.insert(name: 'Food', kind: 'expense'),
        );
    await db
        .into(db.transactions)
        .insert(
          TransactionsCompanion.insert(
            day: '2026-03-10',
            amountPaisa: 100,
            kind: 'expense',
            categoryId: categoryId,
            createdAt: 0,
          ),
        );
    await expectLater(
      (db.delete(db.moneyCategories)..where((t) => t.id.equals(categoryId)))
          .go(),
      throwsA(isA<SqliteException>()),
    );
  });
}
