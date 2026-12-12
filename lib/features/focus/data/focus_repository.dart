import 'package:drift/drift.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/core/time/kathmandu_day.dart';
import 'package:orbit/features/focus/domain/focus_engine.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dart:convert';

class FocusRepository {
  FocusRepository(this._db, this._clock);

  final AppDatabase _db;
  final Clock _clock;

  int get _nowMs => _clock().millisecondsSinceEpoch;

  Future<void> saveActiveSession(ActiveFocusSession session) async {
    await (_db.update(_db.appSettings)..where((t) => t.key.equals('focus.active')))
        .write(AppSettingsCompanion(
      key: const Value('focus.active'),
      value: Value(jsonEncode(session.toJson())),
    ));
    
    final existing = await (_db.select(_db.appSettings)..where((t) => t.key.equals('focus.active'))).getSingleOrNull();
    if (existing == null) {
      await _db.into(_db.appSettings).insert(AppSettingsCompanion.insert(
        key: 'focus.active',
        value: jsonEncode(session.toJson()),
      ));
    }
  }

  Future<ActiveFocusSession?> getActiveSession() async {
    final row = await (_db.select(_db.appSettings)..where((t) => t.key.equals('focus.active'))).getSingleOrNull();
    if (row == null) return null;
    return ActiveFocusSession.fromJson(jsonDecode(row.value) as Map<String, dynamic>);
  }

  Future<void> clearActiveSession() async {
    await (_db.delete(_db.appSettings)..where((t) => t.key.equals('focus.active'))).go();
  }

  Future<void> finishSession({
    required ActiveFocusSession session,
    required int endedAt,
    required bool completed,
  }) async {
    await _db.transaction(() async {
      await _db.into(_db.focusSessions).insert(FocusSessionsCompanion.insert(
        startedAt: session.startedAt,
        endedAt: Value(endedAt),
        plannedMin: Value(session.plannedMin),
        mode: session.mode.name,
        habitId: Value(session.habitId),
        completed: Value(completed ? 1 : 0),
      ));

      if (session.habitId != null && completed) {
        final habit = await (_db.select(_db.habits)..where((t) => t.id.equals(session.habitId!))).getSingleOrNull();
        if (habit != null && habit.focusMinutes != null) {
          final endedInstant = DateTime.fromMillisecondsSinceEpoch(endedAt);
          final day = KathmanduDay.dayKey(endedInstant);
          
          final ktmMidnight = KathmanduDay.fromDayKey(day)!;
          final dayStartMs = ktmMidnight.millisecondsSinceEpoch;
          
          final sessions = await (_db.select(_db.focusSessions)
            ..where((t) => t.habitId.equals(session.habitId!) & t.endedAt.isBiggerOrEqualValue(dayStartMs))).get();
            
          final totalFocusedMs = sessions.fold(0, (sum, s) {
            if (s.endedAt == null) return sum;
            return sum + (s.endedAt! - s.startedAt);
          });
          
          if (totalFocusedMs >= habit.focusMinutes! * 60 * 1000) {
             await (_db.into(_db.habitLogs).insert(HabitLogsCompanion.insert(
               habitId: session.habitId!,
               day: day,
               value: 1,
               createdAt: _nowMs,
             ), mode: InsertMode.insertOrReplace));
          }
        }
      }
      await clearActiveSession();
    });
  }
}

final focusRepositoryProvider = Provider<FocusRepository>(
  (ref) => FocusRepository(ref.watch(appDatabaseProvider), ref.watch(clockProvider)),
);
