/// Week-start helpers shared by every week grid. The "Week starts"
/// preference was dropped (QUESTIONS #15), so callers pass Monday via
/// `weekStartWeekdayProvider`; the parameter stays so the math is testable.
///
/// [firstWeekday] uses the `DateTime.weekday` convention: Mon=1 … Sun=7.
/// The stored masks (`habits.schedule_mask`, `plan_items.weekday_mask`)
/// keep their Mon=1..Sun=64 encoding regardless — only grid order and
/// week boundaries move.
library;

import 'kathmandu_day.dart';

/// The seven [DateTime.weekday] values in the order a week that starts on
/// [firstWeekday] lists them. Sun-start -> `[7, 1, 2, 3, 4, 5, 6]`.
List<int> weekWeekdays(int firstWeekday) => [
  for (var i = 0; i < 7; i++) (firstWeekday - 1 + i) % 7 + 1,
];

/// [day] moved back to midnight of the first day of its week.
///
/// The result is a local (Kathmandu-wall-clock-shaped) [DateTime]; pass a
/// day-key through [startOfWeekKey] instead when the caller works in
/// 'YYYY-MM-DD' keys.
DateTime startOfWeek(DateTime day, int firstWeekday) {
  final offset = (day.weekday - firstWeekday) % 7;
  return DateTime(day.year, day.month, day.day - offset);
}

/// 'YYYY-MM-DD' of the first day of the week containing [dayKey].
String startOfWeekKey(String dayKey, int firstWeekday) {
  final start = startOfWeek(KathmanduDay.fromDayKey(dayKey)!, firstWeekday);
  final m = start.month.toString().padLeft(2, '0');
  final d = start.day.toString().padLeft(2, '0');
  return '${start.year}-$m-$d';
}

/// Position of [dayKey]'s weekday inside a [firstWeekday]-started week:
/// 0 for the first weekday, 6 for the last. Sun-start puts Sunday at 0
/// and Saturday at 6.
int weekRowOf(String dayKey, int firstWeekday) =>
    (KathmanduDay.fromDayKey(dayKey)!.weekday - firstWeekday) % 7;
