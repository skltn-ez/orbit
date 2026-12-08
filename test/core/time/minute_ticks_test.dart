import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/time/clock.dart';

/// Fake time lives in the [WidgetTester]'s fake-async zone: `tester.pump(d)`
/// elapses it, so the minute timer fires with no real sleeping anywhere.
void main() {
  // 2026-03-11 09:00 NPT = 2026-03-11 03:15 UTC — an exact minute boundary.
  final base = DateTime.utc(2026, 3, 11, 3, 15);

  testWidgets('emits now at once, then at each minute boundary', (
    tester,
  ) async {
    var now = base;
    final seen = <DateTime>[];
    final sub = minuteTicks(() => now).listen(seen.add);

    await tester.pump();
    expect(seen, [base]);

    now = base.add(const Duration(minutes: 1));
    await tester.pump(const Duration(minutes: 1));
    expect(seen, [base, now]);

    now = base.add(const Duration(minutes: 2));
    await tester.pump(const Duration(minutes: 1));
    expect(seen, [base, base.add(const Duration(minutes: 1)), now]);

    sub.cancel();
  });

  testWidgets('waits only to the next boundary, not a full minute', (
    tester,
  ) async {
    final start = base.add(const Duration(seconds: 20));
    var now = start;
    final seen = <DateTime>[];
    final sub = minuteTicks(() => now).listen(seen.add);

    await tester.pump();
    expect(seen, [start]);

    // 40 s to the boundary: nothing yet at 39 s.
    await tester.pump(const Duration(seconds: 39));
    expect(seen, [start]);

    now = base.add(const Duration(minutes: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(seen, [start, now]);

    sub.cancel();
  });

  testWidgets('nowTickProvider cancels its timer when disposed', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [clockProvider.overrideWithValue(() => base)],
    );
    final seen = <DateTime>[];
    final sub = container.listen(nowTickProvider, (_, next) {
      final value = next.value;
      if (value != null) seen.add(value);
    });

    await tester.pump();
    expect(seen, [base]);

    sub.close();
    container.dispose();

    // Several boundaries pass: the cancelled timer must not emit (and a
    // leftover timer would also fail the test as "still pending").
    await tester.pump(const Duration(minutes: 5));
    expect(seen, [base]);
  });
}
