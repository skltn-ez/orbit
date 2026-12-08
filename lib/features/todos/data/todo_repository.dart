import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart';
import '../../../core/db/providers.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/kathmandu_day.dart';
import '../../../core/utils/local_clock.dart';

/// CRUD + watch streams for to-dos (schema v5).
///
/// Ordering rule (docs/phase8/SPEC.md): open to-dos show overdue first, then
/// by due day, then the undated ones oldest-first. A due day before today is
/// "overdue" — the query does not need to know today, the natural date order
/// already puts those first; the UI only labels them.
class TodoRepository {
  TodoRepository(this._db, this._clock);

  final AppDatabase _db;
  final Clock _clock;

  int get _nowMs => _clock().millisecondsSinceEpoch;

  /// Open to-dos in display order.
  Stream<List<Todo>> watchOpen() {
    return (_db.select(_db.todos)
          ..where((t) => t.doneAt.isNull())
          ..orderBy([
            // NULL due days last, then earliest due day, then oldest first.
            (t) => OrderingTerm.asc(t.dueDay.isNull()),
            (t) => OrderingTerm.asc(t.dueDay),
            (t) => OrderingTerm.asc(t.createdAt),
            (t) => OrderingTerm.asc(t.id),
          ]))
        .watch();
  }

  /// To-dos finished on or after [sinceDay] ('YYYY-MM-DD'), newest first.
  Stream<List<Todo>> watchDoneSince(String sinceDay) {
    final sinceMs = _startOfDayMs(sinceDay);
    return (_db.select(_db.todos)
          ..where((t) => t.doneAt.isNotNull())
          ..where((t) => t.doneAt.isBiggerOrEqualValue(sinceMs))
          ..orderBy([
            (t) => OrderingTerm.desc(t.doneAt),
            (t) => OrderingTerm.desc(t.id),
          ]))
        .watch();
  }

  /// Every to-do, for tests and any future export.
  Future<List<Todo>> getAll() =>
      (_db.select(_db.todos)..orderBy([(t) => OrderingTerm.asc(t.id)])).get();

  /// Adds a to-do and returns its id. [title] is trimmed; the DB refuses
  /// anything outside 1..120 characters, so the caller validates first.
  Future<int> addTodo({required String title, String? dueDay}) {
    final clean = title.trim();
    return _db
        .into(_db.todos)
        .insert(
          TodosCompanion.insert(
            title: clean,
            dueDay: Value(dueDay),
            createdAt: _nowMs,
          ),
        );
  }

  /// Edits a to-do's title and/or due day. Omit [dueDay] to leave it alone;
  /// pass `clearDueDay: true` to remove the date.
  Future<void> editTodo(
    int id, {
    String? title,
    String? dueDay,
    bool clearDueDay = false,
  }) {
    return (_db.update(_db.todos)..where((t) => t.id.equals(id))).write(
      TodosCompanion(
        title: title == null ? const Value.absent() : Value(title.trim()),
        dueDay: clearDueDay
            ? const Value<String?>(null)
            : dueDay == null
            ? const Value.absent()
            : Value(dueDay),
      ),
    );
  }

  /// Ticks / un-ticks a to-do. Returns the new done state.
  Future<bool> toggleTodo(int id) async {
    final row = await (_db.select(
      _db.todos,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (row == null) return false;
    final done = row.doneAt == null;
    await (_db.update(_db.todos)..where((t) => t.id.equals(id))).write(
      TodosCompanion(doneAt: Value(done ? _nowMs : null)),
    );
    return done;
  }

  /// Hard delete. Returns the deleted row so the caller can offer Undo.
  Future<Todo?> deleteTodo(int id) async {
    final row = await (_db.select(
      _db.todos,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (row == null) return null;
    await (_db.delete(_db.todos)..where((t) => t.id.equals(id))).go();
    return row;
  }

  /// Puts a deleted to-do back exactly as it was (same id), for Undo.
  Future<void> restoreTodo(Todo todo) {
    return _db
        .into(_db.todos)
        .insert(
          TodosCompanion.insert(
            id: Value(todo.id),
            title: todo.title,
            dueDay: Value(todo.dueDay),
            doneAt: Value(todo.doneAt),
            createdAt: todo.createdAt,
            sortOrder: Value(todo.sortOrder),
          ),
          mode: InsertMode.insertOrReplace,
        );
  }

  /// Midnight (Kathmandu) of [dayKey], as the UTC instant the done-window
  /// boundary compares against. Kathmandu is a fixed UTC+05:45, so local
  /// midnight is 18:15 UTC on the day before.
  int _startOfDayMs(String dayKey) {
    final day = KathmanduDay.fromDayKey(dayKey)!;
    return DateTime.utc(
      day.year,
      day.month,
      day.day,
    ).subtract(kOrbitUtcOffset).millisecondsSinceEpoch;
  }
}

final todoRepositoryProvider = Provider<TodoRepository>(
  (ref) =>
      TodoRepository(ref.watch(appDatabaseProvider), ref.watch(clockProvider)),
);
