import 'package:orbit/core/time/clock.dart';

enum FocusMode { timer, pomodoro, flowtime }

class ActiveFocusSession {
  final FocusMode mode;
  final int? plannedMin;
  final int? habitId;
  final int startedAt;
  final int? pausedAt;
  final int pausedTotalMs;
  final int round;

  ActiveFocusSession({
    required this.mode,
    this.plannedMin,
    this.habitId,
    required this.startedAt,
    this.pausedAt,
    this.pausedTotalMs = 0,
    this.round = 1,
  });

  Map<String, dynamic> toJson() => {
    'mode': mode.name,
    'plannedMin': plannedMin,
    'habitId': habitId,
    'startedAt': startedAt,
    'pausedAt': pausedAt,
    'pausedTotalMs': pausedTotalMs,
    'round': round,
  };

  factory ActiveFocusSession.fromJson(Map<String, dynamic> json) => ActiveFocusSession(
    mode: FocusMode.values.byName(json['mode'] as String),
    plannedMin: json['plannedMin'] as int?,
    habitId: json['habitId'] as int?,
    startedAt: json['startedAt'] as int,
    pausedAt: json['pausedAt'] as int?,
    pausedTotalMs: (json['pausedTotalMs'] as num?)?.toInt() ?? 0,
    round: (json['round'] as num?)?.toInt() ?? 1,
  );
}

class FocusEngine {
  final Clock clock;

  FocusEngine({required this.clock});

  int getElapsedMs(ActiveFocusSession session) {
    final now = clock().millisecondsSinceEpoch;
    if (session.pausedAt != null) {
      return session.pausedAt! - session.startedAt - session.pausedTotalMs;
    }
    return now - session.startedAt - session.pausedTotalMs;
  }

  bool isCompleted(ActiveFocusSession session) {
    final elapsedMs = getElapsedMs(session);
    if (session.mode == FocusMode.flowtime) {
      return elapsedMs >= 60 * 1000;
    }
    if (session.plannedMin == null) return false;
    return elapsedMs >= session.plannedMin! * 60 * 1000;
  }

  ActiveFocusSession pause(ActiveFocusSession session) {
    if (session.pausedAt != null) return session;
    return ActiveFocusSession(
      mode: session.mode,
      plannedMin: session.plannedMin,
      habitId: session.habitId,
      startedAt: session.startedAt,
      pausedAt: clock().millisecondsSinceEpoch,
      pausedTotalMs: session.pausedTotalMs,
      round: session.round,
    );
  }

  ActiveFocusSession resume(ActiveFocusSession session) {
    if (session.pausedAt == null) return session;
    final now = clock().millisecondsSinceEpoch;
    return ActiveFocusSession(
      mode: session.mode,
      plannedMin: session.plannedMin,
      habitId: session.habitId,
      startedAt: session.startedAt,
      pausedAt: null,
      pausedTotalMs: session.pausedTotalMs + (now - session.pausedAt!),
      round: session.round,
    );
  }

  ActiveFocusSession startNextRound(ActiveFocusSession session) {
    return ActiveFocusSession(
      mode: session.mode,
      plannedMin: session.plannedMin,
      habitId: session.habitId,
      startedAt: clock().millisecondsSinceEpoch,
      pausedAt: null,
      pausedTotalMs: 0,
      round: session.round + 1,
    );
  }
}
