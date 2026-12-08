import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart';
import '../../../core/db/providers.dart';
import '../../../core/time/clock.dart';

/// CRUD + watch streams for the Plan tab (schema v4).
///
/// Weekly entries live in `plan_items` (archived, never hard-deleted, so
/// past occurrences keep their name); one-off entries live in `plan_events`
/// and are hard-deleted because nothing repeats. Times are integer minutes
/// since midnight in Asia/Kathmandu and days are 'YYYY-MM-DD' day keys — see
/// docs/phase5/SPEC.md. Schedule math itself lives in the pure engine, not
/// here.
class PlanRepository {
  PlanRepository(this._db, this._clock);

  final AppDatabase _db;
  final Clock _clock;

  int get _nowMs => _clock().millisecondsSinceEpoch;

  // ---- weekly items ----

  /// Weekly entries, by sort order then start time. Archived rows are
  /// excluded unless [includeArchived] (the engine filters them anyway;
  /// callers pass `includeArchived: true` so the list doesn't churn).
  Stream<List<PlanItem>> watchItems({bool includeArchived = false}) {
    final query = _db.select(_db.planItems)
      ..orderBy([
        (t) => OrderingTerm.asc(t.sortOrder),
        (t) => OrderingTerm.asc(t.startMinute),
        (t) => OrderingTerm.asc(t.id),
      ]);
    if (!includeArchived) query.where((t) => t.archivedAt.isNull());
    return query.watch();
  }

  /// One-shot read of all weekly entries (tests + the manage list later).
  Future<List<PlanItem>> getItems({bool includeArchived = false}) {
    final query = _db.select(_db.planItems)
      ..orderBy([
        (t) => OrderingTerm.asc(t.sortOrder),
        (t) => OrderingTerm.asc(t.startMinute),
        (t) => OrderingTerm.asc(t.id),
      ]);
    if (!includeArchived) query.where((t) => t.archivedAt.isNull());
    return query.get();
  }

  /// Creates a weekly entry and returns its id.
  ///
  /// [kind] is 'class' | 'training' | 'exam' | 'other'; [weekdayMask] is the
  /// Mon=1 … Sun=64 bitmask; [startMinute]/[endMinute] are minutes since
  /// midnight with `start < end`. [validFrom]/[validUntil] are optional
  /// inclusive 'YYYY-MM-DD' semester bounds.
  Future<int> addItem({
    required String name,
    required String kind,
    required int weekdayMask,
    required int startMinute,
    required int endMinute,
    String? location,
    String? note,
    String? validFrom,
    String? validUntil,
    int sortOrder = 0,
  }) {
    return _db
        .into(_db.planItems)
        .insert(
          PlanItemsCompanion.insert(
            name: name,
            kind: kind,
            weekdayMask: Value(weekdayMask),
            startMinute: startMinute,
            endMinute: endMinute,
            location: Value(location),
            note: Value(note),
            validFrom: Value(validFrom),
            validUntil: Value(validUntil),
            createdAt: _nowMs,
            sortOrder: Value(sortOrder),
          ),
        );
  }

  /// Updates a weekly entry. Scalar nulls mean "leave unchanged"; the
  /// nullable text columns are drift [Value]s so a caller can distinguish
  /// "keep" (`Value.absent()`) from "clear" (`Value(null)`).
  Future<void> updateItem(
    int id, {
    String? name,
    String? kind,
    int? weekdayMask,
    int? startMinute,
    int? endMinute,
    Value<String?>? location,
    Value<String?>? note,
    Value<String?>? validFrom,
    Value<String?>? validUntil,
    int? sortOrder,
  }) {
    return (_db.update(_db.planItems)..where((t) => t.id.equals(id))).write(
      PlanItemsCompanion(
        name: name == null ? const Value.absent() : Value(name),
        kind: kind == null ? const Value.absent() : Value(kind),
        weekdayMask: weekdayMask == null
            ? const Value.absent()
            : Value(weekdayMask),
        startMinute: startMinute == null
            ? const Value.absent()
            : Value(startMinute),
        endMinute: endMinute == null ? const Value.absent() : Value(endMinute),
        location: location ?? const Value.absent(),
        note: note ?? const Value.absent(),
        validFrom: validFrom ?? const Value.absent(),
        validUntil: validUntil ?? const Value.absent(),
        sortOrder: sortOrder == null ? const Value.absent() : Value(sortOrder),
      ),
    );
  }

  /// Soft-deletes a weekly entry — past occurrences keep the row's name.
  Future<void> archiveItem(int id) {
    return (_db.update(_db.planItems)..where((t) => t.id.equals(id)))
        .write(PlanItemsCompanion(archivedAt: Value(_nowMs)));
  }

  /// Undoes [archiveItem] (the delete snackbar's Undo).
  Future<void> unarchiveItem(int id) {
    return (_db.update(_db.planItems)..where((t) => t.id.equals(id)))
        .write(const PlanItemsCompanion(archivedAt: Value(null)));
  }

  /// Hard delete — only used by tests and data cleanup; the UI archives.
  Future<void> deleteItem(int id) {
    return (_db.delete(_db.planItems)..where((t) => t.id.equals(id))).go();
  }

  // ---- one-off events ----

  /// One-off entries, by day then start time.
  Stream<List<PlanEvent>> watchEvents() {
    return (_db.select(_db.planEvents)..orderBy([
          (t) => OrderingTerm.asc(t.day),
          (t) => OrderingTerm.asc(t.startMinute),
          (t) => OrderingTerm.asc(t.id),
        ]))
        .watch();
  }

  Future<List<PlanEvent>> getEvents() {
    return (_db.select(_db.planEvents)..orderBy([
          (t) => OrderingTerm.asc(t.day),
          (t) => OrderingTerm.asc(t.startMinute),
          (t) => OrderingTerm.asc(t.id),
        ]))
        .get();
  }

  /// Creates a one-off entry and returns its id.
  Future<int> addEvent({
    required String name,
    required String kind,
    required String day,
    required int startMinute,
    required int endMinute,
    String? location,
    String? note,
  }) {
    return _db
        .into(_db.planEvents)
        .insert(
          PlanEventsCompanion.insert(
            name: name,
            kind: kind,
            day: day,
            startMinute: startMinute,
            endMinute: endMinute,
            location: Value(location),
            note: Value(note),
            createdAt: _nowMs,
          ),
        );
  }

  /// Updates a one-off entry; see [updateItem] for the null/Value rules.
  Future<void> updateEvent(
    int id, {
    String? name,
    String? kind,
    String? day,
    int? startMinute,
    int? endMinute,
    Value<String?>? location,
    Value<String?>? note,
  }) {
    return (_db.update(_db.planEvents)..where((t) => t.id.equals(id))).write(
      PlanEventsCompanion(
        name: name == null ? const Value.absent() : Value(name),
        kind: kind == null ? const Value.absent() : Value(kind),
        day: day == null ? const Value.absent() : Value(day),
        startMinute: startMinute == null
            ? const Value.absent()
            : Value(startMinute),
        endMinute: endMinute == null ? const Value.absent() : Value(endMinute),
        location: location ?? const Value.absent(),
        note: note ?? const Value.absent(),
      ),
    );
  }

  /// Hard delete for a one-off entry (the Undo re-adds an identical row).
  Future<void> deleteEvent(int id) {
    return (_db.delete(_db.planEvents)..where((t) => t.id.equals(id))).go();
  }
}

final planRepositoryProvider = Provider<PlanRepository>(
  (ref) =>
      PlanRepository(ref.watch(appDatabaseProvider), ref.watch(clockProvider)),
);
