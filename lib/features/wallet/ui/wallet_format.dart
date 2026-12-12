import '../../../core/db/app_database.dart';
import '../../../core/money/paisa.dart';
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

/// Short label for the sheet's date button: 'Today', 'Yesterday' or
/// 'Thu 10'.
String walletDayShortLabel(String day, String today) {
  if (day == today) return 'Today';
  if (day == walletAddDays(today, -1)) return 'Yesterday';
  final d = KathmanduDay.fromDayKey(day)!;
  const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  return '${weekdays[d.weekday - 1]} ${d.day}';
}

/// One line in the date wheel: 'Today', 'Yesterday', 'Thu 10 Dec', ...
String walletDayWheelLabel(String day, String today) {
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
  return '${weekdays[d.weekday - 1]} ${d.day} ${months[d.month - 1]}';
}

/// How many days the transaction sheet's date wheel offers: today and the
/// 365 days before it (an older entry being edited adds its own day). Never
/// a future day.
const int walletDateWheelDays = 366;

/// 'YYYY-MM-DD' day key for [instant] in Kathmandu time.
String walletDayKeyOf(DateTime instant) => KathmanduDay.dayKey(instant);

/// Compact rupee label for tight spaces (donut centre etc.):
/// `< 1000` -> plain [formatPaisa] (`Rs 750`, `Rs 250.50`),
/// `1,000..99,999` -> `Rs X.XK` (`Rs 10.1K`, `Rs 1K`),
/// `>= 1,00,000` -> `Rs X.XL` (`Rs 1.2L`, `Rs 15L`).
String formatPaisaShort(int paisa) {
  final absPaisa = paisa.abs();
  if (absPaisa < 100000) {
    return formatPaisa(paisa);
  }
  final prefix = paisa < 0 ? '-Rs ' : 'Rs ';
  final rupees = absPaisa / 100;
  if (rupees >= 100000) {
    return '$prefix${_trimTrailingZero((rupees / 100000).toStringAsFixed(1))}L';
  }
  return '$prefix${_trimTrailingZero((rupees / 1000).toStringAsFixed(1))}K';
}

String _trimTrailingZero(String formatted) =>
    formatted.endsWith('.0') ? formatted.substring(0, formatted.length - 2) : formatted;

/// Size tier for the Spent hero amount, by the length of the formatted text
/// (spec section 3: > 9 chars 32, > 12 chars 28, otherwise the base size).
enum HeroAmountSize { full, medium, small }

HeroAmountSize heroAmountSizeFor(String formatted) {
  if (formatted.length > 12) return HeroAmountSize.small;
  if (formatted.length > 9) return HeroAmountSize.medium;
  return HeroAmountSize.full;
}

/// Axis labels under the daily bars for [monthKey] ('YYYY-MM'): 1, 8, 15, 22
/// and the last day of the month.
List<int> spendAxisDays(String monthKey) {
  final parts = monthKey.split('-');
  final year = int.parse(parts[0]);
  final month = int.parse(parts[1]);
  final lastDay = DateTime(year, month + 1, 0).day;
  return [1, 8, 15, 22, lastDay];
}

/// Signed total for a day's group header: '−Rs 100' for net spend,
/// '+Rs 85,000' for net income. Integer paisa only.
String walletDayTotalLabel(List<Transaction> txns) {
  var net = 0;
  for (final t in txns) {
    net += t.kind == 'income' ? t.amountPaisa : -t.amountPaisa;
  }
  if (net < 0) return '−${formatPaisa(-net)}';
  if (net > 0) return '+${formatPaisa(net)}';
  return formatPaisa(0);
}
