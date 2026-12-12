import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart';
import '../../../core/db/providers.dart';
import '../../../core/time/clock.dart';

/// CRUD + watch streams for habits and their daily logs.
class HabitRepository {
  HabitRepository(this._db, this._clock);

  final AppDatabase _db;
  final Clock _clock;

  int get _nowMs => _clock().millisecondsSinceEpoch;

  /// All habits, unarchived first then by [Habit.sortOrder].
  Stream<List<Habit>> watchHabits({bool includeArchived = false}) {
    final query = _db.select(_db.habits)
      // NULL archivedAt (active habits) sorts first in SQLite ASC order.
      ..orderBy([
        (t) => OrderingTerm.asc(t.archivedAt),
        (t) => OrderingTerm.asc(t.sortOrder),
        (t) => OrderingTerm.asc(t.id),
      ]);
    if (!includeArchived) {
      query.where((t) => t.archivedAt.isNull());
    }
    return query.watch();
  }

  Future<List<Habit>> getHabits() =>
      (_db.select(_db.habits)..orderBy([(t) => OrderingTerm.asc(t.id)])).get();

  /// Creates a habit and returns its id.
  ///
  /// [kind] must be 'check', 'count' or 'duration'. [scheduleMask] defaults
  /// to 127 (every day); bits are Mon=1 … Sun=64.
  Future<int> createHabit({
    required String name,
    String? icon,
    required String kind,
    int? target,
    String? unit,
    int scheduleMask = 127,
    int? sortOrder,
    int? focusMinutes,
  }) async {
    // New habits go to the end of the list unless an explicit order is given.
    var order = sortOrder;
    if (order == null) {
      final maxOrder =
          await (_db.selectOnly(_db.habits)
                ..addColumns([_db.habits.sortOrder.max()]))
              .getSingle()
              .then((row) => row.read(_db.habits.sortOrder.max()));
      order = (maxOrder ?? -1) + 1;
    }
    return _db
        .into(_db.habits)
        .insert(
          HabitsCompanion.insert(
            name: name,
            icon: Value(icon),
            kind: kind,
            target: Value(target),
            unit: Value(unit),
            scheduleMask: Value(scheduleMask),
            sortOrder: Value(order),
            focusMinutes: Value(focusMinutes),
            createdAt: _nowMs,
          ),
        );
  }

  Future<void> updateHabit(
    int id, {
    String? name,
    String? icon,
    String? kind,
    int? target,
    String? unit,
    int? scheduleMask,
    int? sortOrder,
    int? focusMinutes,
    bool clearTarget = false,
    bool clearUnit = false,
    bool clearFocusMinutes = false,
  }) {
    return (_db.update(_db.habits)..where((t) => t.id.equals(id))).write(
      HabitsCompanion(
        name: name == null ? const Value.absent() : Value(name),
        icon: icon == null ? const Value.absent() : Value(icon),
        kind: kind == null ? const Value.absent() : Value(kind),
        target: clearTarget
            ? const Value<int?>(null)
            : target == null
            ? const Value.absent()
            : Value(target),
        unit: clearUnit
            ? const Value<String?>(null)
            : unit == null
            ? const Value.absent()
            : Value(unit),
        scheduleMask: scheduleMask == null
            ? const Value.absent()
            : Value(scheduleMask),
        sortOrder: sortOrder == null ? const Value.absent() : Value(sortOrder),
        focusMinutes: clearFocusMinutes
            ? const Value<int?>(null)
            : focusMinutes == null
            ? const Value.absent()
            : Value(focusMinutes),
      ),
    );
  }

  /// Persists a new manual order: [orderedIds] gets sortOrder 0,1,2,…
  /// Habits not listed keep their existing sortOrder.
  Future<void> reorderHabits(List<int> orderedIds) {
    return _db.batch((b) {
      for (var i = 0; i < orderedIds.length; i++) {
        b.update(
          _db.habits,
          HabitsCompanion(sortOrder: Value(i)),
          where: (t) => t.id.equals(orderedIds[i]),
        );
      }
    });
  }

  /// Soft delete — the habit keeps its logs.
  Future<void> archiveHabit(int id) {
    return (_db.update(_db.habits)..where((t) => t.id.equals(id))).write(
      HabitsCompanion(archivedAt: Value(_nowMs)),
    );
  }

  Future<void> unarchiveHabit(int id) {
    return (_db.update(_db.habits)..where((t) => t.id.equals(id))).write(
      const HabitsCompanion(archivedAt: Value(null)),
    );
  }

  /// Pause [id] between [fromDay] and [untilDay] (inclusive day keys).
  /// A null bound means open-ended on that side. Logs on paused days stay
  /// but earn nothing (DECISIONS #36).
  Future<void> pauseHabit(int id, String? fromDay, String? untilDay) {
    return (_db.update(_db.habits)..where((t) => t.id.equals(id))).write(
      HabitsCompanion(
        pausedFrom: Value<String?>(fromDay),
        pausedUntil: Value<String?>(untilDay),
      ),
    );
  }

  /// Resume [id] now: the pause window is cleared entirely.
  Future<void> resumeHabit(int id) {
    return (_db.update(_db.habits)..where((t) => t.id.equals(id))).write(
      const HabitsCompanion(
        pausedFrom: Value<String?>(null),
        pausedUntil: Value<String?>(null),
      ),
    );
  }

  /// Hard delete — habit_logs rows cascade.
  Future<void> deleteHabit(int id) {
    return (_db.delete(_db.habits)..where((t) => t.id.equals(id))).go();
  }

  /// Logs for one habit, oldest day first.
  Stream<List<HabitLog>> watchHabitLogs(int habitId) {
    return (_db.select(_db.habitLogs)
          ..where((t) => t.habitId.equals(habitId))
          ..orderBy([(t) => OrderingTerm.asc(t.day)]))
        .watch();
  }

  /// All logs for a single day ('YYYY-MM-DD'), across habits.
  Stream<List<HabitLog>> watchLogsForDay(String day) {
    return (_db.select(_db.habitLogs)
          ..where((t) => t.day.equals(day))
          ..orderBy([(t) => OrderingTerm.asc(t.habitId)]))
        .watch();
  }

  /// Logs for one habit within an inclusive day range.
  Stream<List<HabitLog>> watchHabitLogsBetween(
    int habitId,
    String fromDay,
    String toDay,
  ) {
    return (_db.select(_db.habitLogs)
          ..where(
            (t) =>
                t.habitId.equals(habitId) &
                t.day.isBiggerOrEqualValue(fromDay) &
                t.day.isSmallerOrEqualValue(toDay),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.day)]))
        .watch();
  }

  /// Every habit log at once, oldest day first. The Insights tab summarises
  /// all habits together and habit strength looks 90 days back, so it needs
  /// the whole table rather than one habit at a time.
  Stream<List<HabitLog>> watchAllHabitLogs() {
    return (_db.select(_db.habitLogs)..orderBy([
          (t) => OrderingTerm.asc(t.day),
          (t) => OrderingTerm.asc(t.habitId),
        ]))
        .watch();
  }

  /// Writes (or overwrites) the log for [habitId] on [day].
  /// UNIQUE(habitId, day) means one log per habit per day.
  Future<void> upsertHabitLog({
    required int habitId,
    required String day,
    required int value,
    String? note,
  }) {
    return _db
        .into(_db.habitLogs)
        .insert(
          HabitLogsCompanion.insert(
            habitId: habitId,
            day: day,
            value: value,
            note: Value(note),
            createdAt: _nowMs,
          ),
          mode: InsertMode.insertOrReplace,
        );
  }

  Future<void> deleteHabitLog(int id) {
    return (_db.delete(_db.habitLogs)..where((t) => t.id.equals(id))).go();
  }
}

final habitRepositoryProvider = Provider<HabitRepository>(
  (ref) =>
      HabitRepository(ref.watch(appDatabaseProvider), ref.watch(clockProvider)),
);
