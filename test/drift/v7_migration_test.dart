// dart format width=80
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/db/app_database.dart';

import 'app_database/generated/schema.dart';
import 'app_database/generated/schema_v6.dart' as v6;
import 'app_database/generated/schema_v7.dart' as v7;

/// Schema v7 is additive: two nullable columns on `habits` (the pause
/// window). This seeds real v6 rows and proves they survive with the
/// pause columns null, then sets and clears a pause.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;

  setUpAll(() {
    verifier = SchemaVerifier(GeneratedHelper());
  });

  test('migration from v6 to v7 keeps every row, pause starts null', () async {
    await verifier.testWithDataIntegrity(
      oldVersion: 6,
      newVersion: 7,
      createOld: v6.DatabaseAtV6.new,
      createNew: v7.DatabaseAtV7.new,
      openTestedDatabase: AppDatabase.test,
      createItems: (batch, oldDb) {
        batch.insert(
          oldDb.appMeta,
          v6.AppMetaData(key: 'schema_marker', value: 'v6'),
        );
        batch.insert(
          oldDb.habits,
          v6.HabitsData(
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
          v6.HabitLogsData(
            id: 1,
            habitId: 1,
            day: '2026-03-10',
            value: 6,
            note: 'morning',
            createdAt: 2000,
          ),
        );
        batch.insert(
          oldDb.appSettings,
          v6.AppSettingsData(key: 'theme.preset', value: 'nord'),
        );
      },
      validateItems: (newDb) async {
        expect((await newDb.select(newDb.appMeta).getSingle()).value, 'v6');
        final habit = await newDb.select(newDb.habits).getSingle();
        expect(habit.name, 'Water');
        // Existing rows stay unpaused.
        expect(habit.pausedFrom, isNull);
        expect(habit.pausedUntil, isNull);
        expect((await newDb.select(newDb.habitLogs).getSingle()).value, 6);
        expect(
          (await newDb.select(newDb.appSettings).getSingle()).value,
          'nord',
        );

        // Pause values round-trip through the new columns.
        await (newDb.update(newDb.habits)..where((t) => t.id.equals(1))).write(
          const v7.HabitsCompanion(
            pausedFrom: Value<String?>('2026-03-11'),
            pausedUntil: Value<String?>('2026-03-20'),
          ),
        );
        final paused = await newDb.select(newDb.habits).getSingle();
        expect(paused.pausedFrom, '2026-03-11');
        expect(paused.pausedUntil, '2026-03-20');

        // Resume clears both bounds.
        await (newDb.update(newDb.habits)..where((t) => t.id.equals(1))).write(
          const v7.HabitsCompanion(
            pausedFrom: Value<String?>(null),
            pausedUntil: Value<String?>(null),
          ),
        );
        final resumed = await newDb.select(newDb.habits).getSingle();
        expect(resumed.pausedFrom, isNull);
        expect(resumed.pausedUntil, isNull);
      },
    );
  });
}
