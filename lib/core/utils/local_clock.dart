/// Orbit runs on the owner's time zone: Asia/Kathmandu (UTC+5:45, no DST).
/// All dates shown or stored by the app are local dates in this zone —
/// never UTC-shifted device dates and never server time.
library;

/// IANA name of the Orbit time zone.
const String kOrbitTimeZone = 'Asia/Kathmandu';

/// UTC offset of Asia/Kathmandu.
const Duration kOrbitUtcOffset = Duration(hours: 5, minutes: 45);

/// The current instant expressed as Kathmandu wall-clock time.
///
/// The returned [DateTime] is *not* UTC; its fields read as KTM local time,
/// so `year`/`month`/`day`/`hour` can be used directly for display and for
/// local-date keys (`YYYY-MM-DD`).
DateTime orbitNow([DateTime? instant]) {
  final utc = (instant ?? DateTime.now()).toUtc().add(kOrbitUtcOffset);
  // Rebuild as a local DateTime so isUtc is false and the fields read as
  // Kathmandu wall-clock time.
  return DateTime(
    utc.year,
    utc.month,
    utc.day,
    utc.hour,
    utc.minute,
    utc.second,
    utc.millisecond,
    utc.microsecond,
  );
}

/// Today's date in Kathmandu as a local-midnight [DateTime].
DateTime orbitToday([DateTime? instant]) {
  final now = orbitNow(instant);
  return DateTime(now.year, now.month, now.day);
}

/// Local-date key (`YYYY-MM-DD`) for [instant] in Kathmandu.
String orbitDateKey([DateTime? instant]) {
  final d = orbitToday(instant);
  final mm = d.month.toString().padLeft(2, '0');
  final dd = d.day.toString().padLeft(2, '0');
  return '${d.year}-$mm-$dd';
}
