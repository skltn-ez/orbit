// dart format width=80
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/db/app_database.dart';

import 'app_database/generated/schema.dart';
import 'app_database/generated/schema_v7.dart' as v7;
import 'app_database/generated/schema_v8.dart' as v8;

/// Schema v8 is additive: `habits.focus_minutes` plus the new `notes` and
/// `focus_sessions` tables. This seeds a REAL v7 dataset — habits (one
/// with an icon, one paused with both bounds, one steps habit), logs,
/// food, weight, money, budgets, plan rows, to-dos and app settings — and
/// proves every row survives byte-for-byte with `focus_minutes` null and
/// the new tables present but empty.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;

  setUpAll(() {
    verifier = SchemaVerifier(GeneratedHelper());
  });

  test('migration from v7 to v8 keeps every row, new tables start empty',
      () async {
    await verifier.testWithDataIntegrity(
      oldVersion: 7,
      newVersion: 8,
      createOld: v7.DatabaseAtV7.new,
      createNew: v8.DatabaseAtV8.new,
      openTestedDatabase: AppDatabase.test,
      createItems: (batch, oldDb) {
        batch.insert(
          oldDb.appMeta,
          v7.AppMetaData(key: 'schema_marker', value: 'v7'),
        );
        batch.insert(
          oldDb.profile,
          v7.ProfileData(
            id: 1,
            name: 'Owner',
            heightCm: 178,
            birthYear: 2004,
            kcalTarget: 2400,
            proteinTargetG: 140,
            updatedAt: 900,
          ),
        );
        // Habit 1: a count habit with an icon (icon predates v8 — must be
        // left untouched).
        batch.insert(
          oldDb.habits,
          v7.HabitsData(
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
        // Habit 2: paused with BOTH bounds set.
        batch.insert(
          oldDb.habits,
          v7.HabitsData(
            id: 2,
            name: 'Read',
            icon: null,
            kind: 'check',
            target: null,
            unit: null,
            scheduleMask: 31,
            sortOrder: 1,
            createdAt: 1100,
            archivedAt: null,
            pausedFrom: '2026-03-11',
            pausedUntil: '2026-03-20',
          ),
        );
        // Habit 3: a steps habit (kind 'count' + habit_steps rows).
        batch.insert(
          oldDb.habits,
          v7.HabitsData(
            id: 3,
            name: 'Walk',
            icon: 'footprints',
            kind: 'count',
            target: 2,
            unit: null,
            scheduleMask: 127,
            sortOrder: 2,
            createdAt: 1200,
            archivedAt: 1300,
          ),
        );
        batch.insert(
          oldDb.habitLogs,
          v7.HabitLogsData(
            id: 1,
            habitId: 1,
            day: '2026-03-10',
            value: 6,
            note: 'morning',
            createdAt: 2000,
          ),
        );
        batch.insert(
          oldDb.habitLogs,
          v7.HabitLogsData(
            id: 2,
            habitId: 3,
            day: '2026-03-10',
            value: 1,
            note: null,
            createdAt: 2100,
          ),
        );
        batch.insert(
          oldDb.habitSteps,
          v7.HabitStepsData(
            id: 1,
            habitId: 3,
            title: 'Morning walk',
            sortOrder: 0,
            archivedAt: null,
          ),
        );
        batch.insert(
          oldDb.habitSteps,
          v7.HabitStepsData(
            id: 2,
            habitId: 3,
            title: 'Evening walk',
            sortOrder: 1,
            archivedAt: null,
          ),
        );
        batch.insert(
          oldDb.habitStepLogs,
          v7.HabitStepLogsData(
            id: 1,
            stepId: 1,
            habitId: 3,
            day: '2026-03-10',
            createdAt: 2200,
          ),
        );
        batch.insert(
          oldDb.foodEntries,
          v7.FoodEntriesData(
            id: 1,
            day: '2026-03-10',
            meal: 'lunch',
            name: 'Dal bhat',
            kcal: 650,
            proteinG: 30,
            carbsG: 80,
            fatG: 20,
            createdAt: 3000,
          ),
        );
        batch.insert(
          oldDb.weightEntries,
          v7.WeightEntriesData(
            id: 1,
            day: '2026-03-10',
            weightGrams: 72000,
          ),
        );
        batch.insert(
          oldDb.moneyCategories,
          v7.MoneyCategoriesData(
            id: 1,
            name: 'Food',
            icon: 'utensils',
            kind: 'expense',
            sortOrder: 0,
            archivedAt: null,
          ),
        );
        batch.insert(
          oldDb.moneyCategories,
          v7.MoneyCategoriesData(
            id: 2,
            name: 'Salary',
            icon: 'banknote',
            kind: 'income',
            sortOrder: 0,
            archivedAt: null,
          ),
        );
        batch.insert(
          oldDb.transactions,
          v7.TransactionsData(
            id: 1,
            day: '2026-03-10',
            amountPaisa: 12550,
            kind: 'expense',
            categoryId: 1,
            note: 'lunch',
            createdAt: 4000,
          ),
        );
        batch.insert(
          oldDb.transactions,
          v7.TransactionsData(
            id: 2,
            day: '2026-03-11',
            amountPaisa: 850000,
            kind: 'income',
            categoryId: 2,
            note: null,
            createdAt: 4100,
          ),
        );
        batch.insert(
          oldDb.monthlyBudgets,
          v7.MonthlyBudgetsData(month: '2026-03', amountPaisa: 3000000),
        );
        batch.insert(
          oldDb.categoryBudgets,
          v7.CategoryBudgetsData(
            month: '2026-03',
            categoryId: 1,
            amountPaisa: 1500000,
          ),
        );
        batch.insert(
          oldDb.planItems,
          v7.PlanItemsData(
            id: 1,
            name: 'Gym',
            kind: 'training',
            weekdayMask: 33,
            startMinute: 1095,
            endMinute: 1155,
            location: 'Home',
            note: null,
            validFrom: null,
            validUntil: null,
            createdAt: 5000,
            archivedAt: null,
            sortOrder: 0,
          ),
        );
        batch.insert(
          oldDb.planEvents,
          v7.PlanEventsData(
            id: 1,
            name: 'Exam',
            kind: 'exam',
            day: '2026-03-11',
            startMinute: 540,
            endMinute: 660,
            location: 'Hall',
            note: null,
            createdAt: 5000,
          ),
        );
        // One open and one done to-do.
        batch.insert(
          oldDb.todos,
          v7.TodosData(
            id: 1,
            title: 'Pay the bill',
            dueDay: '2026-03-12',
            doneAt: null,
            createdAt: 6000,
            sortOrder: 0,
          ),
        );
        batch.insert(
          oldDb.todos,
          v7.TodosData(
            id: 2,
            title: 'Call mom',
            dueDay: null,
            doneAt: 6100,
            createdAt: 6050,
            sortOrder: 1,
          ),
        );
        batch.insert(
          oldDb.appSettings,
          v7.AppSettingsData(key: 'theme.preset', value: 'nord'),
        );
        batch.insert(
          oldDb.appSettings,
          v7.AppSettingsData(key: 'update.lastCheck', value: '1700000000000'),
        );
      },
      validateItems: (newDb) async {
        // ---- every v7 row survives unchanged ----
        final meta = await newDb.select(newDb.appMeta).getSingle();
        expect(meta.value, 'v7');

        final profile = await newDb.select(newDb.profile).getSingle();
        expect(profile.name, 'Owner');
        expect(profile.kcalTarget, 2400);

        final habits = await newDb.select(newDb.habits).get();
        expect(habits, hasLength(3));
        final water = habits.singleWhere((h) => h.name == 'Water');
        expect(water.icon, 'glass-water'); // icon predates v8, untouched
        expect(water.kind, 'count');
        expect(water.target, 8);
        expect(water.unit, 'glasses');
        final read = habits.singleWhere((h) => h.name == 'Read');
        expect(read.pausedFrom, '2026-03-11');
        expect(read.pausedUntil, '2026-03-20');
        final walk = habits.singleWhere((h) => h.name == 'Walk');
        expect(walk.archivedAt, 1300);
        // The new column exists and is null on every migrated row.
        for (final habit in habits) {
          expect(habit.focusMinutes, isNull);
        }

        final logs = await newDb.select(newDb.habitLogs).get();
        expect(logs, hasLength(2));
        expect(logs.singleWhere((l) => l.id == 1).note, 'morning');
        expect(logs.singleWhere((l) => l.id == 2).value, 1);

        final steps = await newDb.select(newDb.habitSteps).get();
        expect(steps.map((s) => s.title), [
          'Morning walk',
          'Evening walk',
        ]);
        expect(await newDb.select(newDb.habitStepLogs).get(), hasLength(1));

        final food = await newDb.select(newDb.foodEntries).getSingle();
        expect(food.name, 'Dal bhat');
        expect(food.kcal, 650);
        expect(food.proteinG, 30);

        final weight = await newDb.select(newDb.weightEntries).getSingle();
        expect(weight.weightGrams, 72000);

        final categories = await newDb.select(newDb.moneyCategories).get();
        expect(categories.map((c) => c.name), ['Food', 'Salary']);
        final txns = await newDb.select(newDb.transactions).get();
        expect(txns, hasLength(2));
        expect(txns.singleWhere((t) => t.id == 1).amountPaisa, 12550);
        expect(txns.singleWhere((t) => t.id == 2).kind, 'income');

        final monthly = await newDb.select(newDb.monthlyBudgets).getSingle();
        expect(monthly.amountPaisa, 3000000);
        final catBudget = await newDb.select(newDb.categoryBudgets).getSingle();
        expect(catBudget.amountPaisa, 1500000);

        final item = await newDb.select(newDb.planItems).getSingle();
        expect(item.name, 'Gym');
        expect(item.weekdayMask, 33);
        final event = await newDb.select(newDb.planEvents).getSingle();
        expect(event.name, 'Exam');
        expect(event.day, '2026-03-11');

        final todos = await newDb.select(newDb.todos).get();
        expect(todos, hasLength(2));
        expect(todos.singleWhere((t) => t.id == 1).doneAt, isNull);
        expect(todos.singleWhere((t) => t.id == 2).doneAt, 6100);

        final settings = await newDb.select(newDb.appSettings).get();
        expect(settings, hasLength(2));
        expect(
          settings.singleWhere((s) => s.key == 'theme.preset').value,
          'nord',
        );
        expect(
          settings.singleWhere((s) => s.key == 'update.lastCheck').value,
          '1700000000000',
        );

        // ---- the new v8 tables exist and start empty ----
        expect(await newDb.select(newDb.notes).get(), isEmpty);
        expect(await newDb.select(newDb.focusSessions).get(), isEmpty);

        // ---- and they are usable right after the upgrade ----
        final noteId = await newDb
            .into(newDb.notes)
            .insert(
              v8.NotesCompanion.insert(
                createdAt: 7000,
                updatedAt: 7000,
                title: const Value('Idea'),
                body: const Value('body'),
                habitId: const Value(1),
                dayKey: const Value('2026-03-10'),
              ),
            );
        expect(noteId, greaterThan(0));
        final sessionId = await newDb
            .into(newDb.focusSessions)
            .insert(
              v8.FocusSessionsCompanion.insert(
                startedAt: 7000,
                endedAt: const Value(9400),
                plannedMin: const Value(25),
                mode: 'timer',
                habitId: const Value(1),
              ),
            );
        expect(sessionId, greaterThan(0));
        expect(await newDb.select(newDb.notes).get(), hasLength(1));
        expect(await newDb.select(newDb.focusSessions).get(), hasLength(1));
      },
    );
  });

  test('every older schema validates against v8', () async {
    for (var v = 1; v < 8; v++) {
      final schema = await verifier.schemaAt(v);
      final db = AppDatabase.test(schema.newConnection());
      await verifier.migrateAndValidate(db, 8);
      await db.validateDatabaseSchema();
      await db.close();
    }
  });

  test('deleting a habit nulls note and focus habit_id (SET NULL)',
      () async {
    final db = AppDatabase.test(NativeDatabase.memory());
    addTearDown(db.close);

    final habitId = await db
        .into(db.habits)
        .insert(
          HabitsCompanion.insert(
            name: 'Water',
            kind: 'check',
            createdAt: 1000,
          ),
        );
    final noteId = await db
        .into(db.notes)
        .insert(
          NotesCompanion.insert(
            createdAt: 1000,
            updatedAt: 1000,
            habitId: Value(habitId),
          ),
        );
    final sessionId = await db
        .into(db.focusSessions)
        .insert(
          FocusSessionsCompanion.insert(
            startedAt: 1000,
            mode: 'flowtime',
            habitId: Value(habitId),
          ),
        );

    await (db.delete(db.habits)..where((t) => t.id.equals(habitId))).go();

    final note = await (db.select(
      db.notes,
    )..where((t) => t.id.equals(noteId))).getSingle();
    expect(note.habitId, isNull);
    final session = await (db.select(
      db.focusSessions,
    )..where((t) => t.id.equals(sessionId))).getSingle();
    expect(session.habitId, isNull);
  });

  test('CHECK constraints reject bad pinned and mode values', () async {
    final db = AppDatabase.test(NativeDatabase.memory());
    addTearDown(db.close);

    await expectLater(
      db.into(db.notes).insert(
            NotesCompanion.insert(
              createdAt: 1000,
              updatedAt: 1000,
              pinned: const Value(2),
            ),
          ),
      throwsA(anything),
    );
    await expectLater(
      db.into(db.focusSessions).insert(
            FocusSessionsCompanion.insert(
              startedAt: 1000,
              mode: 'x',
            ),
          ),
      throwsA(anything),
    );
    // completed is bool-shaped too.
    await expectLater(
      db.into(db.focusSessions).insert(
            FocusSessionsCompanion.insert(
              startedAt: 1000,
              mode: 'timer',
              completed: const Value(2),
            ),
          ),
      throwsA(anything),
    );
  });
}
