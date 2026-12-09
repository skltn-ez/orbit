import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';
part 'tables.dart';

@DriftDatabase(
  tables: [
    AppMeta,
    Habits,
    HabitLogs,
    Profile,
    WeightEntries,
    FoodEntries,
    MoneyCategories,
    Transactions,
    MonthlyBudgets,
    CategoryBudgets,
    PlanItems,
    PlanEvents,
    Todos,
    HabitSteps,
    HabitStepLogs,
    AppSettings,
  ],
)
class AppDatabase extends _$AppDatabase {
  /// Production constructor — opens the on-device SQLite database.
  AppDatabase() : super(driftDatabase(name: 'orbit'));

  /// Test constructor — pass e.g. `NativeDatabase.memory()`.
  AppDatabase.test(super.executor);

  @override
  int get schemaVersion => 6;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await _seedDefaultMoneyCategories();
    },
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        // v1 had only app_meta; create every other table, then indexes.
        final entities = allSchemaEntities.toList();
        for (final e in entities.whereType<TableInfo>()) {
          // app_meta exists since v1; category_budgets is created by the
          // v3 step below, the plan tables by the v4 step and the to-do /
          // step tables by the v5 step and app_settings by the v6 step, so
          // a v1->v6 upgrade doesn't create them twice.
          if (e.actualTableName != appMeta.actualTableName &&
              e.actualTableName != categoryBudgets.actualTableName &&
              e.actualTableName != planItems.actualTableName &&
              e.actualTableName != planEvents.actualTableName &&
              e.actualTableName != todos.actualTableName &&
              e.actualTableName != habitSteps.actualTableName &&
              e.actualTableName != habitStepLogs.actualTableName &&
              e.actualTableName != appSettings.actualTableName) {
            await m.createTable(e);
          }
        }
        for (final e in entities.where((e) => e is! TableInfo)) {
          // The category_budgets and plan indexes are created by the later
          // steps below — those tables don't exist yet at this point.
          if (identical(e, idxCategoryBudgetsMonth)) continue;
          if (identical(e, idxPlanItemsArchived)) continue;
          if (identical(e, idxPlanEventsDay)) continue;
          if (identical(e, idxTodosDoneAt)) continue;
          if (identical(e, idxTodosDueDay)) continue;
          if (identical(e, idxHabitStepsHabit)) continue;
          if (identical(e, idxHabitStepLogsHabitDay)) continue;
          await m.create(e);
        }
        await _seedDefaultMoneyCategories();
      }
      if (from < 3 && to >= 3) {
        // v3 adds per-category monthly budgets (additive only).
        await m.createTable(categoryBudgets);
        await m.create(idxCategoryBudgetsMonth);
      }
      if (from < 4 && to >= 4) {
        // v4 adds the Plan tables (additive only — nothing existing is
        // altered, so every v3 row survives untouched).
        await m.createTable(planItems);
        await m.create(idxPlanItemsArchived);
        await m.createTable(planEvents);
        await m.create(idxPlanEventsDay);
      }
      if (from < 5 && to >= 5) {
        // v5 adds to-dos and habit steps (additive only — every existing
        // table is untouched, so all v4 rows survive as they are).
        await m.createTable(todos);
        await m.create(idxTodosDoneAt);
        await m.create(idxTodosDueDay);
        await m.createTable(habitSteps);
        await m.create(idxHabitStepsHabit);
        await m.createTable(habitStepLogs);
        await m.create(idxHabitStepLogsHabitDay);
      }
      if (from < 6 && to >= 6) {
        // v6 adds app_settings (additive only — the Appearance theme lives
        // here so a backup carries it).
        await m.createTable(appSettings);
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  Future<void> _seedDefaultMoneyCategories() {
    const expenseSeeds = [
      ('Food', 'utensils'),
      ('Transport', 'car'),
      ('Bills', 'receipt'),
      ('Shopping', 'shopping-bag'),
      ('Health', 'heart-pulse'),
      ('Education', 'graduation-cap'),
      ('Other', 'tag'),
    ];
    const incomeSeeds = [
      ('Salary/Tuition', 'banknote'),
      ('Other', 'circle-plus'),
    ];
    return batch((b) {
      var order = 0;
      for (final (name, icon) in expenseSeeds) {
        b.insert(
          moneyCategories,
          MoneyCategoriesCompanion.insert(
            name: name,
            icon: Value(icon),
            kind: 'expense',
            sortOrder: Value(order++),
          ),
        );
      }
      order = 0;
      for (final (name, icon) in incomeSeeds) {
        b.insert(
          moneyCategories,
          MoneyCategoriesCompanion.insert(
            name: name,
            icon: Value(icon),
            kind: 'income',
            sortOrder: Value(order++),
          ),
        );
      }
    });
  }
}
