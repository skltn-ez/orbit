import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/quotes.dart';
import '../../../core/time/day_key.dart';

/// The quote shown at the top of Today: the list rotated by the Kathmandu
/// day, so the same quote holds all day and tomorrow starts one further.
final dayQuoteIndexProvider = Provider<int>((ref) {
  final today = ref.watch(dayKeyProvider);
  return quoteIndexForDay(today);
});

/// Which quote [dayKey] starts on. Derived from the calendar day itself
/// (not the clock), so it is stable for a day and moves by one overnight.
int quoteIndexForDay(String dayKey) {
  final millis = DateTime.tryParse(dayKey)?.millisecondsSinceEpoch;
  if (millis == null) return 0;
  return (millis ~/ Duration.millisecondsPerDay) % quotes.length;
}

/// The offset the user reached by tapping today. In memory only: it resets
/// on a new day (the key is the day) and never touches storage.
final quoteOffsetProvider = StateProvider<int>((ref) => 0);

/// The quote on screen: today's base quote plus [quoteOffsetProvider].
final todayQuoteProvider = Provider<String>((ref) {
  final start = ref.watch(dayQuoteIndexProvider);
  final offset = ref.watch(quoteOffsetProvider);
  // A negative stored day (pre-1970) can produce a negative index.
  return quotes[(start + offset) % quotes.length];
});
