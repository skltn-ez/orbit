// dart format width=80
// ignore_for_file: unused_local_variable, unused_import
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'generated/schema.dart';

import 'generated/schema_v1.dart' as v1;
import 'generated/schema_v2.dart' as v2;
import 'generated/schema_v3.dart' as v3;
import 'generated/schema_v4.dart' as v4;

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

  test('migration from v3 to v4 preserves every row, adds the plan tables',
      () async {
    // The v4 migration is additive: two new tables, no column touched. This
    // seeds REAL data in every v3 table and proves it all survives.
    await verifier.testWithDataIntegrity(
      oldVersion: 3,
      newVersion: 4,
      createOld: v3.DatabaseAtV3.new,
      createNew: v4.DatabaseAtV4.new,
      openTestedDatabase: AppDatabase.test,
      createItems: (batch, oldDb) {
        batch.insert(
          oldDb.appMeta,
          v3.AppMetaData(key: 'schema_marker', value: 'v3'),
        );
        batch.insert(
          oldDb.profile,
          v3.ProfileData(
            id: 1,
            name: 'Sira',
            heightCm: 170,
            birthYear: 2002,
            kcalTarget: 2000,
            proteinTargetG: 120,
            updatedAt: 1000,
          ),
        );
        batch.insert(
          oldDb.habits,
          v3.HabitsData(
            id: 1,
            name: 'Stretch',
            icon: 'activity',
            kind: 'count',
            target: 3,
            unit: 'sets',
            scheduleMask: 127,
            sortOrder: 2,
            createdAt: 1000,
            archivedAt: null,
          ),
        );
        batch.insert(
          oldDb.habitLogs,
          v3.HabitLogsData(
            id: 1,
            habitId: 1,
            day: '2026-03-10',
            value: 2,
            note: 'morning',
            createdAt: 2000,
          ),
        );
        batch.insert(
          oldDb.foodEntries,
          v3.FoodEntriesData(
            id: 1,
            day: '2026-03-10',
            meal: 'lunch',
            name: 'Dal bhat',
            kcal: 650,
            proteinG: 20,
            carbsG: 90,
            fatG: 12,
            createdAt: 3000,
          ),
        );
        batch.insert(
          oldDb.weightEntries,
          v3.WeightEntriesData(
            id: 1,
            day: '2026-03-10',
            weightGrams: 70000,
          ),
        );
        batch.insert(
          oldDb.moneyCategories,
          v3.MoneyCategoriesData(
            id: 1,
            name: 'Food',
            icon: 'utensils',
            kind: 'expense',
            sortOrder: 0,
            archivedAt: null,
          ),
        );
        batch.insert(
          oldDb.transactions,
          v3.TransactionsData(
            id: 1,
            day: '2026-03-10',
            amountPaisa: 25050,
            kind: 'expense',
            categoryId: 1,
            note: 'Tea',
            createdAt: 4000,
          ),
        );
        batch.insert(
          oldDb.monthlyBudgets,
          v3.MonthlyBudgetsData(month: '2026-03', amountPaisa: 2000000),
        );
        batch.insert(
          oldDb.categoryBudgets,
          v3.CategoryBudgetsData(
            month: '2026-03',
            categoryId: 1,
            amountPaisa: 500000,
          ),
        );
      },
      validateItems: (newDb) async {
        // ---- every v3 row is byte-for-byte unchanged ----
        final meta = await newDb.select(newDb.appMeta).getSingle();
        expect(meta.key, 'schema_marker');
        expect(meta.value, 'v3');

        final profile = await newDb.select(newDb.profile).getSingle();
        expect(profile.id, 1);
        expect(profile.name, 'Sira');
        expect(profile.heightCm, 170);
        expect(profile.birthYear, 2002);
        expect(profile.kcalTarget, 2000);
        expect(profile.proteinTargetG, 120);
        expect(profile.updatedAt, 1000);

        final habit = await newDb.select(newDb.habits).getSingle();
        expect(habit.id, 1);
        expect(habit.name, 'Stretch');
        expect(habit.icon, 'activity');
        expect(habit.kind, 'count');
        expect(habit.target, 3);
        expect(habit.unit, 'sets');
        expect(habit.scheduleMask, 127);
        expect(habit.sortOrder, 2);
        expect(habit.createdAt, 1000);
        expect(habit.archivedAt, isNull);

        final log = await newDb.select(newDb.habitLogs).getSingle();
        expect(log.id, 1);
        expect(log.habitId, 1);
        expect(log.day, '2026-03-10');
        expect(log.value, 2);
        expect(log.note, 'morning');
        expect(log.createdAt, 2000);

        final food = await newDb.select(newDb.foodEntries).getSingle();
        expect(food.id, 1);
        expect(food.meal, 'lunch');
        expect(food.name, 'Dal bhat');
        expect(food.kcal, 650);
        expect(food.proteinG, 20);
        expect(food.carbsG, 90);
        expect(food.fatG, 12);
        expect(food.createdAt, 3000);

        final weight = await newDb.select(newDb.weightEntries).getSingle();
        expect(weight.day, '2026-03-10');
        expect(weight.weightGrams, 70000);

        final category = await newDb.select(newDb.moneyCategories).getSingle();
        expect(category.id, 1);
        expect(category.name, 'Food');
        expect(category.icon, 'utensils');
        expect(category.kind, 'expense');
        expect(category.sortOrder, 0);
        expect(category.archivedAt, isNull);

        final txn = await newDb.select(newDb.transactions).getSingle();
        expect(txn.id, 1);
        expect(txn.day, '2026-03-10');
        expect(txn.amountPaisa, 25050);
        expect(txn.kind, 'expense');
        expect(txn.categoryId, 1);
        expect(txn.note, 'Tea');
        expect(txn.createdAt, 4000);

        final monthly = await newDb.select(newDb.monthlyBudgets).getSingle();
        expect(monthly.month, '2026-03');
        expect(monthly.amountPaisa, 2000000);

        final catBudget = await newDb.select(newDb.categoryBudgets).getSingle();
        expect(catBudget.month, '2026-03');
        expect(catBudget.categoryId, 1);
        expect(catBudget.amountPaisa, 500000);

        // ---- the new v4 tables exist and start empty ----
        expect(await newDb.select(newDb.planItems).get(), isEmpty);
        expect(await newDb.select(newDb.planEvents).get(), isEmpty);

        // ---- the new tables are usable right after the upgrade ----
        await newDb
            .into(newDb.planItems)
            .insert(
              v4.PlanItemsCompanion.insert(
                name: 'DBMS',
                kind: 'class',
                weekdayMask: const Value(65),
                startMinute: 600,
                endMinute: 690,
                createdAt: 5000,
              ),
            );
        await newDb
            .into(newDb.planEvents)
            .insert(
              v4.PlanEventsCompanion.insert(
                name: 'Database exam',
                kind: 'exam',
                day: '2026-03-11',
                startMinute: 540,
                endMinute: 660,
                createdAt: 5000,
              ),
            );
        expect(await newDb.select(newDb.planItems).get(), hasLength(1));
        expect(await newDb.select(newDb.planEvents).get(), hasLength(1));
      },
    );
  });
}
