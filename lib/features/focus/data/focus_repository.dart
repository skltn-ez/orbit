import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/core/time/kathmandu_day.dart';
import 'package:orbit/features/focus/domain/focus_engine.dart';
import 'package:orbit/features/habits/data/habit_repository.dart';

/// Persists the running focus session as JSON in `app_settings['focus.active']`
/// and writes finished focus blocks to `focus_sessions`.
///
/// Time is always derived from timestamps: a finished block is stored with
/// `endedAt = startedAt + focusedMs`, so `endedAt - startedAt` IS the focused
/// time (paused time excluded) and survives an app kill.
class FocusRepository {
  FocusRepository(this._db, Clock clock, {HabitRepository? habits})
    : _habits = habits ?? HabitRepository(_db, clock);

  final AppDatabase _db;
  final HabitRepository _habits;

  static const _activeKey = 'focus.active';

  // ---------------------------------------------------------------------
  // Active session (focus.active)
  // ---------------------------------------------------------------------

  /// Upserts the running session snapshot. Called on every state change so
  /// a kill at any point restores the exact block, round and pause state.
  Future<void> saveActiveSession(ActiveFocusSession session) {
    return _db
        .into(_db.appSettings)
        .insert(
          AppSettingsCompanion.insert(
            key: _activeKey,
            value: jsonEncode(session.toJson()),
          ),
          mode: InsertMode.insertOrReplace,
        );
  }

  /// The restored session, or null when none is stored or the JSON is
  /// corrupt (a bad snapshot must never brick the app).
  Future<ActiveFocusSession?> getActiveSession() async {
    final row = await (_db.select(
      _db.appSettings,
    )..where((t) => t.key.equals(_activeKey))).getSingleOrNull();
    if (row == null) return null;
    return _decode(row.value);
  }

  /// Live view of the active session — emits null when cleared.
  Stream<ActiveFocusSession?> watchActiveSession() {
    return (_db.select(
      _db.appSettings,
    )..where((t) => t.key.equals(_activeKey))).watch().map(
      (rows) => rows.isEmpty ? null : _decode(rows.first.value),
    );
  }

  ActiveFocusSession? _decode(String value) {
    try {
      return ActiveFocusSession.fromJson(
        jsonDecode(value) as Map<String, dynamic>,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> clearActiveSession() {
    return (_db.delete(
      _db.appSettings,
    )..where((t) => t.key.equals(_activeKey))).go();
  }

  // ---------------------------------------------------------------------
  // Finished sessions
  // ---------------------------------------------------------------------

  /// All focus sessions (running rows have `endedAt == null`), oldest first.
  Stream<List<FocusSession>> watchFocusSessions() {
    return (_db.select(_db.focusSessions)..orderBy([
      (t) => OrderingTerm.asc(t.startedAt),
    ]))
        .watch();
  }

  Future<List<FocusSession>> getFocusSessions() {
    return (_db.select(
      _db.focusSessions,
    )..orderBy([(t) => OrderingTerm.asc(t.startedAt)])).get();
  }

  /// Writes one finished FOCUS block to `focus_sessions` and runs the
  /// "Done by Focus" habit check. The active-session snapshot is left
  /// untouched — Pomodoro keeps running into its break/next round.
  Future<void> recordFocusBlock({
    required ActiveFocusSession session,
    required int focusedMs,
    required bool completed,
  }) {
    return _db.transaction(
      () => _insertRowAndMaybeTick(session, focusedMs, completed),
    );
  }

  /// Ends the whole session: writes the row (same rules as
  /// [recordFocusBlock]) and clears `focus.active`.
  Future<void> finishSession({
    required ActiveFocusSession session,
    required int focusedMs,
    required bool completed,
  }) {
    return _db.transaction(() async {
      await _insertRowAndMaybeTick(session, focusedMs, completed);
      await clearActiveSession();
    });
  }

  Future<void> _insertRowAndMaybeTick(
    ActiveFocusSession session,
    int focusedMs,
    bool completed,
  ) async {
    final ms = focusedMs < 0 ? 0 : focusedMs;
    final endedAt = session.startedAt + ms;
    await _db
        .into(_db.focusSessions)
        .insert(
          FocusSessionsCompanion.insert(
            startedAt: session.startedAt,
            endedAt: Value(endedAt),
            plannedMin: Value(session.plannedMin),
            mode: session.mode.name,
            habitId: Value(session.habitId),
            completed: Value(completed ? 1 : 0),
          ),
        );

    await _maybeTickHabit(session);
  }

  /// "Tick habit when done": once today's focused minutes for [session]'s
  /// habit reach `habits.focus_minutes`, the habit is logged for the day —
  /// through [HabitRepository.upsertHabitLog], and only when no log exists
  /// yet, so it is idempotent and never overwrites a manual entry.
  ///
  /// "Today" is the Kathmandu day containing the session's `startedAt`, the
  /// same day the stats engines attribute the minutes to.
  Future<void> _maybeTickHabit(ActiveFocusSession session) async {
    final habitId = session.habitId;
    if (habitId == null) return;

    final habit = await (_db.select(
      _db.habits,
    )..where((t) => t.id.equals(habitId))).getSingleOrNull();
    final focusMinutes = habit?.focusMinutes;
    if (habit == null || focusMinutes == null) return;

    final day = KathmanduDay.dayKey(
      DateTime.fromMillisecondsSinceEpoch(session.startedAt),
    );

    final existing = await (_db.select(_db.habitLogs)..where(
      (t) => t.habitId.equals(habitId) & t.day.equals(day),
    )).getSingleOrNull();
    if (existing != null) return;

    final todayMs = await _focusedMsForHabitOnDay(habitId, day);
    if (todayMs < focusMinutes * 60 * 1000) return;

    await _habits.upsertHabitLog(
      habitId: habitId,
      day: day,
      // 'check' habits tick at 1; count/duration habits tick at their
      // target so habitDayDone sees a finished day.
      value: habit.kind == 'check' ? 1 : (habit.target ?? 1),
    );
  }

  /// Sum of `endedAt - startedAt` (focused ms by construction) over the
  /// habit's finished sessions that started on Kathmandu [day].
  Future<int> _focusedMsForHabitOnDay(int habitId, String day) async {
    final rows = await (_db.select(_db.focusSessions)..where(
      (t) => t.habitId.equals(habitId) & t.endedAt.isNotNull(),
    )).get();
    var total = 0;
    for (final s in rows) {
      final sDay = KathmanduDay.dayKey(
        DateTime.fromMillisecondsSinceEpoch(s.startedAt),
      );
      if (sDay == day) total += s.endedAt! - s.startedAt;
    }
    return total;
  }
}

final focusRepositoryProvider = Provider<FocusRepository>(
  (ref) => FocusRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(clockProvider),
    habits: ref.watch(habitRepositoryProvider),
  ),
);
