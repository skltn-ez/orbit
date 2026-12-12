/// Plain-data view of one finished (or running) focus session, plus the
/// shared minutes formatter. Kept free of drift/Flutter imports so the
/// Insights engine and Coach context can use it without pulling in the
/// database layer.
library;

/// The fields of a `focus_sessions` row the stats and Coach code need.
class FocusSessionInfo {
  const FocusSessionInfo({
    required this.startedAtMs,
    this.endedAtMs,
    this.habitId,
  });

  /// UTC milliseconds when the block started.
  final int startedAtMs;

  /// UTC milliseconds when the block ended; null while still running.
  final int? endedAtMs;

  /// The habit the session was linked to, if any.
  final int? habitId;
}

/// `45` -> `45m`, `250` -> `4h 10m`, `60` -> `1h`. The one formatter every
/// Focus surface (stats screen, Coach card, coach context) shares.
String formatFocusMinutes(int minutes) {
  if (minutes < 60) return '${minutes}m';
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  return rest == 0 ? '${hours}h' : '${hours}h ${rest}m';
}
