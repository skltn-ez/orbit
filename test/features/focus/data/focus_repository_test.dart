import 'package:drift/drift.dart' hide isNotNull, isNull;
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
  late FocusEngine engine;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
    currentTime = DateTime(2026, 1, 1, 10, 0);
    repo = FocusRepository(db, () => currentTime);
    engine = FocusEngine(clock: () => currentTime);
  });

  tearDown(() async {
    await db.close();
  });

  void advance(Duration d) => currentTime = currentTime.add(d);

  int ms(int minutes) => minutes * 60 * 1000;

  Future<int> insertHabit({int? focusMinutes, String kind = 'check', int? target}) {
    return db.into(db.habits).insert(
      HabitsCompanion.insert(
        name: 'Reading',
        kind: kind,
        focusMinutes: focusMinutes == null
            ? const Value.absent()
            : Value(focusMinutes),
        target: target == null ? const Value.absent() : Value(target),
        createdAt: currentTime.millisecondsSinceEpoch,
      ),
    );
  }

  Future<List<HabitLog>> logsFor(int habitId, String day) {
    return (db.select(db.habitLogs)..where(
      (t) => t.habitId.equals(habitId) & t.day.equals(day),
    )).get();
  }

  group('active session persistence', () {
    test('save and restore active session', () async {
      final session = ActiveFocusSession(
        mode: FocusMode.timer,
        plannedMin: 25,
        startedAt: currentTime.millisecondsSinceEpoch,
      );
      await repo.saveActiveSession(session);

      final restored = await repo.getActiveSession();
      expect(restored!.mode, FocusMode.timer);
      expect(restored.plannedMin, 25);
      expect(restored.startedAt, session.startedAt);
    });

    test('watchActiveSession emits the session then null after clear', () async {
      final events = <ActiveFocusSession?>[];
      final sub = repo.watchActiveSession().listen(events.add);
      await pumpEventQueue();

      final session = ActiveFocusSession(
        mode: FocusMode.flowtime,
        startedAt: currentTime.millisecondsSinceEpoch,
      );
      await repo.saveActiveSession(session);
      await pumpEventQueue();
      await repo.clearActiveSession();
      await pumpEventQueue();

      expect(events.length, greaterThanOrEqualTo(3));
      expect(events.first, isNull);
      expect(events[events.length - 2]!.mode, FocusMode.flowtime);
      expect(events.last, isNull);
      await sub.cancel();
    });

    test('restores after a simulated kill: new repository, same DB, '
        'elapsed correct and paused time excluded', () async {
      var session = ActiveFocusSession(
        mode: FocusMode.timer,
        plannedMin: 45,
        startedAt: currentTime.millisecondsSinceEpoch,
      );
      await repo.saveActiveSession(session);

      // 10 minutes run, then a 30 minute pause is persisted, then the app
      // "dies" — a brand new repository instance reads the same DB.
      advance(const Duration(minutes: 10));
      session = engine.pause(session);
      await repo.saveActiveSession(session);
      advance(const Duration(minutes: 30));

      final restoredRepo = FocusRepository(db, () => currentTime);
      final restored = await restoredRepo.getActiveSession();
      expect(restored, isNotNull);
      expect(restored!.mode, FocusMode.timer);
      expect(restored.plannedMin, 45);
      expect(restored.pausedAt, isNotNull);
      // While paused the elapsed clock is frozen at 10 minutes.
      expect(engine.getElapsedMs(restored), ms(10));

      // Resume after "relaunch": the 30 paused minutes stay excluded.
      final resumed = engine.resume(restored);
      await restoredRepo.saveActiveSession(resumed);
      advance(const Duration(minutes: 15));

      final again = await restoredRepo.getActiveSession();
      expect(engine.getElapsedMs(again!), ms(25));
      expect(engine.getRemainingMs(again), ms(20));
    });

    test('corrupt focus.active JSON restores as null, not a crash', () async {
      await db.into(db.appSettings).insert(
        AppSettingsCompanion.insert(key: 'focus.active', value: '{oops'),
      );
      expect(await repo.getActiveSession(), isNull);
    });
  });

  group('finishSession', () {
    test('writes the row with endedAt = startedAt + focusedMs and clears '
        'focus.active', () async {
      final session = ActiveFocusSession(
        mode: FocusMode.timer,
        plannedMin: 25,
        startedAt: currentTime.millisecondsSinceEpoch,
      );
      await repo.saveActiveSession(session);
      advance(const Duration(minutes: 25));

      final focusedMs = engine.getElapsedMs(session);
      await repo.finishSession(
        session: session,
        focusedMs: focusedMs,
        completed: engine.isCompleted(session),
      );

      final rows = await db.select(db.focusSessions).get();
      expect(rows, hasLength(1));
      expect(rows.single.startedAt, session.startedAt);
      expect(rows.single.endedAt, session.startedAt + ms(25));
      expect(rows.single.endedAt! - rows.single.startedAt, ms(25));
      expect(rows.single.mode, 'timer');
      expect(rows.single.plannedMin, 25);
      expect(rows.single.completed, 1);
      expect(await repo.getActiveSession(), isNull);
    });

    test('paused time is excluded from the stored focused duration', () async {
      var session = ActiveFocusSession(
        mode: FocusMode.timer,
        plannedMin: 30,
        startedAt: currentTime.millisecondsSinceEpoch,
      );
      advance(const Duration(minutes: 20));
      session = engine.pause(session);
      advance(const Duration(minutes: 50)); // long break, app stays open
      session = engine.resume(session);
      advance(const Duration(minutes: 5));
      await repo.saveActiveSession(session);

      await repo.finishSession(
        session: session,
        focusedMs: engine.getElapsedMs(session),
        completed: engine.isCompleted(session),
      );

      final row = (await db.select(db.focusSessions).get()).single;
      expect(row.endedAt! - row.startedAt, ms(25));
      expect(row.completed, 0); // 25 < 30 planned
    });
  });

  group('habit auto-tick (Done by Focus)', () {
    String todayKey() =>
        KathmanduDay.dayKey(DateTime.fromMillisecondsSinceEpoch(
          currentTime.millisecondsSinceEpoch,
        ));

    test('below the focus_minutes threshold nothing is logged', () async {
      final habitId = await insertHabit(focusMinutes: 30);
      final session = ActiveFocusSession(
        mode: FocusMode.timer,
        habitId: habitId,
        plannedMin: 20,
        startedAt: currentTime.millisecondsSinceEpoch,
      );

      await repo.finishSession(
        session: session,
        focusedMs: ms(20),
        completed: false,
      );

      expect(await logsFor(habitId, todayKey()), isEmpty);
    });

    test('reaching focus_minutes ticks the habit once', () async {
      final habitId = await insertHabit(focusMinutes: 30);
      final session = ActiveFocusSession(
        mode: FocusMode.timer,
        habitId: habitId,
        plannedMin: 30,
        startedAt: currentTime.millisecondsSinceEpoch,
      );

      await repo.finishSession(
        session: session,
        focusedMs: ms(30),
        completed: true,
      );

      final logs = await logsFor(habitId, todayKey());
      expect(logs, hasLength(1));
      expect(logs.single.value, 1);
    });

    test('minutes accumulate across sessions before the tick', () async {
      final habitId = await insertHabit(focusMinutes: 30);
      ActiveFocusSession sessionAt(int startOffsetMin) =>
          ActiveFocusSession(
            mode: FocusMode.timer,
            habitId: habitId,
            plannedMin: 20,
            startedAt:
                currentTime.millisecondsSinceEpoch + startOffsetMin * 60000,
          );

      await repo.finishSession(
        session: sessionAt(0),
        focusedMs: ms(20),
        completed: false,
      );
      expect(await logsFor(habitId, todayKey()), isEmpty);

      await repo.finishSession(
        session: sessionAt(30),
        focusedMs: ms(20),
        completed: false,
      );
      final logs = await logsFor(habitId, todayKey());
      expect(logs, hasLength(1));
    });

    test('a second session does not double-tick or overwrite the log', () async {
      final habitId = await insertHabit(focusMinutes: 30);
      Future<void> runSession(int startOffsetMin) => repo.finishSession(
        session: ActiveFocusSession(
          mode: FocusMode.timer,
          habitId: habitId,
          plannedMin: 30,
          startedAt:
              currentTime.millisecondsSinceEpoch + startOffsetMin * 60000,
        ),
        focusedMs: ms(30),
        completed: true,
      );

      await runSession(0);
      await runSession(60);

      final logs = await logsFor(habitId, todayKey());
      expect(logs, hasLength(1));
      expect(logs.single.value, 1);
    });

    test('an existing manual log is never overwritten', () async {
      final habitId = await insertHabit(focusMinutes: 30);
      await repo.finishSession(
        session: ActiveFocusSession(
          mode: FocusMode.timer,
          habitId: habitId,
          plannedMin: 30,
          startedAt: currentTime.millisecondsSinceEpoch,
        ),
        focusedMs: ms(30),
        completed: true,
      );
      // Simulate the user editing the log value afterwards.
      await (db.update(db.habitLogs)..where((t) => t.habitId.equals(habitId)))
          .write(const HabitLogsCompanion(value: Value(7)));

      await repo.finishSession(
        session: ActiveFocusSession(
          mode: FocusMode.timer,
          habitId: habitId,
          plannedMin: 30,
          startedAt: currentTime.millisecondsSinceEpoch + 3600000,
        ),
        focusedMs: ms(30),
        completed: true,
      );

      final logs = await logsFor(habitId, todayKey());
      expect(logs.single.value, 7);
    });

    test('a habit without focus_minutes never ticks', () async {
      final habitId = await insertHabit();
      await repo.finishSession(
        session: ActiveFocusSession(
          mode: FocusMode.timer,
          habitId: habitId,
          plannedMin: 60,
          startedAt: currentTime.millisecondsSinceEpoch,
        ),
        focusedMs: ms(60),
        completed: true,
      );
      expect(await logsFor(habitId, todayKey()), isEmpty);
    });

    test('a stopped (not completed) session still counts its minutes', () async {
      final habitId = await insertHabit(focusMinutes: 20);
      await repo.finishSession(
        session: ActiveFocusSession(
          mode: FocusMode.timer,
          habitId: habitId,
          plannedMin: 45,
          startedAt: currentTime.millisecondsSinceEpoch,
        ),
        focusedMs: ms(25),
        completed: false,
      );
      expect(await logsFor(habitId, todayKey()), hasLength(1));
    });

    test('count habits tick at their target', () async {
      final habitId = await insertHabit(
        kind: 'count',
        target: 8,
        focusMinutes: 15,
      );
      await repo.finishSession(
        session: ActiveFocusSession(
          mode: FocusMode.timer,
          habitId: habitId,
          plannedMin: 15,
          startedAt: currentTime.millisecondsSinceEpoch,
        ),
        focusedMs: ms(15),
        completed: true,
      );
      final logs = await logsFor(habitId, todayKey());
      expect(logs.single.value, 8);
    });
  });
}
