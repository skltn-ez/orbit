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

  int ms(int minutes) => minutes * 60 * 1000;

  group('FocusEngine elapsed/pause', () {
    test('elapsed time while running', () {
      final session = ActiveFocusSession(
        mode: FocusMode.timer,
        startedAt: currentTime.millisecondsSinceEpoch,
      );

      advance(const Duration(minutes: 5));
      expect(engine.getElapsedMs(session), ms(5));
      expect(engine.getRemainingMs(session), isNull);
    });

    test('pause freezes elapsed, resume excludes paused time', () {
      final session = ActiveFocusSession(
        mode: FocusMode.timer,
        plannedMin: 25,
        startedAt: currentTime.millisecondsSinceEpoch,
      );

      advance(const Duration(minutes: 5));
      final paused = engine.pause(session);
      expect(paused.pausedAt, currentTime.millisecondsSinceEpoch);

      advance(const Duration(minutes: 30));
      expect(engine.getElapsedMs(paused), ms(5));
      expect(engine.isBlockComplete(paused), false);

      final resumed = engine.resume(paused);
      expect(resumed.pausedAt, isNull);
      expect(resumed.pausedTotalMs, ms(30));

      advance(const Duration(minutes: 5));
      expect(engine.getElapsedMs(resumed), ms(10));
      expect(engine.getRemainingMs(resumed), ms(15));
    });

    test('pause is idempotent and resume without pause is a no-op', () {
      final session = ActiveFocusSession(
        mode: FocusMode.timer,
        startedAt: currentTime.millisecondsSinceEpoch,
      );
      final paused = engine.pause(session);
      expect(engine.pause(paused).pausedAt, paused.pausedAt);
      expect(engine.resume(session).pausedTotalMs, 0);
    });
  });

  group('completion rules', () {
    test('timer completes only when planned time is reached', () {
      final session = ActiveFocusSession(
        mode: FocusMode.timer,
        plannedMin: 25,
        startedAt: currentTime.millisecondsSinceEpoch,
      );

      expect(engine.isBlockComplete(session), false);
      advance(const Duration(minutes: 24, seconds: 59));
      expect(engine.isBlockComplete(session), false);
      expect(engine.isCompleted(session), false);
      advance(const Duration(seconds: 1));
      expect(engine.isBlockComplete(session), true);
      expect(engine.isCompleted(session), true);
    });

    test('timer without plannedMin never completes', () {
      final session = ActiveFocusSession(
        mode: FocusMode.timer,
        startedAt: currentTime.millisecondsSinceEpoch,
      );
      advance(const Duration(hours: 3));
      expect(engine.isBlockComplete(session), false);
      expect(engine.isCompleted(session), false);
    });

    test('flowtime completes (flag) at >= 1 min but never auto-ends', () {
      final session = ActiveFocusSession(
        mode: FocusMode.flowtime,
        startedAt: currentTime.millisecondsSinceEpoch,
      );

      expect(engine.isCompleted(session), false);
      advance(const Duration(seconds: 59));
      expect(engine.isCompleted(session), false);
      advance(const Duration(seconds: 1));
      expect(engine.isCompleted(session), true);
      // Flowtime has no planned length: the block never "completes".
      expect(engine.isBlockComplete(session), false);
      expect(engine.getRemainingMs(session), isNull);
      expect(engine.advance(session), same(session));
    });

    test('paused time does not count toward completion', () {
      var session = ActiveFocusSession(
        mode: FocusMode.timer,
        plannedMin: 25,
        startedAt: currentTime.millisecondsSinceEpoch,
      );
      advance(const Duration(minutes: 20));
      session = engine.pause(session);
      advance(const Duration(minutes: 20));
      session = engine.resume(session);
      advance(const Duration(minutes: 4, seconds: 59));
      expect(engine.isCompleted(session), false);
      advance(const Duration(seconds: 1));
      expect(engine.isCompleted(session), true);
    });
  });

  group('pomodoro rounds', () {
    ActiveFocusSession pomodoro({int round = 1, FocusPhase phase = FocusPhase.focus}) {
      return ActiveFocusSession(
        mode: FocusMode.pomodoro,
        plannedMin: 25,
        breakMin: 5,
        rounds: 4,
        round: round,
        phase: phase,
        startedAt: currentTime.millisecondsSinceEpoch,
      );
    }

    test('focus block completes after plannedMin, then a break starts', () {
      var session = pomodoro();
      advance(const Duration(minutes: 25));

      expect(engine.isBlockComplete(session), true);
      expect(engine.isCompleted(session), true);

      final next = engine.advance(session);
      expect(next, isNotNull);
      expect(next!.phase, FocusPhase.breakTime);
      expect(next.round, 2); // upcoming focus round
      expect(next.startedAt, currentTime.millisecondsSinceEpoch);
      expect(next.pausedAt, isNull);
      expect(next.pausedTotalMs, 0);
      // The break plans 5 minutes, not the 25-minute focus length.
      expect(engine.getBlockPlannedMs(next), ms(5));
    });

    test('break completes into the next focus round', () {
      var session = pomodoro(phase: FocusPhase.breakTime, round: 2);
      advance(const Duration(minutes: 5));

      expect(engine.isBlockComplete(session), true);
      final next = engine.advance(session);
      expect(next!.phase, FocusPhase.focus);
      expect(next.round, 2);
      expect(engine.getBlockPlannedMs(next), ms(25));
    });

    test('advance is a no-op before the block completes', () {
      final session = pomodoro();
      advance(const Duration(minutes: 10));
      expect(engine.advance(session), same(session));
    });

    test('session ends after the last focus round — no trailing break', () {
      final session = pomodoro(round: 4);
      advance(const Duration(minutes: 25));
      expect(engine.advance(session), isNull);
    });

    test('full 4-round cycle produces 4 focus blocks and 3 breaks', () {
      var session = pomodoro();
      final focusBlocks = <ActiveFocusSession>[];
      final breaks = <ActiveFocusSession>[];

      for (var i = 0; i < 10; i++) {
        // Run until the current block completes, then advance.
        final plannedMin = session.phase == FocusPhase.focus
            ? session.plannedMin!
            : session.breakMin;
        advance(Duration(minutes: plannedMin));
        if (!engine.isBlockComplete(session)) break;
        final next = engine.advance(session);
        if (session.phase == FocusPhase.focus) {
          focusBlocks.add(session);
        } else {
          breaks.add(session);
        }
        if (next == null) break;
        session = next;
      }

      expect(focusBlocks.length, 4);
      expect(breaks.length, 3);
      expect(session.phase, FocusPhase.focus);
      expect(session.round, 4);
    });
  });

  group('JSON round-trip', () {
    test('serializes every field including pomodoro phase', () {
      final session = ActiveFocusSession(
        mode: FocusMode.pomodoro,
        plannedMin: 25,
        habitId: 42,
        startedAt: currentTime.millisecondsSinceEpoch,
        pausedAt: currentTime.millisecondsSinceEpoch + 1000,
        pausedTotalMs: 500,
        round: 3,
        phase: FocusPhase.breakTime,
        breakMin: 5,
        rounds: 4,
      );

      final restored = ActiveFocusSession.fromJson(session.toJson());

      expect(restored.mode, FocusMode.pomodoro);
      expect(restored.plannedMin, 25);
      expect(restored.habitId, 42);
      expect(restored.startedAt, session.startedAt);
      expect(restored.pausedAt, session.pausedAt);
      expect(restored.pausedTotalMs, 500);
      expect(restored.round, 3);
      expect(restored.phase, FocusPhase.breakTime);
      expect(restored.breakMin, 5);
      expect(restored.rounds, 4);
    });

    test('old JSON without phase/rounds fields restores as round 1 focus', () {
      final restored = ActiveFocusSession.fromJson({
        'mode': 'timer',
        'plannedMin': 15,
        'habitId': null,
        'startedAt': 1000,
        'pausedAt': null,
        'pausedTotalMs': 0,
        'round': 1,
      });

      expect(restored.phase, FocusPhase.focus);
      expect(restored.breakMin, 5);
      expect(restored.rounds, 4);
    });
  });
}
