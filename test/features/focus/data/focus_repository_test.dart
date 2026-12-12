import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/time/kathmandu_day.dart';
import 'package:orbit/features/focus/data/focus_repository.dart';
import 'package:orbit/features/focus/domain/focus_engine.dart';

void main() {
  late AppDatabase db;
  late FocusRepository repo;
  late DateTime currentTime;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
    currentTime = DateTime(2026, 1, 1, 10, 0);
    repo = FocusRepository(db, () => currentTime);
  });

  tearDown(() async {
    await db.close();
  });

  test('save and restore active session', () async {
    final session = ActiveFocusSession(
      mode: FocusMode.timer,
      startedAt: currentTime.millisecondsSinceEpoch,
    );
    await repo.saveActiveSession(session);
    final restored = await repo.getActiveSession();
    expect(restored!.mode, FocusMode.timer);
    expect(restored.startedAt, session.startedAt);
  });

  test('finish session writes to db', () async {
    final session = ActiveFocusSession(
      mode: FocusMode.timer,
      startedAt: currentTime.millisecondsSinceEpoch,
    );
    await repo.finishSession(session: session, endedAt: currentTime.millisecondsSinceEpoch + 1000, completed: true);
    
    final sessions = await db.select(db.focusSessions).get();
    expect(sessions.length, 1);
    expect(sessions.first.completed, 1);
    
    final restored = await repo.getActiveSession();
    expect(restored == null, true);
  });

  test('habit auto-tick when focus_minutes target reached', () async {
    final habitId = await db.into(db.habits).insert(HabitsCompanion.insert(
      name: 'Reading',
      kind: 'check',
      focusMinutes: const Value(30),
      createdAt: currentTime.millisecondsSinceEpoch,
    ));

    final session = ActiveFocusSession(
      mode: FocusMode.timer,
      habitId: habitId,
      startedAt: currentTime.millisecondsSinceEpoch,
      plannedMin: 30,
    );

    final endedAt = currentTime.millisecondsSinceEpoch + 30 * 60 * 1000;
    await repo.finishSession(session: session, endedAt: endedAt, completed: true);

    final day = KathmanduDay.dayKey(DateTime.fromMillisecondsSinceEpoch(endedAt));
    final logs = await (db.select(db.habitLogs)..where((t) => t.habitId.equals(habitId) & t.day.equals(day))).get();
    expect(logs.length, 1);
    expect(logs.first.value, 1);
  });
}
