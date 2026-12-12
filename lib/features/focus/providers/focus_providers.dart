import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/prefs/prefs_providers.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/core/time/day_key.dart';
import 'package:orbit/features/focus/data/focus_repository.dart';
import 'package:orbit/features/focus/domain/focus_engine.dart';
import 'package:orbit/features/focus/domain/focus_stats.dart';

final focusEngineProvider = Provider<FocusEngine>(
  (ref) => FocusEngine(clock: ref.watch(clockProvider)),
);

/// The running session, restored from `focus.active` — emits a fresh value
/// whenever the snapshot changes and null when no session is active.
final activeFocusSessionProvider = StreamProvider<ActiveFocusSession?>(
  (ref) => ref.watch(focusRepositoryProvider).watchActiveSession(),
);

/// Every persisted focus session, oldest first.
final focusSessionsProvider = StreamProvider<List<FocusSession>>(
  (ref) => ref.watch(focusRepositoryProvider).watchFocusSessions(),
);

/// The Focus stats screen's numbers: tiles, streak, Week/Month/Year bars,
/// minutes by habit and the 90-day heatmap. Null until the first sessions
/// stream emission. Week bars are Monday-start (`weekStartWeekdayProvider`).
final focusStatsProvider = Provider<FocusStatsSnapshot?>((ref) {
  final sessions = ref.watch(focusSessionsProvider).value;
  if (sessions == null) return null;
  return FocusStatsEngine.snapshot(
    sessions,
    todayKey: ref.watch(dayKeyProvider),
    firstWeekday: ref.watch(weekStartWeekdayProvider),
  );
});

/// Drives the focus session lifecycle. All timing goes through
/// [FocusEngine]'s clock; every mutation rewrites `focus.active` so a kill
/// at any point restores the exact state.
class FocusController {
  FocusController(this._repository, this._engine);

  final FocusRepository _repository;
  final FocusEngine _engine;

  /// Timer custom lengths are 5–180 minutes (spec section 7).
  static const minPlannedMinutes = 5;
  static const maxPlannedMinutes = 180;

  /// Pomodoro defaults: 25 focus / 5 break x 4 rounds.
  static const defaultFocusMinutes = 25;
  static const defaultBreakMinutes = 5;
  static const defaultRounds = 4;

  Future<ActiveFocusSession?> active() => _repository.getActiveSession();

  /// Starts a new session. Any session already running is stopped first so
  /// its focused time is recorded rather than silently dropped.
  Future<ActiveFocusSession> start({
    required FocusMode mode,
    int? plannedMin,
    int? habitId,
  }) async {
    final existing = await _repository.getActiveSession();
    if (existing != null) await stop();

    final minutes = mode == FocusMode.flowtime
        ? null
        : (plannedMin ?? defaultFocusMinutes);
    if (minutes != null &&
        (minutes < minPlannedMinutes || minutes > maxPlannedMinutes)) {
      throw ArgumentError.value(
        minutes,
        'plannedMin',
        'must be $minPlannedMinutes-$maxPlannedMinutes minutes',
      );
    }

    final session = ActiveFocusSession(
      mode: mode,
      plannedMin: minutes,
      habitId: habitId,
      startedAt: _engine.clock().millisecondsSinceEpoch,
      round: 1,
      phase: FocusPhase.focus,
      breakMin: defaultBreakMinutes,
      rounds: defaultRounds,
    );
    await _repository.saveActiveSession(session);
    return session;
  }

  Future<ActiveFocusSession?> pause() =>
      _mutate((s) => _engine.pause(s));

  Future<ActiveFocusSession?> resume() =>
      _mutate((s) => _engine.resume(s));

  Future<ActiveFocusSession?> _mutate(
    ActiveFocusSession Function(ActiveFocusSession) transform,
  ) async {
    final session = await _repository.getActiveSession();
    if (session == null) return null;
    final next = transform(session);
    if (!identical(next, session)) {
      await _repository.saveActiveSession(next);
    }
    return next;
  }

  /// Advances completed blocks: writes a row for each finished FOCUS block
  /// (Pomodoro breaks are skipped, never saved), moves the session into its
  /// break/next round, and finishes the session entirely when the last block
  /// completes. Safe to call on every tick and after a restore — it is a
  /// no-op while the current block is still running.
  ///
  /// Returns the active session, or null when the session has finished.
  Future<ActiveFocusSession?> sync() async {
    final restored = await _repository.getActiveSession();
    if (restored == null) return null;
    var session = restored;

    while (_engine.isBlockComplete(session)) {
      final focusedMs = _engine.getElapsedMs(session);
      final completed = _engine.isCompleted(session);
      final isFocusBlock =
          session.mode != FocusMode.pomodoro ||
          session.phase == FocusPhase.focus;
      final next = _engine.advance(session);

      if (next == null) {
        await _repository.finishSession(
          session: session,
          focusedMs: focusedMs,
          completed: completed,
        );
        return null;
      }
      if (isFocusBlock) {
        await _repository.recordFocusBlock(
          session: session,
          focusedMs: focusedMs,
          completed: completed,
        );
      }
      session = next;
      await _repository.saveActiveSession(session);
    }
    return session;
  }

  /// Stops the session early: writes a row for the current focus block
  /// (a Pomodoro break writes nothing — breaks are never saved) and clears
  /// `focus.active`.
  Future<void> stop() async {
    final restored = await _repository.getActiveSession();
    if (restored == null) return;
    final session = restored;
    final isFocusBlock =
        session.mode != FocusMode.pomodoro ||
        session.phase == FocusPhase.focus;
    if (isFocusBlock) {
      await _repository.finishSession(
        session: session,
        focusedMs: _engine.getElapsedMs(session),
        completed: _engine.isCompleted(session),
      );
    } else {
      await _repository.clearActiveSession();
    }
  }
}

final focusControllerProvider = Provider<FocusController>(
  (ref) => FocusController(
    ref.watch(focusRepositoryProvider),
    ref.watch(focusEngineProvider),
  ),
);
