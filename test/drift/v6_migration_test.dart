// dart format width=80
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/db/app_database.dart';

import 'app_database/generated/schema.dart';
import 'app_database/generated/schema_v5.dart' as v5;
import 'app_database/generated/schema_v6.dart' as v6;

/// Schema v6 is additive: one new table (`app_settings`). This seeds a REAL
/// row in every v5 table and proves it all survives, then uses the new table.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;

  setUpAll(() {
    verifier = SchemaVerifier(GeneratedHelper());
  });

  test('migration from v5 to v6 keeps every row, adds app_settings',
      () async {
    await verifier.testWithDataIntegrity(
      oldVersion: 5,
      newVersion: 6,
      createOld: v5.DatabaseAtV5.new,
      createNew: v6.DatabaseAtV6.new,
      openTestedDatabase: AppDatabase.test,
      createItems: (batch, oldDb) {
        batch.insert(
          oldDb.appMeta,
          v5.AppMetaData(key: 'schema_marker', value: 'v5'),
        );
        batch.insert(
          oldDb.profile,
          v5.ProfileData(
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
          v5.HabitsData(
            id: 1,
            name: 'Water',
            icon: 'glass-water',
            kind: 'count',
            target: 8,
            unit: 'glasses',
            scheduleMask: 127,
            sortOrder: 0,
            createdAt: 1000,
            archivedAt: null,
          ),
        );
        batch.insert(
          oldDb.habitLogs,
          v5.HabitLogsData(
            id: 1,
            habitId: 1,
            day: '2026-03-10',
            value: 6,
            note: 'morning',
            createdAt: 2000,
          ),
        );
        batch.insert(
          oldDb.foodEntries,
          v5.FoodEntriesData(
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
          v5.WeightEntriesData(
            id: 1,
            day: '2026-03-10',
            weightGrams: 70000,
          ),
        );
        batch.insert(
          oldDb.moneyCategories,
          v5.MoneyCategoriesData(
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
          v5.TransactionsData(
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
          v5.MonthlyBudgetsData(month: '2026-03', amountPaisa: 2000000),
        );
        batch.insert(
          oldDb.categoryBudgets,
          v5.CategoryBudgetsData(
            month: '2026-03',
            categoryId: 1,
            amountPaisa: 500000,
          ),
        );
        batch.insert(
          oldDb.planItems,
          v5.PlanItemsData(
            id: 1,
            name: 'DBMS',
            kind: 'class',
            weekdayMask: 65,
            startMinute: 600,
            endMinute: 690,
            location: 'Room 204',
            note: null,
            validFrom: '2026-01-05',
            validUntil: '2026-05-29',
            createdAt: 5000,
            archivedAt: null,
            sortOrder: 0,
          ),
        );
        batch.insert(
          oldDb.planEvents,
          v5.PlanEventsData(
            id: 1,
            name: 'Database exam',
            kind: 'exam',
            day: '2026-03-11',
            startMinute: 540,
            endMinute: 660,
            location: null,
            note: 'Hall B',
            createdAt: 5000,
          ),
        );
        batch.insert(
          oldDb.todos,
          v5.TodosData(
            id: 1,
            title: 'Pay the bill',
            dueDay: '2026-03-12',
            doneAt: null,
            createdAt: 6000,
            sortOrder: 0,
          ),
        );
        batch.insert(
          oldDb.habitSteps,
          v5.HabitStepsData(
            id: 1,
            habitId: 1,
            title: 'Fill the bottle',
            sortOrder: 0,
            archivedAt: null,
          ),
        );
        batch.insert(
          oldDb.habitStepLogs,
          v5.HabitStepLogsData(
            id: 1,
            stepId: 1,
            habitId: 1,
            day: '2026-03-10',
            createdAt: 6000,
          ),
        );
      },
      validateItems: (newDb) async {
        // ---- every v5 row is unchanged ----
        expect((await newDb.select(newDb.appMeta).getSingle()).value, 'v5');
        expect((await newDb.select(newDb.profile).getSingle()).name, 'Sira');
        final habit = await newDb.select(newDb.habits).getSingle();
        expect(habit.name, 'Water');
        expect(habit.target, 8);
        final log = await newDb.select(newDb.habitLogs).getSingle();
        expect(log.value, 6);
        expect(log.note, 'morning');
        expect((await newDb.select(newDb.foodEntries).getSingle()).kcal, 650);
        expect(
          (await newDb.select(newDb.weightEntries).getSingle()).weightGrams,
          70000,
        );
        expect(
          (await newDb.select(newDb.moneyCategories).getSingle()).name,
          'Food',
        );
        expect(
          (await newDb.select(newDb.transactions).getSingle()).amountPaisa,
          25050,
        );
        expect(
          (await newDb.select(newDb.monthlyBudgets).getSingle()).amountPaisa,
          2000000,
        );
        expect(
          (await newDb.select(newDb.categoryBudgets).getSingle()).amountPaisa,
          500000,
        );
        expect((await newDb.select(newDb.planItems).getSingle()).name, 'DBMS');
        expect(
          (await newDb.select(newDb.planEvents).getSingle()).note,
          'Hall B',
        );
        expect(
          (await newDb.select(newDb.todos).getSingle()).title,
          'Pay the bill',
        );
        expect(
          (await newDb.select(newDb.habitSteps).getSingle()).title,
          'Fill the bottle',
        );
        expect(
          (await newDb.select(newDb.habitStepLogs).getSingle()).stepId,
          1,
        );

        // ---- app_settings exists and starts empty ----
        expect(await newDb.select(newDb.appSettings).get(), isEmpty);

        // ---- and is usable right after the upgrade ----
        await newDb
            .into(newDb.appSettings)
            .insert(
              v6.AppSettingsCompanion.insert(
                key: 'theme.preset',
                value: 'nord',
              ),
            );
        final settings = await newDb.select(newDb.appSettings).getSingle();
        expect(settings.key, 'theme.preset');
        expect(settings.value, 'nord');

        // The key is the primary key: a second row with the same key fails.
        await expectLater(
          newDb
              .into(newDb.appSettings)
              .insert(
                v6.AppSettingsCompanion.insert(
                  key: 'theme.preset',
                  value: 'gruvbox',
                ),
              ),
          throwsA(anything),
        );
      },
    );
  });
}
