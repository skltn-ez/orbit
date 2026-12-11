import '../../habits/engine/habit_engine.dart' show addDays, weekdayOf;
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

/// "Today" / "Tomorrow" / "Yesterday" / "Wed 11 Mar" — the Day header label.
String planDayLabel(String day, String today) {
  if (day == today) return 'Today';
  if (day == addDays(today, 1)) return 'Tomorrow';
  if (day == addDays(today, -1)) return 'Yesterday';
  return planLongDate(day, today);
}

/// "10 – 16 Mar" (or "23 Feb – 1 Mar", "29 Dec 2025 – 4 Jan 2026").
String planWeekLabel(String monday, String today) {
  final sunday = addDays(monday, 6);
  final (my, mm, md) = _ymd(monday);
  final (sy, sm, sd) = _ymd(sunday);
  final (ty, _, _) = _ymd(today);
  final endYear = sy == ty ? '' : ' $sy';
  if (my == sy && mm == sm) {
    return '$md – $sd ${_monthShort[sm - 1]}$endYear';
  }
  if (my == sy) {
    return '$md ${_monthShort[mm - 1]} – $sd ${_monthShort[sm - 1]}$endYear';
  }
  return '$md ${_monthShort[mm - 1]} $my – $sd ${_monthShort[sm - 1]}$endYear';
}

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
