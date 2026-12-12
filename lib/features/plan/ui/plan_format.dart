import '../../habits/engine/habit_engine.dart' show weekdayOf;
import '../../../core/time/kathmandu_day.dart';
import '../engine/plan_engine.dart';

/// Display helpers for the Plan tab. Formatting only — every date/time
/// computation comes from the engine (`addDays`, `weekdayOf`,
/// `mondayOfWeek`, `formatMinutes`) so no time math lives in a widget.

const List<String> _monthShort = [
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

/// Mon..Sun, indexed by `weekdayOf(day)` (1 = Monday).
const List<String> planWeekdayShort = [
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];

/// "Mon" for a DateTime weekday value (1…7).
String planWeekdayName(int weekday) =>
    planWeekdayShort[(weekday - 1).clamp(0, 6)];

/// Parses a day key into (year, month, day). Day keys are validated by
/// `KathmanduDay` before they reach the UI, so a bad key cannot appear here.
(int, int, int) _ymd(String day) {
  final parts = day.split('-');
  return (int.parse(parts[0]), int.parse(parts[1]), int.parse(parts[2]));
}

/// "10 Mar" (+ year when it differs from [today]'s year).
String planShortDate(String day, String today) {
  final (y, m, d) = _ymd(day);
  final (ty, _, _) = _ymd(today);
  final base = '$d ${_monthShort[m - 1]}';
  return y == ty ? base : '$base $y';
}

/// "Wed 11 Mar" / "Wed 11 Mar 2027" — the Day-view header date.
String planLongDate(String day, String today) {
  final (y, _, _) = _ymd(day);
  final (ty, _, _) = _ymd(today);
  final weekday = planWeekdayName(weekdayOf(day));
  final base = '$weekday ${planShortDate(day, today)}';
  return y == ty ? base : '$base $y';
}

/// "Mon 7" — a day's short label (weekday and day number, no leading zero).
String planShortDay(String day) =>
    '${planWeekdayName(weekdayOf(day))} ${planDayNumber(day)}';

/// "Today" or "Mon 7" — the Day view heading.
String planDayHeading(String day, String today) =>
    day == today ? 'Today' : planShortDay(day);

/// "Class" / "Training" / "Exam" / "Other".
String planKindLabel(PlanKind kind) => switch (kind) {
  PlanKind.classSession => 'Class',
  PlanKind.training => 'Training',
  PlanKind.exam => 'Exam',
  PlanKind.other => 'Other',
};

/// "09:00 – 10:30".
String planTimeRange(int startMinute, int endMinute) =>
    '${formatMinutes(startMinute)} – ${formatMinutes(endMinute)}';

/// "today" / "tomorrow" / "in 5 days".
String planCountdown(int daysAhead) => switch (daysAhead) {
  0 => 'today',
  1 => 'tomorrow',
  _ => 'in $daysAhead days',
};

/// Hour/minute pair of a minute-of-day value (1440 wraps to 24:00).
({int hour, int minute}) planTimeOfDay(int minute) {
  final clamped = minute.clamp(0, 1440);
  return (hour: clamped ~/ 60, minute: clamped % 60);
}

/// "Mo" … "Su", indexed by `weekdayOf(day) - 1`.
const List<String> planWeekdayLetters = [
  'Mo',
  'Tu',
  'We',
  'Th',
  'Fr',
  'Sa',
  'Su',
];

const List<String> _monthLong = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// "December 2026" — the Plan header month label for [day].
String planMonthYear(String day) {
  final (y, m, _) = _ymd(day);
  return '${_monthLong[m - 1]} $y';
}

/// 'YYYY-MM' of a 'YYYY-MM-DD' day key.
String planMonthKeyOfDay(String day) => day.substring(0, 7);

/// First day key of a 'YYYY-MM' month.
String planMonthStartKey(String monthKey) => '$monthKey-01';

/// Last day key of a 'YYYY-MM' month (DateTime normalises month overflow,
/// so day 0 of the next month is the last day of this one).
String planMonthEndKey(String monthKey) {
  final (y, m) = (int.parse(monthKey.substring(0, 4)), int.parse(monthKey.substring(5)));
  final last = DateTime(y, m + 1, 0);
  final mm = last.month.toString().padLeft(2, '0');
  final dd = last.day.toString().padLeft(2, '0');
  return '${last.year}-$mm-$dd';
}

/// [monthKey] moved by [delta] months ('YYYY-MM'; DateTime normalises the
/// year rollover).
String planShiftMonthKey(String monthKey, int delta) {
  final y = int.parse(monthKey.substring(0, 4));
  final m = int.parse(monthKey.substring(5));
  final shifted = DateTime(y, m + delta, 1);
  final mm = shifted.month.toString().padLeft(2, '0');
  return '${shifted.year}-$mm';
}

/// "December 2026" for a 'YYYY-MM' month key — the calendar sheet title.
String planMonthTitle(String monthKey) {
  final m = int.parse(monthKey.substring(5));
  return '${_monthLong[m - 1]} ${monthKey.substring(0, 4)}';
}

/// The month calendar grid for [monthKey]: a multiple-of-7 list of day keys,
/// with null padding before the first and after the last day so every row
/// has seven cells. Weeks start on [firstWeekday] (Mon=1). Trailing rows
/// that would be entirely padding are dropped.
List<String?> planMonthGrid(String monthKey, {int firstWeekday = 1}) {
  final start = KathmanduDay.fromDayKey(planMonthStartKey(monthKey));
  final end = KathmanduDay.fromDayKey(planMonthEndKey(monthKey));
  if (start == null || end == null) return const [];
  // Dart's % is non-negative for a positive divisor, so lead is 0..6.
  final lead = (start.weekday - firstWeekday) % 7;
  final cells = <String?>[];
  for (var i = 0; i < lead; i++) {
    cells.add(null);
  }
  for (var d = start; !d.isAfter(end); d = DateTime(d.year, d.month, d.day + 1)) {
    cells.add(
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}',
    );
  }
  while (cells.length % 7 != 0) {
    cells.add(null);
  }
  // Drop trailing all-null rows (a month ending on the last column needs
  // no sixth week).
  while (cells.length > 7 &&
      cells.sublist(cells.length - 7).every((c) => c == null)) {
    cells.removeRange(cells.length - 7, cells.length);
  }
  return cells;
}

/// "7" for '2026-12-07' (no leading zero).
String planDayNumber(String day) => int.parse(day.substring(8)).toString();

/// "1 item" / "3 items" / "" for an empty day (the count is blank then).
String planItemCount(int count) => switch (count) {
  0 => '',
  1 => '1 item',
  _ => '$count items',
};

/// "2h 55m" / "45m" / "2h" — time left for the countdown ring.
String planRemaining(int minutes) {
  final hours = minutes ~/ 60;
  final mins = minutes % 60;
  if (hours == 0) return '${mins}m';
  return mins == 0 ? '${hours}h' : '${hours}h ${mins}m';
}

/// How a block reads against the current minute on its own day.
enum PlanItemState { past, live, upcoming }

/// Past = ended (every block on an earlier day); live = running now (today
/// only); upcoming = the rest. Day keys compare as text (YYYY-MM-DD).
PlanItemState planItemState(
  PlanOccurrence occurrence, {
  required String today,
  required int nowMinute,
}) {
  final order = occurrence.day.compareTo(today);
  if (order < 0) return PlanItemState.past;
  if (order > 0) return PlanItemState.upcoming;
  if (occurrence.endMinute <= nowMinute) return PlanItemState.past;
  if (occurrence.startMinute <= nowMinute) return PlanItemState.live;
  return PlanItemState.upcoming;
}

/// Index where the NOW line goes in [occurrences] (in start order): before
/// the first block that starts after [nowMinute], or at the end.
int planNowSlot(List<PlanOccurrence> occurrences, int nowMinute) {
  final index = occurrences.indexWhere((o) => o.startMinute > nowMinute);
  return index < 0 ? occurrences.length : index;
}
