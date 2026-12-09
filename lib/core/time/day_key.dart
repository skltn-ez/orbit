import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'clock.dart';
import 'kathmandu_day.dart';

/// The instant the app treats as "now" on Today: the last minute tick, or the
/// injected clock before the first tick has arrived (so the first frame is
/// never empty).
///
/// Use this instead of reading `clockProvider()` at build time when the value
/// must stay honest while the app stays open.
final todayNowProvider = Provider<DateTime>(
  (ref) => ref.watch(nowTickProvider).value ?? ref.watch(clockProvider)(),
);

/// Today's 'YYYY-MM-DD' in Asia/Kathmandu.
///
/// Changes at midnight without a restart (the minute tick) and right after the
/// app resumes (the screen invalidates `nowTickProvider`). Screens and
/// providers that show "today" watch this instead of the clock.
final dayKeyProvider = Provider<String>(
  (ref) => KathmanduDay.dayKey(ref.watch(todayNowProvider)),
);
