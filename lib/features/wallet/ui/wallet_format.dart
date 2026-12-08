import '../../../core/time/kathmandu_day.dart';

/// 'YYYY-MM-DD' + n days (n may be negative). Same convention as the
/// fuel engine's addDays — duplicated here to keep features independent.
String walletAddDays(String dayKey, int n) {
  final d = KathmanduDay.fromDayKey(dayKey)!;
  final shifted = DateTime(d.year, d.month, d.day + n);
  return '${shifted.year}-${shifted.month.toString().padLeft(2, '0')}-${shifted.day.toString().padLeft(2, '0')}';
}

/// '2026-03-11' -> 'Today' / 'Yesterday' / 'Mon, 11 Mar' style label
/// relative to [today].
String walletDayLabel(String day, String today) {
  if (day == today) return 'Today';
  if (day == walletAddDays(today, -1)) return 'Yesterday';
  final d = KathmanduDay.fromDayKey(day)!;
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  // DateTime.weekday: Mon=1..Sun=7 — matches our label order.
  return '${weekdays[d.weekday - 1]}, ${d.day} ${months[d.month - 1]} ${d.year}';
}

/// 'YYYY-MM-DD' day key for [instant] in Kathmandu time.
String walletDayKeyOf(DateTime instant) => KathmanduDay.dayKey(instant);
