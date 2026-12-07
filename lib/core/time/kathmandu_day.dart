import '../utils/local_clock.dart';

/// Calendar-day helpers for Asia/Kathmandu (UTC+05:45, no DST).
///
/// Days are stored as TEXT 'YYYY-MM-DD' in Kathmandu local time — never as
/// timestamps — so "what day was this" cannot shift with time zones. All
/// functions take an [instant] (UTC-based [DateTime]); the current instant
/// should come from the injectable `clockProvider`, never `DateTime.now()`
/// in feature code.
abstract final class KathmanduDay {
  /// [instant] expressed as Kathmandu wall-clock time (isUtc == false).
  static DateTime wallClock(DateTime instant) => orbitNow(instant);

  /// 'YYYY-MM-DD' day key for [instant] in Kathmandu.
  static String dayKey(DateTime instant) {
    final d = wallClock(instant);
    return _key(d.year, d.month, d.day);
  }

  /// 'YYYY-MM' month key for [instant] in Kathmandu.
  static String monthKey(DateTime instant) {
    final d = wallClock(instant);
    return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';
  }

  /// Parses a 'YYYY-MM-DD' key into a local [DateTime] at midnight, or null
  /// if the key is malformed or not a real calendar date.
  static DateTime? fromDayKey(String key) {
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(key);
    if (match == null) return null;
    final y = int.parse(match.group(1)!);
    final m = int.parse(match.group(2)!);
    final d = int.parse(match.group(3)!);
    final date = DateTime(y, m, d);
    // Reject overflow dates like 2026-02-31 (DateTime normalises them).
    if (date.year != y || date.month != m || date.day != d) return null;
    return date;
  }

  /// Whether [key] is a valid 'YYYY-MM-DD' calendar date.
  static bool isValidDayKey(String key) => fromDayKey(key) != null;

  /// Whether [key] is a valid 'YYYY-MM' month key.
  static bool isValidMonthKey(String key) {
    final match = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(key);
    if (match == null) return false;
    final m = int.parse(match.group(2)!);
    return m >= 1 && m <= 12;
  }

  static String _key(int y, int m, int d) =>
      '${y.toString().padLeft(4, '0')}-${m.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';
}
