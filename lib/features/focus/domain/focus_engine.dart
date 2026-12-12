import 'package:orbit/core/time/clock.dart';

enum FocusMode { timer, pomodoro, flowtime }

/// Which block of a Pomodoro cycle is running. Timer and Flowtime sessions
/// only ever use [FocusPhase.focus]; Pomodoro alternates focus blocks with
/// short breaks. Breaks are never written to `focus_sessions` — only focus
/// blocks produce rows.
enum FocusPhase { focus, breakTime }

/// A running (or restorable) focus session.
///
/// All elapsed math derives from timestamps: [elapsedMs] is `now - startedAt
/// - pausedTotalMs`, so the state survives an app kill as long as the JSON
/// snapshot in `app_settings['focus.active']` is kept current.
///
/// For Pomodoro, [startedAt]/[pausedAt]/[pausedTotalMs] describe the CURRENT
/// block only — each block restarts them. [round] is the index (1-based) of
/// the focus block the session is in or heading into; during a break it is
/// already the upcoming focus round. [plannedMin] is the focus-block length,
/// [breakMin] the break length and [rounds] the number of focus blocks.
class ActiveFocusSession {
  final FocusMode mode;
  final int? plannedMin;
  final int? habitId;
  final int startedAt;
  final int? pausedAt;
  final int pausedTotalMs;
  final int round;
  final FocusPhase phase;
  final int breakMin;
  final int rounds;

  ActiveFocusSession({
    required this.mode,
    this.plannedMin,
    this.habitId,
    required this.startedAt,
    this.pausedAt,
    this.pausedTotalMs = 0,
    this.round = 1,
    this.phase = FocusPhase.focus,
    this.breakMin = 5,
    this.rounds = 4,
  });

  ActiveFocusSession copyWith({
    FocusMode? mode,
    int? plannedMin,
    int? habitId,
    int? startedAt,
    int? pausedAt,
    int? pausedTotalMs,
    int? round,
    FocusPhase? phase,
    int? breakMin,
    int? rounds,
    bool clearPlannedMin = false,
    bool clearHabitId = false,
    bool clearPausedAt = false,
  }) {
    return ActiveFocusSession(
      mode: mode ?? this.mode,
      plannedMin: clearPlannedMin ? null : (plannedMin ?? this.plannedMin),
      habitId: clearHabitId ? null : (habitId ?? this.habitId),
      startedAt: startedAt ?? this.startedAt,
      pausedAt: clearPausedAt ? null : (pausedAt ?? this.pausedAt),
      pausedTotalMs: pausedTotalMs ?? this.pausedTotalMs,
      round: round ?? this.round,
      phase: phase ?? this.phase,
      breakMin: breakMin ?? this.breakMin,
      rounds: rounds ?? this.rounds,
    );
  }

  Map<String, dynamic> toJson() => {
    'mode': mode.name,
    'plannedMin': plannedMin,
    'habitId': habitId,
    'startedAt': startedAt,
    'pausedAt': pausedAt,
    'pausedTotalMs': pausedTotalMs,
    'round': round,
    'phase': phase == FocusPhase.focus ? 'focus' : 'break',
    'breakMin': breakMin,
    'rounds': rounds,
  };

  /// Restores a session from its `focus.active` JSON. Throws on malformed
  /// input — callers that read untrusted storage should catch and treat the
  /// session as absent.
  factory ActiveFocusSession.fromJson(Map<String, dynamic> json) {
    final phaseRaw = json['phase'];
    return ActiveFocusSession(
      mode: FocusMode.values.byName(json['mode'] as String),
      plannedMin: (json['plannedMin'] as num?)?.toInt(),
      habitId: (json['habitId'] as num?)?.toInt(),
      startedAt: (json['startedAt'] as num).toInt(),
      pausedAt: (json['pausedAt'] as num?)?.toInt(),
      pausedTotalMs: (json['pausedTotalMs'] as num?)?.toInt() ?? 0,
      round: (json['round'] as num?)?.toInt() ?? 1,
      phase: phaseRaw == 'break' ? FocusPhase.breakTime : FocusPhase.focus,
      breakMin: (json['breakMin'] as num?)?.toInt() ?? 5,
      rounds: (json['rounds'] as num?)?.toInt() ?? 4,
    );
  }
}

/// Pure focus-session state machine. Time always comes from the injected
/// [Clock]; nothing here reads `DateTime.now()`.
class FocusEngine {
  final Clock clock;

  FocusEngine({required this.clock});

  int get _nowMs => clock().millisecondsSinceEpoch;

  /// Focused milliseconds in the current block, excluding paused time.
  /// Frozen while paused.
  int getElapsedMs(ActiveFocusSession session) {
    if (session.pausedAt != null) {
      return session.pausedAt! - session.startedAt - session.pausedTotalMs;
    }
    return _nowMs - session.startedAt - session.pausedTotalMs;
  }

  /// Planned length of the CURRENT block in ms, or null for Flowtime
  /// (which counts up and has no planned length).
  int? getBlockPlannedMs(ActiveFocusSession session) {
    if (session.mode == FocusMode.flowtime) return null;
    final minutes = session.mode == FocusMode.pomodoro &&
            session.phase == FocusPhase.breakTime
        ? session.breakMin
        : session.plannedMin;
    if (minutes == null) return null;
    return minutes * 60 * 1000;
  }

  /// Ms left in the current block, or null for Flowtime.
  int? getRemainingMs(ActiveFocusSession session) {
    final planned = getBlockPlannedMs(session);
    if (planned == null) return null;
    final left = planned - getElapsedMs(session);
    return left < 0 ? 0 : left;
  }

  /// Whether the current block has reached its planned length — the signal
  /// to advance (Pomodoro) or finish (Timer). Always false for Flowtime,
  /// which only ends when the user stops it.
  bool isBlockComplete(ActiveFocusSession session) {
    final planned = getBlockPlannedMs(session);
    if (planned == null) return false;
    return getElapsedMs(session) >= planned;
  }

  /// The value written to `focus_sessions.completed`: true once the planned
  /// time was reached — for Flowtime, once at least one minute was focused.
  bool isCompleted(ActiveFocusSession session) {
    if (session.mode == FocusMode.flowtime) {
      return getElapsedMs(session) >= 60 * 1000;
    }
    final planned = getBlockPlannedMs(session);
    if (planned == null) return false;
    return getElapsedMs(session) >= planned;
  }

  /// The session state after the current block completes, or null when the
  /// whole session is over (Timer done, Flowtime n/a, last Pomodoro focus
  /// block done). Returns [session] unchanged when the block is not complete.
  ///
  /// The next block starts at `now`; Pomodoro breaks carry the upcoming
  /// focus round in [ActiveFocusSession.round].
  ActiveFocusSession? advance(ActiveFocusSession session) {
    if (!isBlockComplete(session)) return session;
    if (session.mode != FocusMode.pomodoro) return null;

    if (session.phase == FocusPhase.breakTime) {
      return session.copyWith(
        phase: FocusPhase.focus,
        startedAt: _nowMs,
        clearPausedAt: true,
        pausedTotalMs: 0,
      );
    }
    if (session.round >= session.rounds) return null;
    return session.copyWith(
      phase: FocusPhase.breakTime,
      round: session.round + 1,
      startedAt: _nowMs,
      clearPausedAt: true,
      pausedTotalMs: 0,
    );
  }

  ActiveFocusSession pause(ActiveFocusSession session) {
    if (session.pausedAt != null) return session;
    return session.copyWith(pausedAt: _nowMs);
  }

  ActiveFocusSession resume(ActiveFocusSession session) {
    if (session.pausedAt == null) return session;
    return session.copyWith(
      clearPausedAt: true,
      pausedTotalMs:
          session.pausedTotalMs + (_nowMs - session.pausedAt!),
    );
  }
}
