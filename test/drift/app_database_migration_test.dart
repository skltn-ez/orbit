import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/db/app_database.dart';

import 'generated/schema.dart/schema.dart' as generated;

/// Migration tests from day one. `generated/schema.dart` is produced by
/// `dart run drift_dev schema generate drift_schemas/app_database
/// test/drift/generated/schema.dart` after each schema change; bump
/// `schemaVersion` and add a step in `onUpgrade` for every new version.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late SchemaVerifier verifier;

  setUpAll(() {
    verifier = SchemaVerifier(generated.GeneratedHelper());
  });

  test('v1 baseline: schema matches generated entities and round-trips', () async {
    final schema = await verifier.schemaAt(1);
    final db = AppDatabase.test(schema.newConnection());
    addTearDown(db.close);

    await db
        .into(db.appMeta)
        .insert(AppMetaCompanion.insert(key: 'k', value: 'v'));
    final row = await (db.select(db.appMeta)
          ..where((t) => t.key.equals('k')))
        .getSingle();
    expect(row.value, 'v');

    // The live schema must match what drift generated.
    await db.validateDatabaseSchema();
  });

  test('fresh database opens at schemaVersion 8', () async {
    final db = AppDatabase.test(NativeDatabase.memory());
    addTearDown(db.close);
    expect(db.schemaVersion, 8);
    await db.customSelect('SELECT 1').get();
  });

  test('v2 schema matches generated entities', () async {
    final db = AppDatabase.test(NativeDatabase.memory());
    addTearDown(db.close);
    await db.validateDatabaseSchema();
    // Seeded categories exist on a fresh install too.
    final categories = await db.select(db.moneyCategories).get();
    expect(categories, hasLength(9));
  });

  test('v4 plan tables exist on a fresh database and start empty', () async {
    final db = AppDatabase.test(NativeDatabase.memory());
    addTearDown(db.close);
    await db.validateDatabaseSchema();
    expect(await db.select(db.planItems).get(), isEmpty);
    expect(await db.select(db.planEvents).get(), isEmpty);
  });

  test('v6 app_settings exists on a fresh database and starts empty',
      () async {
    final db = AppDatabase.test(NativeDatabase.memory());
    addTearDown(db.close);
    await db.validateDatabaseSchema();
    expect(await db.select(db.appSettings).get(), isEmpty);
  });

  test('v5 to-do and step tables exist on a fresh database and start empty',
      () async {
    final db = AppDatabase.test(NativeDatabase.memory());
    addTearDown(db.close);
    await db.validateDatabaseSchema();
    expect(await db.select(db.todos).get(), isEmpty);
    expect(await db.select(db.habitSteps).get(), isEmpty);
    expect(await db.select(db.habitStepLogs).get(), isEmpty);
  });

  test('v8 notes and focus tables exist on a fresh database and start empty',
      () async {
    final db = AppDatabase.test(NativeDatabase.memory());
    addTearDown(db.close);
    await db.validateDatabaseSchema();
    expect(await db.select(db.notes).get(), isEmpty);
    expect(await db.select(db.focusSessions).get(), isEmpty);
    // habits.focus_minutes exists and is null on a fresh habit.
    final habitId = await db
        .into(db.habits)
        .insert(
          HabitsCompanion.insert(name: 'Water', kind: 'check', createdAt: 1),
        );
    final habit = await (db.select(
      db.habits,
    )..where((t) => t.id.equals(habitId))).getSingle();
    expect(habit.focusMinutes, isNull);
  });
}
