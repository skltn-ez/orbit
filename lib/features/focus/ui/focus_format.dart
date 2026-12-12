/// Formats a focus duration as `MM:SS`.
///
/// [countdown] rounds the milliseconds up so a fresh 25-minute block reads
/// `25:00` on its first frame, then `24:59` after a second. Count-up modes
/// floor instead, so Flowtime starts at `00:00`.
String formatFocusClock(int milliseconds, {bool countdown = false}) {
  final safe = milliseconds < 0 ? 0 : milliseconds;
  final totalSeconds = countdown
      ? (safe / Duration.millisecondsPerSecond).ceil()
      : safe ~/ Duration.millisecondsPerSecond;
  final minutes = totalSeconds ~/ 60;
  final seconds = totalSeconds % 60;
  return '${minutes.toString().padLeft(2, '0')}:'
      '${seconds.toString().padLeft(2, '0')}';
}

/// Formats an instant as the 12-hour `Ends at 7:54 PM` line. The clock is the
/// injected app clock (never `DateTime.now()` here).
String formatFocusEndsAt(DateTime instant) {
  final hour = switch (instant.hour) {
    0 => 12,
    final h when h > 12 => h - 12,
    final h => h,
  };
  final minute = instant.minute.toString().padLeft(2, '0');
  final suffix = instant.hour >= 12 ? 'PM' : 'AM';
  return 'Ends at $hour:$minute $suffix';
}
