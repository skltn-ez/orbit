// dart format width=80
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/db/app_database.dart';

import 'app_database/generated/schema.dart';
import 'app_database/generated/schema_v6.dart' as v6;
import 'app_database/generated/schema_v7.dart' as v7;

/// Schema v7 is additive: two nullable columns on `habits` (the pause
/// window). This seeds real v6 rows — habits including a steps habit,
/// habit logs, step logs, to-dos and app settings — and proves every row
/// survives with the pause columns null, then sets and clears a pause.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;

  setUpAll(() {
    verifier = SchemaVerifier(GeneratedHelper());
  });

  test('migration from v6 to v7 keeps every row, pause starts null',
      () async {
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
        // A steps habit: kind 'count' plus habit_steps rows.
        batch.insert(
          oldDb.habits,
          v6.HabitsData(
            id: 2,
            name: 'Walk',
            icon: null,
            kind: 'count',
            target: 4,
            unit: null,
            scheduleMask: 31,
            sortOrder: 1,
            createdAt: 1100,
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
          oldDb.habitLogs,
          v6.HabitLogsData(
            id: 2,
            habitId: 2,
            day: '2026-03-10',
            value: 2,
            note: null,
            createdAt: 2100,
          ),
        );
        batch.insert(
          oldDb.habitSteps,
          v6.HabitStepsData(
            id: 1,
            habitId: 2,
            title: 'Morning walk',
            sortOrder: 0,
            archivedAt: null,
          ),
        );
        batch.insert(
          oldDb.habitSteps,
          v6.HabitStepsData(
            id: 2,
            habitId: 2,
            title: 'Evening walk',
            sortOrder: 1,
            archivedAt: null,
          ),
        );
        batch.insert(
          oldDb.habitStepLogs,
          v6.HabitStepLogsData(
            id: 1,
            stepId: 1,
            habitId: 2,
            day: '2026-03-10',
            createdAt: 2200,
          ),
        );
        batch.insert(
          oldDb.todos,
          v6.TodosData(
            id: 1,
            title: 'Pay the bill',
            dueDay: '2026-03-12',
            doneAt: null,
            createdAt: 2300,
            sortOrder: 0,
          ),
        );
        batch.insert(
          oldDb.appSettings,
          v6.AppSettingsData(key: 'theme.preset', value: 'nord'),
        );
        batch.insert(
          oldDb.appSettings,
          v6.AppSettingsData(
            key: 'theme.custom',
            value: '{"ground":"#101010"}',
          ),
        );
      },
      validateItems: (newDb) async {
        expect((await newDb.select(newDb.appMeta).getSingle()).value, 'v6');

        // ---- every v6 row is unchanged ----
        final habits = await newDb.select(newDb.habits).get();
        expect(habits, hasLength(2));
        final water = habits.singleWhere((h) => h.name == 'Water');
        expect(water.target, 8);
        final walk = habits.singleWhere((h) => h.name == 'Walk');
        expect(walk.scheduleMask, 31);
        // Existing rows stay unpaused.
        for (final habit in habits) {
          expect(habit.pausedFrom, isNull);
          expect(habit.pausedUntil, isNull);
        }
        final logs = await newDb.select(newDb.habitLogs).get();
        expect(logs, hasLength(2));
        expect(logs.singleWhere((l) => l.habitId == 2).value, 2);
        final steps = await newDb.select(newDb.habitSteps).get();
        expect(steps.map((s) => s.title), [
          'Morning walk',
          'Evening walk',
        ]);
        expect(await newDb.select(newDb.habitStepLogs).get(), hasLength(1));
        expect(
          (await newDb.select(newDb.todos).getSingle()).title,
          'Pay the bill',
        );
        final settings = await newDb.select(newDb.appSettings).get();
        expect(settings, hasLength(2));
        expect(
          settings.singleWhere((s) => s.key == 'theme.preset').value,
          'nord',
        );

        // ---- pause values round-trip through the new columns ----
        await (newDb.update(newDb.habits)
              ..where((t) => t.id.equals(water.id)))
            .write(
          const v7.HabitsCompanion(
            pausedFrom: Value<String?>('2026-03-11'),
            pausedUntil: Value<String?>('2026-03-20'),
          ),
        );
        final paused = await (newDb.select(newDb.habits)
              ..where((t) => t.id.equals(water.id)))
            .getSingle();
        expect(paused.pausedFrom, '2026-03-11');
        expect(paused.pausedUntil, '2026-03-20');
        // The other habit is untouched.
        final other = await (newDb.select(newDb.habits)
              ..where((t) => t.id.equals(walk.id)))
            .getSingle();
        expect(other.pausedFrom, isNull);
        expect(other.pausedUntil, isNull);

        // ---- resume clears both bounds ----
        await (newDb.update(newDb.habits)
              ..where((t) => t.id.equals(water.id)))
            .write(
          const v7.HabitsCompanion(
            pausedFrom: Value<String?>(null),
            pausedUntil: Value<String?>(null),
          ),
        );
        final resumed = await (newDb.select(newDb.habits)
              ..where((t) => t.id.equals(water.id)))
            .getSingle();
        expect(resumed.pausedFrom, isNull);
        expect(resumed.pausedUntil, isNull);
      },
    );
  });
}
