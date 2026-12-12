import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/features/backup/data/backup_files.dart';
import 'package:orbit/features/backup/data/backup_service.dart';
import 'package:orbit/features/backup/providers/backup_providers.dart';
import 'package:path/path.dart' as p;

import '../../drift/generated/schema.dart/schema.dart' as generated;

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late Directory tempDir;
  late File dbFile;
  late AppDatabase db;
  AppDatabase? reopened;
  var reopenCalls = 0;
  var failNextReopen = false;
  var safetyStamp = 1700000000000;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('orbit_backup_test');
    dbFile = File(p.join(tempDir.path, 'orbit.sqlite'));
    db = AppDatabase.test(NativeDatabase(dbFile));
    reopenCalls = 0;
    failNextReopen = false;
    safetyStamp = 1700000000000;
  });

  tearDown(() async {
    for (final d in [db, ?reopened]) {
      try {
        await d.close();
      } on Object {
        // Already closed by a restore — fine.
      }
    }
    reopened = null;
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  BackupService makeService() => BackupService(
    documentsDirectory: tempDir,
    databaseFileName: 'orbit.sqlite',
    schemaVersion: 8,
    nowMs: () => safetyStamp += 1000,
    reopenDatabase: () async {
      reopenCalls++;
      if (failNextReopen) {
        failNextReopen = false;
        throw StateError('simulated reopen failure');
      }
      final next = AppDatabase.test(NativeDatabase(dbFile));
      await next.customSelect('SELECT 1').get();
      reopened = next;
    },
  );

  Directory safetyDir() => Directory(p.join(tempDir.path, 'safety'));

  Future<List<File>> safetyCopies() async {
    final dir = safetyDir();
    if (!await dir.exists()) return const [];
    final out = <File>[];
    await for (final entity in dir.list()) {
      if (entity is File &&
          p.basename(entity.path).startsWith('orbit-before-restore-')) {
        out.add(entity);
      }
    }
    return out;
  }

  /// Inserts one row into every user table. Categories are seeded by drift's
  /// onCreate and left alone.
  Future<void> seedAll(AppDatabase d) async {
    final categoryId = (await d
            .customSelect(
              "SELECT id FROM money_categories WHERE kind = 'expense' LIMIT 1",
            )
            .getSingle())
        .data['id'] as int;

    await d.customStatement(
      "INSERT INTO habits (name, icon, kind, target, unit, schedule_mask, "
      "sort_order, created_at) VALUES ('Water', 'glass-water', 'count', 8, "
      "'glasses', 127, 0, 1700000000000)",
    );
    await d.customStatement(
      "INSERT INTO habit_logs (habit_id, day, value, note, created_at) "
      "VALUES (1, '2026-03-10', 6, 'morning', 1700000000000)",
    );
    await d.customStatement(
      "INSERT INTO profile (id, name, height_cm, birth_year, kcal_target, "
      "protein_target_g, updated_at) VALUES (1, 'Owner', 178.0, 2004, "
      "2400, 140, 1700000000000)",
    );
    await d.customStatement(
      "INSERT INTO weight_entries (day, weight_grams) "
      "VALUES ('2026-03-10', 72000)",
    );
    await d.customStatement(
      "INSERT INTO food_entries (day, meal, name, kcal, protein_g, carbs_g, "
      "fat_g, created_at) VALUES ('2026-03-10', 'lunch', 'Dal bhat', 650, "
      "30.0, 80.0, 20.0, 1700000000000)",
    );
    await d.customStatement(
      'INSERT INTO transactions (day, amount_paisa, kind, category_id, '
      "note, created_at) VALUES ('2026-03-10', 12550, 'expense', "
      '$categoryId, \'lunch\', 1700000000000)',
    );
    await d.customStatement(
      "INSERT INTO monthly_budgets (month, amount_paisa) "
      "VALUES ('2026-03', 3000000)",
    );
    await d.customStatement(
      'INSERT INTO category_budgets (month, category_id, amount_paisa) '
      "VALUES ('2026-03', $categoryId, 1500000)",
    );
    await d.customStatement(
      "INSERT INTO plan_items (name, kind, weekday_mask, start_minute, "
      "end_minute, location, note, created_at, sort_order) VALUES ('Gym', "
      "'training', 21, 1095, 1155, 'Home', NULL, 1700000000000, 0)",
    );
    await d.customStatement(
      "INSERT INTO plan_events (name, kind, day, start_minute, end_minute, "
      "location, note, created_at) VALUES ('Exam', 'exam', '2026-03-11', "
      "540, 660, 'Hall', NULL, 1700000000000)",
    );
    // v5: a to-do and a steps habit with two checked steps.
    await d.customStatement(
      "INSERT INTO todos (title, due_day, done_at, created_at, sort_order) "
      "VALUES ('Pay the bill', '2026-03-12', NULL, 1700000000000, 0)",
    );
    await d.customStatement(
      "INSERT INTO habit_steps (habit_id, title, sort_order, archived_at) "
      "VALUES (1, 'Fill the bottle', 0, NULL)",
    );
    await d.customStatement(
      "INSERT INTO habit_steps (habit_id, title, sort_order, archived_at) "
      "VALUES (1, 'Drink it', 1, NULL)",
    );
    await d.customStatement(
      "INSERT INTO habit_step_logs (step_id, habit_id, day, created_at) "
      "VALUES (1, 1, '2026-03-10', 1700000000000)",
    );
    await d.customStatement(
      "INSERT INTO habit_step_logs (step_id, habit_id, day, created_at) "
      "VALUES (2, 1, '2026-03-10', 1700000000000)",
    );
    // v6: the Appearance theme.
    await d.customStatement(
      "INSERT INTO app_settings (key, value) "
      "VALUES ('theme.preset', 'nord')",
    );
    await d.customStatement(
      "INSERT INTO app_settings (key, value) "
      "VALUES ('theme.custom', '{\"ground\":\"#101010\"}')",
    );
    // v8: a note tagged to the habit and a finished focus session.
    await d.customStatement(
      "INSERT INTO notes (created_at, updated_at, title, body, pinned, "
      "habit_id, day_key) VALUES (1700000000000, 1700000001000, 'Idea', "
      "'remember the milk', 1, 1, '2026-03-10')",
    );
    await d.customStatement(
      "INSERT INTO focus_sessions (started_at, ended_at, planned_min, "
      "mode, habit_id, completed) VALUES (1700000000000, 1700000001500, "
      "25, 'timer', 1, 1)",
    );
    expect(categoryId, greaterThan(0));
  }

  /// Deletes every user row (FK-safe order); seeded money categories stay.
  Future<void> wipeAll(AppDatabase d) async {
    for (final table in [
      'focus_sessions',
      'notes',
      'app_settings',
      'habit_step_logs',
      'habit_steps',
      'todos',
      'habit_logs',
      'plan_events',
      'plan_items',
      'transactions',
      'category_budgets',
      'monthly_budgets',
      'food_entries',
      'weight_entries',
      'profile',
      'habits',
    ]) {
      await d.customStatement('DELETE FROM $table');
    }
  }

  const dumpTables = [
    'app_meta',
    'app_settings',
    'habits',
    'habit_logs',
    'profile',
    'weight_entries',
    'food_entries',
    'money_categories',
    'transactions',
    'monthly_budgets',
    'category_budgets',
    'plan_items',
    'plan_events',
    'todos',
    'habit_steps',
    'habit_step_logs',
    'notes',
    'focus_sessions',
  ];

  Future<Map<String, List<Map<String, Object?>>>> dumpAll(
    AppDatabase d,
  ) async {
    final out = <String, List<Map<String, Object?>>>{};
    for (final table in dumpTables) {
      final rows = await d
          .customSelect('SELECT * FROM $table ORDER BY rowid')
          .get();
      out[table] = [for (final r in rows) Map.of(r.data)];
    }
    return out;
  }

  Future<int> countRows(AppDatabase d, String table) async {
    final row = await d
        .customSelect('SELECT COUNT(*) AS c FROM $table')
        .getSingle();
    return row.data['c'] as int;
  }

  group('export', () {
    test('snapshot file is a valid restorable backup', () async {
      await seedAll(db);
      final snap = await makeService().createSnapshotFile(db);
      addTearDown(() async {
        if (await snap.exists()) await snap.delete();
      });
      // The snapshot passes the same validation a picked file would.
      await validateBackupFile(snap.path, currentSchemaVersion: 8);
    });

    test('runBackupExport saves bytes, stamps last-backup, cleans temp',
        () async {
      await seedAll(db);
      final gateway = _FakeGateway();
      final service = makeService();
      final ok = await runBackupExport(
        service: service,
        gateway: gateway,
        db: db,
        kathmanduNow: () => DateTime(2026, 3, 11, 0, 1),
      );
      expect(ok, isTrue);
      expect(gateway.savedName, 'orbit-backup-2026-03-11-0001.db');
      expect(gateway.savedBytes, isNotNull);
      expect(gateway.savedBytes!.length, greaterThan(100));
      expect(await readLastBackup(tempDir), 1700000002000);
      // Temp snapshot deleted.
      final leftovers = await tempDir
          .list()
          .where((e) => p.basename(e.path).startsWith('.backup-tmp-'))
          .toList();
      expect(leftovers, isEmpty);
    });

    test('cancelled save dialog writes nothing and keeps temp clean',
        () async {
      final gateway = _FakeGateway(cancelSave: true);
      final ok = await runBackupExport(
        service: makeService(),
        gateway: gateway,
        db: db,
        kathmanduNow: () => DateTime(2026, 3, 11),
      );
      expect(ok, isFalse);
      expect(await readLastBackup(tempDir), isNull);
      final leftovers = await tempDir
          .list()
          .where((e) => p.basename(e.path).startsWith('.backup-tmp-'))
          .toList();
      expect(leftovers, isEmpty);
    });

    test('backupFileName and last-backup helpers', () async {
      expect(
        backupFileName(DateTime(2026, 12, 8, 9, 5)),
        'orbit-backup-2026-12-08-0905.db',
      );
      await writeLastBackup(tempDir, 12345);
      expect(await readLastBackup(tempDir), 12345);
    });
  });

  group('restore', () {
    test('round trip: seed -> export -> wipe -> restore -> identical',
        () async {
      await seedAll(db);
      final expected = await dumpAll(db);

      final backup = await makeService().createSnapshotFile(db);
      await wipeAll(db);
      expect(await countRows(db, 'habits'), 0);

      final safetyPath = await makeService().restoreFromFile(
        backupFile: backup,
        db: db,
      );
      expect(reopened, isNotNull);
      expect(reopenCalls, 1);
      expect(await safetyCopies(), hasLength(1));
      expect(File(safetyPath).existsSync(), isTrue);

      final actual = await dumpAll(reopened!);
      expect(actual, expected);
    });

    test('plan kind emoji round-trips through export and restore', () async {
      await db
          .into(db.appSettings)
          .insertOnConflictUpdate(
            AppSettingsCompanion.insert(
              key: 'plan.kindEmoji.class',
              value: '🎓',
            ),
          );
      await db
          .into(db.appSettings)
          .insertOnConflictUpdate(
            AppSettingsCompanion.insert(
              key: 'plan.kindEmoji.exam',
              value: '📝',
            ),
          );

      final backup = await makeService().createSnapshotFile(db);
      await wipeAll(db);
      expect(await db.select(db.appSettings).get(), isEmpty);

      await makeService().restoreFromFile(backupFile: backup, db: db);
      final restored = {
        for (final row in await reopened!.select(reopened!.appSettings).get())
          row.key: row.value,
      };
      expect(restored['plan.kindEmoji.class'], '🎓');
      expect(restored['plan.kindEmoji.exam'], '📝');
    });

    test('v2-schema backup migrates up and keeps its data', () async {
      // Build a real v2 file: generated v2 schema + rows, then VACUUM INTO.
      final verifier = SchemaVerifier(generated.GeneratedHelper());
      final schema = await verifier.schemaAt(2);
      final v2File = File(p.join(tempDir.path, 'v2-backup.db'));
      final raw = schema.rawDatabase;
      raw.execute(
        "INSERT INTO habits (name, kind, schedule_mask, sort_order, "
        "created_at) VALUES ('Old habit', 'check', 127, 0, 1600000000000)",
      );
      raw.execute(
        "INSERT INTO food_entries (day, meal, name, kcal, created_at) "
        "VALUES ('2026-01-05', 'dinner', 'Old meal', 500, 1600000000000)",
      );
      raw.execute("VACUUM INTO '${v2File.path.replaceAll("'", "''")}'");
      schema.close();

      await seedAll(db);
      await makeService().restoreFromFile(backupFile: v2File, db: db);
      final migrated = reopened!;

      // Drift migrated the file to the current schema on open.
      final uv = await migrated
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect((uv.data.values.first as num).toInt(), 8);
      // v2 rows survived.
      final habits = await migrated.select(migrated.habits).get();
      expect(habits.map((h) => h.name), contains('Old habit'));
      final foods = await migrated.select(migrated.foodEntries).get();
      expect(foods.map((f) => f.name), contains('Old meal'));
      // Tables added after v2 exist and are empty.
      expect(await migrated.select(migrated.planItems).get(), isEmpty);
      expect(await migrated.select(migrated.categoryBudgets).get(), isEmpty);
    });

    test('a v5 backup round-trips the to-do and step tables', () async {
      // seedAll already writes a to-do, two steps and two step logs; this
      // pins them explicitly so a regression names the table it broke.
      await seedAll(db);
      final backup = await makeService().createSnapshotFile(db);
      await makeService().restoreFromFile(backupFile: backup, db: db);
      final migrated = reopened!;

      final todos = await migrated.select(migrated.todos).get();
      expect(todos, hasLength(1));
      expect(todos.single.title, 'Pay the bill');
      expect(todos.single.dueDay, '2026-03-12');
      expect(todos.single.doneAt, isNull);

      final steps = await migrated.select(migrated.habitSteps).get();
      expect(steps.map((s) => s.title), [
        'Fill the bottle',
        'Drink it',
      ]);
      expect(await migrated.select(migrated.habitStepLogs).get(), hasLength(2));
    });

    test('v4 backup restores and then migrates to v5', () async {
      // A real v4 file: generated v4 schema + rows, VACUUM INTO, restore.
      final verifier = SchemaVerifier(generated.GeneratedHelper());
      final schema = await verifier.schemaAt(4);
      final v4File = File(p.join(tempDir.path, 'v4-backup.db'));
      final raw = schema.rawDatabase;
      raw.execute(
        "INSERT INTO habits (name, kind, target, unit, schedule_mask, "
        "sort_order, created_at) VALUES ('Old habit', 'count', 4, 'sets', "
        '127, 0, 1600000000000)',
      );
      raw.execute(
        "INSERT INTO habit_logs (habit_id, day, value, created_at) "
        "VALUES (1, '2026-01-05', 4, 1600000000000)",
      );
      raw.execute(
        "INSERT INTO plan_items (name, kind, weekday_mask, start_minute, "
        "end_minute, created_at, sort_order) VALUES ('Old class', 'class', "
        '65, 600, 690, 1600000000000, 0)',
      );
      raw.execute("VACUUM INTO '${v4File.path.replaceAll("'", "''")}'");
      schema.close();

      await seedAll(db);
      await makeService().restoreFromFile(backupFile: v4File, db: db);
      final migrated = reopened!;

      final uv = await migrated
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect((uv.data.values.first as num).toInt(), 8);
      // The v4 rows survived the swap + migration.
      expect(
        (await migrated.select(migrated.habits).get()).map((h) => h.name),
        contains('Old habit'),
      );
      expect(
        (await migrated.select(migrated.planItems).get()).map((p) => p.name),
        contains('Old class'),
      );
      // The v5 tables were created by the migration and start empty.
      expect(await migrated.select(migrated.todos).get(), isEmpty);
      expect(await migrated.select(migrated.habitSteps).get(), isEmpty);
      expect(await migrated.select(migrated.habitStepLogs).get(), isEmpty);
    });

    test('v5-schema backup migrates to v7 and keeps its data', () async {
      // A real v5 file: generated v5 schema + rows in the v5 tables, then
      // VACUUM INTO. Restoring it must migrate to v7 and keep everything.
      final verifier = SchemaVerifier(generated.GeneratedHelper());
      final schema = await verifier.schemaAt(5);
      final v5File = File(p.join(tempDir.path, 'v5-backup.db'));
      final raw = schema.rawDatabase;
      raw.execute(
        "INSERT INTO habits (name, kind, schedule_mask, sort_order, "
        "created_at) VALUES ('Old habit', 'check', 127, 0, 1600000000000)",
      );
      raw.execute(
        "INSERT INTO todos (title, created_at, sort_order) "
        "VALUES ('Old todo', 1600000000000, 0)",
      );
      raw.execute("VACUUM INTO '${v5File.path.replaceAll("'", "''")}'");
      schema.close();

      await seedAll(db);
      await makeService().restoreFromFile(backupFile: v5File, db: db);
      final migrated = reopened!;

      final uv = await migrated
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect((uv.data.values.first as num).toInt(), 8);
      // The v5 rows survived the swap + migration.
      expect(
        (await migrated.select(migrated.habits).get()).map((h) => h.name),
        contains('Old habit'),
      );
      expect(
        (await migrated.select(migrated.todos).get()).map((t) => t.title),
        contains('Old todo'),
      );
      // v6 created app_settings; the v5 file had no theme to carry.
      expect(await migrated.select(migrated.appSettings).get(), isEmpty);
      await migrated
          .into(migrated.appSettings)
          .insert(
            AppSettingsCompanion.insert(
              key: 'theme.preset',
              value: 'gruvbox',
            ),
          );
      expect(
        (await migrated.select(migrated.appSettings).getSingle()).value,
        'gruvbox',
      );
    });

    test('v6-schema backup migrates to v7 and keeps its data', () async {
      // A real v6 file: generated v6 schema + rows in every v6 table the
      // pause change touches, then VACUUM INTO. Restoring it must validate,
      // migrate to v7 and keep every row with the pause columns null.
      final verifier = SchemaVerifier(generated.GeneratedHelper());
      final schema = await verifier.schemaAt(6);
      final v6File = File(p.join(tempDir.path, 'v6-backup.db'));
      final raw = schema.rawDatabase;
      raw.execute(
        "INSERT INTO habits (name, kind, schedule_mask, sort_order, "
        "created_at) VALUES ('Old habit', 'check', 127, 0, 1600000000000)",
      );
      raw.execute(
        "INSERT INTO habit_logs (habit_id, day, value, created_at) "
        "VALUES (1, '2026-03-10', 1, 1600000000000)",
      );
      raw.execute(
        "INSERT INTO todos (title, created_at, sort_order) "
        "VALUES ('Old todo', 1600000000000, 0)",
      );
      raw.execute(
        "INSERT INTO habit_steps (habit_id, title, sort_order) "
        "VALUES (1, 'Old step', 0)",
      );
      raw.execute(
        "INSERT INTO habit_step_logs (step_id, habit_id, day, created_at) "
        "VALUES (1, 1, '2026-03-10', 1600000000000)",
      );
      raw.execute(
        "INSERT INTO app_settings (key, value) "
        "VALUES ('theme.preset', 'catppuccin')",
      );
      raw.execute("VACUUM INTO '${v6File.path.replaceAll("'", "''")}'");
      schema.close();

      await seedAll(db);
      await makeService().restoreFromFile(backupFile: v6File, db: db);
      final migrated = reopened!;

      final uv = await migrated
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect((uv.data.values.first as num).toInt(), 8);
      // The v6 rows survived the swap + migration.
      final habits = await migrated.select(migrated.habits).get();
      expect(habits.map((h) => h.name), contains('Old habit'));
      expect(
        (await migrated.select(migrated.habitLogs).get()).map((l) => l.day),
        contains('2026-03-10'),
      );
      expect(
        (await migrated.select(migrated.todos).get()).map((t) => t.title),
        contains('Old todo'),
      );
      expect(
        (await migrated.select(migrated.habitSteps).get())
            .map((s) => s.title),
        contains('Old step'),
      );
      expect(await migrated.select(migrated.habitStepLogs).get(), isNotEmpty);
      expect(
        (await migrated.select(migrated.appSettings).getSingle()).value,
        'catppuccin',
      );
      // The v7 columns exist and every restored habit is unpaused.
      for (final habit in habits) {
        expect(habit.pausedFrom, isNull);
        expect(habit.pausedUntil, isNull);
      }
    });

    test('v7-schema backup validates, migrates to v8 and keeps its data',
        () async {
      // A real v7 file: generated v7 schema + the same rows the v8
      // migration test seeds, then VACUUM INTO. Restoring must validate
      // (v7 legitimately has no notes/focus_sessions), migrate to v8 and
      // keep every row.
      final verifier = SchemaVerifier(generated.GeneratedHelper());
      final schema = await verifier.schemaAt(7);
      final v7File = File(p.join(tempDir.path, 'v7-backup.db'));
      final raw = schema.rawDatabase;
      for (final sql in [
        "INSERT INTO habits (name, icon, kind, target, unit, created_at) "
            "VALUES ('Water', 'glass-water', 'count', 8, 'glasses', 1000)",
        "INSERT INTO habits (name, kind, schedule_mask, sort_order, "
            "created_at, paused_from, paused_until) VALUES ('Read', "
            "'check', 31, 1, 1100, '2026-03-11', '2026-03-20')",
        "INSERT INTO habits (name, kind, target, created_at, archived_at) "
            "VALUES ('Walk', 'count', 2, 1200, 1300)",
        "INSERT INTO habit_logs (habit_id, day, value, note, created_at) "
            "VALUES (1, '2026-03-10', 6, 'morning', 2000)",
        "INSERT INTO habit_steps (habit_id, title, sort_order) "
            "VALUES (3, 'Morning walk', 0)",
        "INSERT INTO habit_step_logs (step_id, habit_id, day, created_at) "
            "VALUES (1, 3, '2026-03-10', 2200)",
        "INSERT INTO food_entries (day, meal, name, kcal, created_at) "
            "VALUES ('2026-03-10', 'lunch', 'Dal bhat', 650, 3000)",
        "INSERT INTO weight_entries (day, weight_grams) "
            "VALUES ('2026-03-10', 72000)",
        "INSERT INTO money_categories (name, kind, sort_order) "
            "VALUES ('Food', 'expense', 0)",
        "INSERT INTO transactions (day, amount_paisa, kind, category_id, "
            "created_at) VALUES ('2026-03-10', 12550, 'expense', 1, 4000)",
        "INSERT INTO monthly_budgets (month, amount_paisa) "
            "VALUES ('2026-03', 3000000)",
        "INSERT INTO category_budgets (month, category_id, amount_paisa) "
            "VALUES ('2026-03', 1, 1500000)",
        "INSERT INTO plan_items (name, kind, weekday_mask, start_minute, "
            "end_minute, created_at) VALUES ('Gym', 'training', 33, 1095, "
            "1155, 5000)",
        "INSERT INTO plan_events (name, kind, day, start_minute, "
            "end_minute, created_at) VALUES ('Exam', 'exam', '2026-03-11', "
            "540, 660, 5000)",
        "INSERT INTO todos (title, due_day, created_at, sort_order) "
            "VALUES ('Pay the bill', '2026-03-12', 6000, 0)",
        "INSERT INTO todos (title, done_at, created_at, sort_order) "
            "VALUES ('Call mom', 6100, 6050, 1)",
        "INSERT INTO app_settings (key, value) "
            "VALUES ('theme.preset', 'nord')",
        "INSERT INTO app_settings (key, value) "
            "VALUES ('update.lastCheck', '1700000000000')",
      ]) {
        raw.execute(sql);
      }
      raw.execute("VACUUM INTO '${v7File.path.replaceAll("'", "''")}'");
      schema.close();

      await seedAll(db);
      await makeService().restoreFromFile(backupFile: v7File, db: db);
      final migrated = reopened!;

      final uv = await migrated
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect((uv.data.values.first as num).toInt(), 8);
      // The v7 rows survived the swap + migration.
      final habits = await migrated.select(migrated.habits).get();
      expect(habits.map((h) => h.name), containsAll(['Water', 'Read', 'Walk']));
      expect(
        habits.singleWhere((h) => h.name == 'Water').icon,
        'glass-water',
      );
      final read = habits.singleWhere((h) => h.name == 'Read');
      expect(read.pausedFrom, '2026-03-11');
      expect(read.pausedUntil, '2026-03-20');
      expect(
        (await migrated.select(migrated.habitLogs).get()).map((l) => l.note),
        contains('morning'),
      );
      expect(await migrated.select(migrated.todos).get(), hasLength(2));
      expect(
        (await migrated.select(migrated.appSettings).get()).map((s) => s.key),
        containsAll(['theme.preset', 'update.lastCheck']),
      );
      // The v8 tables were created by the migration and start empty, with
      // focus_minutes null on every migrated habit.
      expect(await migrated.select(migrated.notes).get(), isEmpty);
      expect(await migrated.select(migrated.focusSessions).get(), isEmpty);
      for (final habit in habits) {
        expect(habit.focusMinutes, isNull);
      }
    });

    test('a v8 backup round-trips notes and focus sessions intact',
        () async {
      // seedAll writes one pinned note (title 'Idea', body 'remember the
      // milk') and one completed timer session; the snapshot must carry
      // both through export -> wipe -> restore.
      await seedAll(db);
      final backup = await makeService().createSnapshotFile(db);
      await wipeAll(db);
      await makeService().restoreFromFile(backupFile: backup, db: db);
      final migrated = reopened!;

      final notes = await migrated.select(migrated.notes).get();
      expect(notes, hasLength(1));
      expect(notes.single.title, 'Idea');
      expect(notes.single.body, 'remember the milk');
      expect(notes.single.pinned, 1);
      expect(notes.single.habitId, 1);
      expect(notes.single.dayKey, '2026-03-10');

      final sessions = await migrated.select(migrated.focusSessions).get();
      expect(sessions, hasLength(1));
      expect(sessions.single.mode, 'timer');
      expect(sessions.single.plannedMin, 25);
      expect(sessions.single.completed, 1);
      expect(sessions.single.endedAt, 1700000001500);
    });

    test('rejects a file claiming v8 without the v8 tables', () async {
      await seedAll(db);
      // A v7-shaped file relabelled as v8: it must carry notes and
      // focus_sessions or it is a truncated/corrupt backup.
      final impostor = File(p.join(tempDir.path, 'fake-v8.db'));
      final raw = NativeDatabase(impostor);
      await raw.ensureOpen(_OpenUser());
      for (final table in [
        ...requiredBackupTables,
        'todos',
        'habit_steps',
        'habit_step_logs',
        'app_settings',
      ]) {
        await raw.runCustom('CREATE TABLE $table (id INTEGER PRIMARY KEY)');
      }
      await raw.runCustom('PRAGMA user_version = 8');
      await raw.close();

      await expectLater(
        makeService().restoreFromFile(backupFile: impostor, db: db),
        throwsA(isA<BackupValidationException>()),
      );
      expect(await countRows(db, 'habits'), 1);
      expect(await safetyCopies(), isEmpty);
    });

    test('rejects a file claiming v6 without app_settings', () async {
      await seedAll(db);
      final impostor = File(p.join(tempDir.path, 'fake-v6.db'));
      final raw = NativeDatabase(impostor);
      await raw.ensureOpen(_OpenUser());
      const tables = [
        ...requiredBackupTables,
        'todos',
        'habit_steps',
        'habit_step_logs',
      ];
      for (final table in tables) {
        await raw.runCustom('CREATE TABLE $table (id INTEGER PRIMARY KEY)');
      }
      await raw.runCustom('PRAGMA user_version = 6');
      await raw.close();

      await expectLater(
        makeService().restoreFromFile(backupFile: impostor, db: db),
        throwsA(isA<BackupValidationException>()),
      );
      expect(await countRows(db, 'habits'), 1);
      expect(await safetyCopies(), isEmpty);
    });

    test('rejects a file claiming v5 without the v5 tables', () async {
      await seedAll(db);
      // A v4-shaped file relabelled as v5: older backups are fine, but a
      // file that SAYS v5 must already carry the new tables.
      final impostor = File(p.join(tempDir.path, 'fake-v5.db'));
      final raw = NativeDatabase(impostor);
      await raw.ensureOpen(_OpenUser());
      for (final table in requiredBackupTables) {
        await raw.runCustom(
          'CREATE TABLE $table (id INTEGER PRIMARY KEY)',
        );
      }
      await raw.runCustom('PRAGMA user_version = 5');
      await raw.close();

      await expectLater(
        makeService().restoreFromFile(backupFile: impostor, db: db),
        throwsA(isA<BackupValidationException>()),
      );
      expect(await countRows(db, 'habits'), 1);
      expect(await safetyCopies(), isEmpty);
    });

    test('rejects a random file and leaves live data untouched', () async {
      await seedAll(db);
      final junk = File(p.join(tempDir.path, 'junk.db'))
        ..writeAsStringSync('this is not sqlite at all');
      await expectLater(
        makeService().restoreFromFile(backupFile: junk, db: db),
        throwsA(isA<BackupValidationException>()),
      );
      expect(await countRows(db, 'habits'), 1);
      expect(await safetyCopies(), isEmpty);
      expect(reopenCalls, 0);
    });

    test('rejects a truncated database', () async {
      await seedAll(db);
      final backup = await makeService().createSnapshotFile(db);
      final bytes = await backup.readAsBytes();
      final truncated = File(p.join(tempDir.path, 'truncated.db'))
        ..writeAsBytesSync(
          bytes.sublist(0, bytes.length ~/ 2),
          flush: true,
        );
      await expectLater(
        makeService().restoreFromFile(backupFile: truncated, db: db),
        throwsA(isA<BackupValidationException>()),
      );
      expect(await countRows(db, 'habits'), 1);
      expect(await safetyCopies(), isEmpty);
    });

    test('rejects a backup from a newer schema', () async {
      await seedAll(db);
      // Copy the live file and bump its user_version.
      final newer = File(p.join(tempDir.path, 'newer.db'));
      await dbFile.copy(newer.path);
      final probe = AppDatabase.test(NativeDatabase(newer));
      await probe.customStatement('PRAGMA user_version = 99');
      await probe.close();

      await expectLater(
        makeService().restoreFromFile(backupFile: newer, db: db),
        throwsA(isA<BackupValidationException>()),
      );
      expect(await countRows(db, 'habits'), 1);
      expect(await safetyCopies(), isEmpty);
    });

    test('rejects a sqlite file missing Orbit tables', () async {
      await seedAll(db);
      final impostor = File(p.join(tempDir.path, 'impostor.db'));
      final raw = NativeDatabase(impostor);
      await raw.ensureOpen(_OpenUser());
      await raw.runCustom('CREATE TABLE foo (id INTEGER)');
      await raw.runCustom('PRAGMA user_version = 4');
      await raw.close();

      await expectLater(
        makeService().restoreFromFile(backupFile: impostor, db: db),
        throwsA(isA<BackupValidationException>()),
      );
      expect(await countRows(db, 'habits'), 1);
      expect(await safetyCopies(), isEmpty);
    });

    test('keeps only the 3 newest safety copies', () async {
      await seedAll(db);
      final backup = await makeService().createSnapshotFile(db);
      for (var i = 0; i < 4; i++) {
        final live = i == 0 ? db : reopened!;
        await makeService().restoreFromFile(backupFile: backup, db: live);
      }
      final copies = await safetyCopies();
      expect(copies, hasLength(3));
    });

    test('failure after the swap rolls back to the safety copy', () async {
      await seedAll(db);
      final backup = await makeService().createSnapshotFile(db);
      // Live data diverges from the backup: the safety copy must win.
      await db.customStatement(
        "INSERT INTO habits (name, kind, schedule_mask, sort_order, "
        "created_at) VALUES ('LiveMarker', 'check', 127, 1, 1700000000000)",
      );

      failNextReopen = true;
      await expectLater(
        makeService().restoreFromFile(backupFile: backup, db: db),
        throwsA(isA<BackupRestoreException>()),
      );
      // Rollback reopened the safety copy: LiveMarker survived, backup data
      // (which lacked it) did not win.
      final live = reopened!;
      final names = (await live.select(live.habits).get())
          .map((h) => h.name)
          .toList();
      // The safety copy (live data + LiveMarker) won over the backup.
      expect(names, containsAll(['Water', 'LiveMarker']));
      // Exactly one safety copy exists for the failed attempt.
      expect(await safetyCopies(), hasLength(1));
    });
  });
}

/// Opens a bare [NativeDatabase] executor for raw fixture setup.
class _OpenUser implements QueryExecutorUser {
  @override
  int get schemaVersion => 0;

  @override
  Future<void> beforeOpen(
    QueryExecutor executor,
    OpeningDetails details,
  ) async {}
}

class _FakeGateway implements BackupFileGateway {
  _FakeGateway({this.cancelSave = false});

  final bool cancelSave;
  String? savedName;
  Uint8List? savedBytes;

  @override
  Future<PlatformFile?> pickBackupFile() async => null;

  @override
  Future<Uri?> saveBackupFile({
    required String fileName,
    required Uint8List bytes,
  }) async {
    if (cancelSave) return null;
    savedName = fileName;
    savedBytes = bytes;
    return Uri.file('C:/fake/$fileName');
  }
}
