import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/features/focus/domain/focus_engine.dart';

void main() {
  late DateTime currentTime;
  late FocusEngine engine;

  setUp(() {
    currentTime = DateTime(2026, 1, 1, 10, 0);
    engine = FocusEngine(clock: () => currentTime);
  });

  void advance(Duration duration) {
    currentTime = currentTime.add(duration);
  }

  group('FocusEngine', () {
    test('elapsed time logic when running', () {
      final session = ActiveFocusSession(
        mode: FocusMode.timer,
        startedAt: currentTime.millisecondsSinceEpoch,
      );

      advance(const Duration(minutes: 5));
      expect(engine.getElapsedMs(session), 5 * 60 * 1000);
    });

    test('pause and resume logic', () {
      final start = currentTime.millisecondsSinceEpoch;
      var session = ActiveFocusSession(
        mode: FocusMode.timer,
        startedAt: start,
      );

      advance(const Duration(minutes: 5));
      session = engine.pause(session);

      advance(const Duration(minutes: 5));
      expect(engine.getElapsedMs(session), 5 * 60 * 1000);

      session = engine.resume(session);
      advance(const Duration(minutes: 5));

      expect(engine.getElapsedMs(session), 10 * 60 * 1000);
    });

    test('timer mode completion logic', () {
      final session = ActiveFocusSession(
        mode: FocusMode.timer,
        plannedMin: 25,
        startedAt: currentTime.millisecondsSinceEpoch,
      );

      expect(engine.isCompleted(session), false);
      advance(const Duration(minutes: 24, seconds: 59));
      expect(engine.isCompleted(session), false);
      advance(const Duration(seconds: 1));
      expect(engine.isCompleted(session), true);
    });

    test('flowtime mode completion logic (>= 1 min)', () {
      final session = ActiveFocusSession(
        mode: FocusMode.flowtime,
        startedAt: currentTime.millisecondsSinceEpoch,
      );

      expect(engine.isCompleted(session), false);
      advance(const Duration(seconds: 59));
      expect(engine.isCompleted(session), false);
      advance(const Duration(seconds: 1));
      expect(engine.isCompleted(session), true);
    });

    test('pomodoro round increment', () {
      var session = ActiveFocusSession(
        mode: FocusMode.pomodoro,
        plannedMin: 25,
        startedAt: currentTime.millisecondsSinceEpoch,
        round: 1,
      );

      advance(const Duration(minutes: 25));
      expect(engine.isCompleted(session), true);

      session = engine.startNextRound(session);
      expect(session.round, 2);
      expect(session.startedAt, currentTime.millisecondsSinceEpoch);
      expect(session.pausedAt, null);
      expect(session.pausedTotalMs, 0);
    });

    test('JSON serialization / kill-and-restore', () {
      final session = ActiveFocusSession(
        mode: FocusMode.pomodoro,
        plannedMin: 25,
        habitId: 42,
        startedAt: currentTime.millisecondsSinceEpoch,
        pausedAt: currentTime.millisecondsSinceEpoch + 1000,
        pausedTotalMs: 500,
        round: 3,
      );

      final json = session.toJson();
      final restored = ActiveFocusSession.fromJson(json);

      expect(restored.mode, FocusMode.pomodoro);
      expect(restored.plannedMin, 25);
      expect(restored.habitId, 42);
      expect(restored.startedAt, session.startedAt);
      expect(restored.pausedAt, session.pausedAt);
      expect(restored.pausedTotalMs, 500);
      expect(restored.round, 3);
    });
  });
}
