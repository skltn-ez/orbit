import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/theme/orbit_colors.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/features/plan/providers/plan_providers.dart';
import 'package:orbit/features/today/ui/today_next_up.dart';

import '../../helpers/orbit_test_harness.dart';

/// Today's Next up card on a fixed clock. Hidden when nothing is left today,
/// shown (Mono surface, no area colour) when a block is coming up later.
/// The engine path that produces [PlanUpNext] is covered in
/// test/features/plan/plan_screens_test.dart.
void main() {
  setUp(useOrbitReducedMotion);

  // 2026-03-11 09:06 NPT (Wednesday 03:21 UTC).
  final fixedInstant = DateTime.utc(2026, 3, 11, 3, 21);

  Future<void> pump(WidgetTester tester, List<Override> overrides) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clockProvider.overrideWithValue(() => fixedInstant),
          nowTickProvider.overrideWith((ref) => Stream.value(fixedInstant)),
          ...overrides,
        ],
        child: orbitTestFrame(
          child: const Scaffold(body: TodayNextUpCard()),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('is hidden when today has nothing left', (tester) async {
    await pump(tester, [
      planNowUpProvider.overrideWith((ref) => Stream.value(null)),
    ]);

    expect(find.byKey(const Key('today-next-up')), findsNothing);
    expect(find.textContaining('Next up'), findsNothing);
  });

  testWidgets('is shown with the next block later today', (tester) async {
    final lab = PlanOccurrence(
      day: '2026-03-11',
      source: PlanSource.oneOff,
      sourceId: 1,
      name: 'Lab',
      kind: PlanKind.classSession,
      startMinute: 10 * 60, // 10:00
      endMinute: 11 * 60, // 11:00
    );
    await pump(tester, [
      planNowUpProvider.overrideWith(
        (ref) => Stream.value(PlanUpNext(occurrence: lab, isRunning: false)),
      ),
    ]);

    final card = find.byKey(const Key('today-next-up'));
    expect(card, findsOneWidget);
    expect(find.text('Next up · 10:00'), findsOneWidget);
    expect(find.text('Lab'), findsOneWidget);
    expect(find.text('in 54 min'), findsOneWidget);

    // Mono card: surface fill, no area colour.
    final material = tester.widget<Material>(card);
    expect(material.color, OrbitColors.dark.surface);
  });
}
