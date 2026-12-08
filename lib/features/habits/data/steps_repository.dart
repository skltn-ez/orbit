import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart';
import '../../../core/db/providers.dart';
import '../../../core/time/clock.dart';

/// One step in the editor's list: an existing row (id != null) or a new one.
typedef StepDraft = ({int? id, String title});

/// Reads and writes the checklist behind a "steps" habit (schema v5).
///
/// A steps habit is `habits.kind = 'count'` with `habits.target` = the number
/// of ACTIVE steps; `habit_logs.value` is the number of steps checked on that
/// day. Both are kept in sync here, inside one transaction, so the engine
/// never has to know steps exist (docs/phase8/SPEC.md).
class StepsRepository {
  StepsRepository(this._db, this._clock);

  final AppDatabase _db;
  final Clock _clock;

  int get _nowMs => _clock().millisecondsSinceEpoch;

  /// Active steps for [habitId], in list order.
  Stream<List<HabitStep>> watchSteps(int habitId) {
    return (_db.select(_db.habitSteps)
          ..where((t) => t.habitId.equals(habitId) & t.archivedAt.isNull())
          ..orderBy([
            (t) => OrderingTerm.asc(t.sortOrder),
            (t) => OrderingTerm.asc(t.id),
          ]))
        .watch();
  }

  Future<List<HabitStep>> getSteps(int habitId) {
    return (_db.select(_db.habitSteps)
          ..where((t) => t.habitId.equals(habitId) & t.archivedAt.isNull())
          ..orderBy([
            (t) => OrderingTerm.asc(t.sortOrder),
            (t) => OrderingTerm.asc(t.id),
          ]))
        .get();
  }

  /// Every active step of every habit — the Today tab uses the ids to know
  /// which habits render as checklists without opening a stream per habit.
  Stream<List<HabitStep>> watchAllSteps() {
    return (_db.select(_db.habitSteps)
          ..where((t) => t.archivedAt.isNull())
          ..orderBy([
            (t) => OrderingTerm.asc(t.habitId),
            (t) => OrderingTerm.asc(t.sortOrder),
            (t) => OrderingTerm.asc(t.id),
          ]))
        .watch();
  }

  /// Step ids already checked for [habitId] on [day].
  Stream<Set<int>> watchCheckedStepIds({
    required int habitId,
    required String day,
  }) {
    return (_db.select(_db.habitStepLogs)
          ..where((t) => t.habitId.equals(habitId) & t.day.equals(day)))
        .watch()
        .map((rows) => {for (final row in rows) row.stepId});
  }

  /// Replaces a habit's checklist: renames/reorders the rows that are still
  /// there, inserts new ones, archives the removed ones (history is never
  /// deleted) and keeps `habits.target` == number of active steps.
  Future<void> setSteps(int habitId, List<StepDraft> steps) async {
    await _db.transaction(() async {
      final existing = await (_db.select(_db.habitSteps)..where(
            (t) => t.habitId.equals(habitId) & t.archivedAt.isNull(),
          ))
          .get();

      final keptIds = <int>{};
      for (var i = 0; i < steps.length; i++) {
        final draft = steps[i];
        final title = draft.title.trim();
        final id = draft.id;
        if (id != null) {
          await (_db.update(_db.habitSteps)..where((t) => t.id.equals(id)))
              .write(
                HabitStepsCompanion(
                  title: Value(title),
                  sortOrder: Value(i),
                ),
              );
          keptIds.add(id);
        } else {
          keptIds.add(
            await _db
                .into(_db.habitSteps)
                .insert(
                  HabitStepsCompanion.insert(
                    habitId: habitId,
                    title: title,
                    sortOrder: Value(i),
                  ),
                ),
          );
        }
      }

      for (final row in existing) {
        if (keptIds.contains(row.id)) continue;
        await (_db.update(_db.habitSteps)..where((t) => t.id.equals(row.id)))
            .write(HabitStepsCompanion(archivedAt: Value(_nowMs)));
      }

      await (_db.update(_db.habits)..where((t) => t.id.equals(habitId))).write(
        HabitsCompanion(target: Value(keptIds.length)),
      );
    });
  }

  /// Archives every active step WITHOUT touching `habits.target` — used when
  /// a habit stops being a steps habit. [setSteps] always re-syncs target to
  /// the active count, which is right for a checklist but would stomp the
  /// target the form just wrote for the habit's new kind.
  Future<void> archiveAllSteps(int habitId) {
    return (_db.update(_db.habitSteps)..where(
          (t) => t.habitId.equals(habitId) & t.archivedAt.isNull(),
        ))
        .write(HabitStepsCompanion(archivedAt: Value(_nowMs)));
  }

  /// Checks or un-checks one step for [day] and rewrites
  /// `habit_logs.value` = checked count, in ONE transaction.
  ///
  /// Returns the new checked count. A count of 0 removes the day's
  /// `habit_logs` row instead of writing a zero, so "nothing logged" and
  /// "logged zero" stay the same thing.
  Future<int> toggleStep({
    required int habitId,
    required int stepId,
    required String day,
  }) async {
    return _db.transaction(() async {
      final existing = await (_db.select(_db.habitStepLogs)..where(
            (t) => t.stepId.equals(stepId) & t.day.equals(day),
          ))
          .getSingleOrNull();

      if (existing == null) {
        await _db
            .into(_db.habitStepLogs)
            .insert(
              HabitStepLogsCompanion.insert(
                stepId: stepId,
                habitId: habitId,
                day: day,
                createdAt: _nowMs,
              ),
            );
      } else {
        await (_db.delete(_db.habitStepLogs)
              ..where((t) => t.stepId.equals(stepId) & t.day.equals(day)))
            .go();
      }

      final count = await (_db.selectOnly(_db.habitStepLogs)
            ..addColumns([_db.habitStepLogs.id.count()])
            ..where(
              _db.habitStepLogs.habitId.equals(habitId) &
                  _db.habitStepLogs.day.equals(day),
            ))
          .map((row) => row.read(_db.habitStepLogs.id.count()) ?? 0)
          .getSingle();

      if (count == 0) {
        await (_db.delete(_db.habitLogs)..where(
              (t) => t.habitId.equals(habitId) & t.day.equals(day),
            ))
            .go();
      } else {
        await _db
            .into(_db.habitLogs)
            .insert(
              HabitLogsCompanion.insert(
                habitId: habitId,
                day: day,
                value: count,
                createdAt: _nowMs,
              ),
              mode: InsertMode.insertOrReplace,
            );
      }
      return count;
    });
  }
}

final stepsRepositoryProvider = Provider<StepsRepository>(
  (ref) =>
      StepsRepository(ref.watch(appDatabaseProvider), ref.watch(clockProvider)),
);
