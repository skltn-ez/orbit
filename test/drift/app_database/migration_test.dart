// dart format width=80
// ignore_for_file: unused_local_variable, unused_import
import 'package:drift/drift.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'generated/schema.dart';

import 'generated/schema_v1.dart' as v1;
import 'generated/schema_v2.dart' as v2;
import 'generated/schema_v3.dart' as v3;

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;

  setUpAll(() {
    verifier = SchemaVerifier(GeneratedHelper());
  });

  group('simple database migrations', () {
    // These simple tests verify all possible schema updates with a simple (no
    // data) migration. This is a quick way to ensure that written database
    // migrations properly alter the schema.
    const versions = GeneratedHelper.versions;
    for (final (i, fromVersion) in versions.indexed) {
      group('from $fromVersion', () {
        for (final toVersion in versions.skip(i + 1)) {
          test('to $toVersion', () async {
            final schema = await verifier.schemaAt(fromVersion);
            final db = AppDatabase.test(schema.newConnection());
            await verifier.migrateAndValidate(db, toVersion);
            await db.close();
          });
        }
      });
    }
  });

  // The following template shows how to write tests ensuring your migrations
  // preserve existing data.
  // Testing this can be useful for migrations that change existing columns
  // (e.g. by alterating their type or constraints). Migrations that only add
  // tables or columns typically don't need these advanced tests. For more
  // information, see https://drift.simonbinder.eu/migrations/tests/#verifying-data-integrity
  test('migration from v1 to v2 preserves app_meta and seeds categories', () async {
    final oldAppMetaData = [
      v1.AppMetaData(key: 'schema_marker', value: 'v1'),
    ];
    final expectedNewAppMetaData = [
      v2.AppMetaData(key: 'schema_marker', value: 'v1'),
    ];

    await verifier.testWithDataIntegrity(
      oldVersion: 1,
      newVersion: 2,
      createOld: v1.DatabaseAtV1.new,
      createNew: v2.DatabaseAtV2.new,
      openTestedDatabase: AppDatabase.test,
      createItems: (batch, oldDb) {
        batch.insertAll(oldDb.appMeta, oldAppMetaData);
      },
      validateItems: (newDb) async {
        expect(
          expectedNewAppMetaData,
          await newDb.select(newDb.appMeta).get(),
        );
        // The migration seeds the default money categories.
        final categories = await newDb.select(newDb.moneyCategories).get();
        expect(categories, hasLength(9));
        expect(
          categories.where((c) => c.kind == 'expense'),
          hasLength(7),
        );
        expect(
          categories.where((c) => c.kind == 'income'),
          hasLength(2),
        );
      },
    );
  });

  test('migration from v2 to v3 preserves all data, adds category_budgets',
      () async {
    await verifier.testWithDataIntegrity(
      oldVersion: 2,
      newVersion: 3,
      createOld: v2.DatabaseAtV2.new,
      createNew: v3.DatabaseAtV3.new,
      openTestedDatabase: AppDatabase.test,
      createItems: (batch, oldDb) {
        batch.insert(
          oldDb.moneyCategories,
          v2.MoneyCategoriesCompanion.insert(
            id: const Value(1),
            name: 'Food',
            kind: 'expense',
          ),
        );
        batch.insert(
          oldDb.habits,
          v2.HabitsCompanion.insert(
            id: const Value(1),
            name: 'Stretch',
            kind: 'check',
            createdAt: 1000,
          ),
        );
        batch.insert(
          oldDb.habitLogs,
          v2.HabitLogsCompanion.insert(
            habitId: 1,
            day: '2026-03-10',
            value: 1,
            createdAt: 1000,
          ),
        );
        batch.insert(
          oldDb.weightEntries,
          v2.WeightEntriesCompanion.insert(
            day: '2026-03-10',
            weightGrams: 70000,
          ),
        );
        batch.insert(
          oldDb.foodEntries,
          v2.FoodEntriesCompanion.insert(
            day: '2026-03-10',
            meal: 'lunch',
            name: 'Dal bhat',
            kcal: 650,
            createdAt: 1000,
          ),
        );
        batch.insert(
          oldDb.transactions,
          v2.TransactionsCompanion.insert(
            day: '2026-03-10',
            amountPaisa: 25050,
            kind: 'expense',
            categoryId: 1,
            note: const Value('Tea'),
            createdAt: 1000,
          ),
        );
        batch.insert(
          oldDb.monthlyBudgets,
          v2.MonthlyBudgetsCompanion.insert(
            month: '2026-03',
            amountPaisa: 2000000,
          ),
        );
      },
      validateItems: (newDb) async {
        // Every v2 row survives untouched.
        expect(await newDb.select(newDb.habits).get(), hasLength(1));
        expect(await newDb.select(newDb.habitLogs).get(), hasLength(1));
        expect(await newDb.select(newDb.weightEntries).get(), hasLength(1));
        expect(await newDb.select(newDb.foodEntries).get(), hasLength(1));
        final txns = await newDb.select(newDb.transactions).get();
        expect(txns, hasLength(1));
        expect(txns.single.amountPaisa, 25050);
        expect(txns.single.note, 'Tea');
        final budgets = await newDb.select(newDb.monthlyBudgets).get();
        expect(budgets, hasLength(1));
        expect(budgets.single.amountPaisa, 2000000);
        // The new v3 table exists and starts empty.
        expect(await newDb.select(newDb.categoryBudgets).get(), isEmpty);
      },
    );
  });
}
