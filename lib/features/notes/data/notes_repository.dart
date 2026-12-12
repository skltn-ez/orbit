import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart';
import '../../../core/db/providers.dart';
import '../../../core/time/clock.dart';

/// The Notes list filters (docs/redesign/REDESIGN-SPEC.md §6).
enum NoteFilter {
  /// Every note, newest first.
  all,

  /// Only pinned notes.
  pinned,

  /// Only notes tagged to a habit.
  habits,

  /// Only notes tagged to a day.
  days,
}

/// CRUD + watch streams for [Notes] (schema v8).
///
/// Timestamps are UTC milliseconds from the injected clock; `updatedAt` is
/// bumped on every content edit (not on a pin toggle) so the list stays
/// "newest edit first". Notes never leave the phone except inside the
/// user's own backup, and never reach Coach.
class NotesRepository {
  NotesRepository(this._db, this._clock);

  final AppDatabase _db;
  final Clock _clock;

  int get _nowMs => _clock().millisecondsSinceEpoch;

  /// Notes matching [filter] and [search], newest edit first. [search] is
  /// matched against title and body (SQLite `LIKE`, case-insensitive for
  /// ASCII). [habitId] narrows to one habit (the habit detail "See all").
  Stream<List<Note>> watchNotes({
    String search = '',
    NoteFilter filter = NoteFilter.all,
    int? habitId,
  }) {
    final query = _db.select(_db.notes)..orderBy([
      (t) => OrderingTerm.desc(t.updatedAt),
      (t) => OrderingTerm.desc(t.id),
    ]);

    final trimmed = search.trim();
    if (trimmed.isNotEmpty) {
      query.where((t) => t.title.contains(trimmed) | t.body.contains(trimmed));
    }
    switch (filter) {
      case NoteFilter.all:
        break;
      case NoteFilter.pinned:
        query.where((t) => t.pinned.equals(1));
      case NoteFilter.habits:
        query.where((t) => t.habitId.isNotNull());
      case NoteFilter.days:
        query.where((t) => t.dayKey.isNotNull());
    }
    if (habitId != null) {
      query.where((t) => t.habitId.equals(habitId));
    }
    return query.watch();
  }

  /// Creates a note and returns its id. [habitId] and [dayKey] are the
  /// optional independent tags.
  Future<int> createNote({
    required String title,
    required String body,
    bool pinned = false,
    int? habitId,
    String? dayKey,
  }) {
    final now = _nowMs;
    return _db
        .into(_db.notes)
        .insert(
          NotesCompanion.insert(
            createdAt: now,
            updatedAt: now,
            title: Value(title),
            body: Value(body),
            pinned: Value(pinned ? 1 : 0),
            habitId: Value(habitId),
            dayKey: Value(dayKey),
          ),
        );
  }

  /// Replaces a note's content, tag and pin state; bumps `updatedAt`.
  Future<void> updateNote(
    int id, {
    required String title,
    required String body,
    required bool pinned,
    int? habitId,
    String? dayKey,
  }) {
    return (_db.update(_db.notes)..where((t) => t.id.equals(id))).write(
      NotesCompanion(
        title: Value(title),
        body: Value(body),
        pinned: Value(pinned ? 1 : 0),
        habitId: Value(habitId),
        dayKey: Value(dayKey),
        updatedAt: Value(_nowMs),
      ),
    );
  }

  /// Pins or unpins without touching `updatedAt` — a pin is not an edit.
  Future<void> setPinned(int id, bool pinned) {
    return (_db.update(_db.notes)..where((t) => t.id.equals(id))).write(
      NotesCompanion(pinned: Value(pinned ? 1 : 0)),
    );
  }

  Future<void> deleteNote(int id) {
    return (_db.delete(_db.notes)..where((t) => t.id.equals(id))).go();
  }

  Future<Note?> getNote(int id) {
    return (_db.select(
      _db.notes,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  /// Live single note for the `/notes/:id` editor route.
  Stream<Note?> watchNote(int id) {
    return (_db.select(
      _db.notes,
    )..where((t) => t.id.equals(id))).watchSingleOrNull();
  }
}

final notesRepositoryProvider = Provider<NotesRepository>(
  (ref) =>
      NotesRepository(ref.watch(appDatabaseProvider), ref.watch(clockProvider)),
);
