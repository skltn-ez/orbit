import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/features/plan/providers/plan_providers.dart';
import 'package:orbit/features/today/ui/today_next_up.dart';

import '../../helpers/orbit_test_harness.dart';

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
          // No database in this harness: pin the plan kind emoji stream so
          // the card leaves no drift timer behind.
          planKindEmojiProvider.overrideWith(
            (ref) => Stream.value(const <String, String>{}),
          ),
          ...overrides,
        ],
        child: orbitTestFrame(
          child: const Scaffold(body: TodayNextUpCard()),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('is hidden when today has nothing left and nothing in next 7 days', (tester) async {
    await pump(tester, [
      planNextAheadProvider.overrideWith((ref) => Stream.value(null)),
    ]);

    expect(find.byKey(const Key('today-next-up')), findsNothing);
  });

  testWidgets('shows tomorrow block', (tester) async {
    final tomorrowBlock = PlanOccurrence(
      day: '2026-03-12',
      source: PlanSource.oneOff,
      sourceId: 1,
      name: 'Exam',
      kind: PlanKind.exam,
      startMinute: 9 * 60, // 09:00
      endMinute: 10 * 60, // 10:00
    );
    await pump(tester, [
      planNextAheadProvider.overrideWith(
        (ref) => Stream.value(
          PlanLookahead(occurrence: tomorrowBlock, isRunning: false, daysAhead: 1),
        ),
      ),
    ]);

    expect(find.text('Tomorrow · 09:00'), findsOneWidget);
    expect(find.text('Exam'), findsOneWidget);
  });

  testWidgets('shows weekday block for future', (tester) async {
    final futureBlock = PlanOccurrence(
      day: '2026-03-14',
      source: PlanSource.oneOff,
      sourceId: 1,
      name: 'Class',
      kind: PlanKind.classSession,
      startMinute: 14 * 60, // 14:00
      endMinute: 15 * 60, // 15:00
    );
    await pump(tester, [
      planNextAheadProvider.overrideWith(
        (ref) => Stream.value(
          PlanLookahead(occurrence: futureBlock, isRunning: false, daysAhead: 3),
        ),
      ),
    ]);

    expect(find.text('Sat · 14:00'), findsOneWidget);
    expect(find.text('Class'), findsOneWidget);
  });
}
