import '../../habits/engine/habit_engine.dart' show addDays;

const _months = [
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

/// Short, human label for a to-do's due day:
/// `Today`, `Tomorrow`, `Yesterday`, `Mar 12`, or `Mar 12, 2027` when the
/// year differs from [today]'s.
String todoDueLabel(String dayKey, String today) {
  if (dayKey == today) return 'Today';
  if (dayKey == addDays(today, 1)) return 'Tomorrow';
  if (dayKey == addDays(today, -1)) return 'Yesterday';
  final parts = dayKey.split('-');
  final month = _months[(int.parse(parts[1]) - 1).clamp(0, 11)];
  final day = int.parse(parts[2]);
  final year = parts[0];
  if (year != today.split('-').first) return '$month $day, $year';
  return '$month $day';
}

/// A to-do's due day is overdue when it is before [today]. Coral (`alert`)
/// is only ever used for this chip.
bool todoIsOverdue(String? dueDay, String today) =>
    dueDay != null && dueDay.compareTo(today) < 0;

/// 'YYYY-MM-DD' for [instant] as a Kathmandu day, without importing the clock
/// helpers into every widget.
String dayKeyOf(DateTime yearMonthDay) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${yearMonthDay.year}-${two(yearMonthDay.month)}-'
      '${two(yearMonthDay.day)}';
}
