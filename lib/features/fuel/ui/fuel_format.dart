import '../../../core/time/kathmandu_day.dart';
import '../engine/fuel_engine.dart';

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// Absolute date label for a 'YYYY-MM-DD' day: "Wed, 11 Mar".
String fuelDateLabel(String day) {
  final d = KathmanduDay.fromDayKey(day);
  if (d == null) return day;
  return '${_weekdays[d.weekday - 1]}, ${d.day} ${_months[d.month - 1]}';
}

/// Human label for a 'YYYY-MM-DD' day relative to [todayDay]:
/// "Today", "Yesterday", or the absolute [fuelDateLabel].
String fuelDayLabel(String day, String todayDay) {
  if (day == todayDay) return 'Today';
  if (day == addDays(todayDay, -1)) return 'Yesterday';
  return fuelDateLabel(day);
}

const _weekdaysLong = [
  'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday',
];

/// Long date label for a 'YYYY-MM-DD' day: "Friday, 11 Dec".
String fuelLongDateLabel(String day) {
  final d = KathmanduDay.fromDayKey(day);
  if (d == null) return day;
  return '${_weekdaysLong[d.weekday - 1]}, ${d.day} ${_months[d.month - 1]}';
}

/// Gram amount for display: whole numbers without a decimal ("180"),
/// otherwise one decimal ("12.5").
String fuelGramsLabel(double grams) => grams == grams.roundToDouble()
    ? grams.toInt().toString()
    : grams.toStringAsFixed(1);

/// Signed kg change for display: "+0.4 kg", "−0.4 kg" (U+2212), "0.0 kg".
String fuelSignedKgLabel(int grams) {
  final kg = grams / 1000;
  if (kg.abs() < 0.05) return '0.0 kg';
  final sign = kg > 0 ? '+' : '−';
  return '$sign${kg.abs().toStringAsFixed(1)} kg';
}
