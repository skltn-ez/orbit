import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:orbit/core/theme/orbit_theme.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/features/plan/providers/plan_providers.dart';
import 'package:orbit/features/today/providers/today_providers.dart';
import 'package:orbit/features/today/ui/today_glance.dart';
import 'package:orbit/features/today/ui/today_next_up.dart';

import '../../helpers/orbit_test_harness.dart';

/// The glance row and the Next up card on Today.
void main() {
  setUp(useOrbitReducedMotion);

  // 2026-03-11 09:06 NPT (Wednesday 03:21 UTC).
  final fixedInstant = DateTime.utc(2026, 3, 11, 3, 21);
  const today = '2026-03-11';

  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    List<Override> overrides = const [],
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clockProvider.overrideWithValue(() => fixedInstant),
          nowTickProvider.overrideWith((ref) => Stream.value(fixedInstant)),
          // The Next up card reads the plan kind emoji from `app_settings`;
          // this harness has no database, so pin it (callers may override).
          planKindEmojiProvider.overrideWith(
            (ref) => Stream.value(const <String, String>{}),
          ),
          ...overrides,
        ],
        child: orbitTestFrame(child: Scaffold(body: child)),
      ),
    );
    await tester.pump();
  }

  group('Fuel block', () {
    testWidgets('nothing logged says Log food, not zero', (tester) async {
      await pump(
        tester,
        const TodayGlanceRow(),
        overrides: [
          todayFuelProvider.overrideWithValue(
            const AsyncValue.data(
              TodayFuel(eatenKcal: 0, kcalLeft: null, hasEntries: false),
            ),
          ),
          todaySpendProvider.overrideWith(
            (ref) => Stream.value(const TodaySpend(0)),
          ),
        ],
      );

      expect(find.text('Fuel'), findsOneWidget);
      expect(find.text('Log food'), findsOneWidget);
      expect(find.text('Nothing logged yet'), findsOneWidget);
      expect(find.text('0'), findsNothing);
    });

    testWidgets('shows kcal left when a target exists', (tester) async {
      await pump(
        tester,
        const TodayGlanceRow(),
        overrides: [
          todayFuelProvider.overrideWithValue(
            const AsyncValue.data(
              TodayFuel(eatenKcal: 400, kcalLeft: 1600, hasEntries: true),
            ),
          ),
          todaySpendProvider.overrideWith(
            (ref) => Stream.value(const TodaySpend(0)),
          ),
        ],
      );

      expect(find.text('1,600'), findsOneWidget);
      expect(find.text('kcal left today'), findsOneWidget);
    });

    testWidgets('shows eaten kcal without a target', (tester) async {
      await pump(
        tester,
        const TodayGlanceRow(),
        overrides: [
          todayFuelProvider.overrideWithValue(
            const AsyncValue.data(
              TodayFuel(eatenKcal: 950, kcalLeft: null, hasEntries: true),
            ),
          ),
          todaySpendProvider.overrideWith(
            (ref) => Stream.value(const TodaySpend(0)),
          ),
        ],
      );

      expect(find.text('950'), findsOneWidget);
      expect(find.text('kcal today'), findsOneWidget);
    });
  });

  testWidgets('Wallet block shows rupees spent today', (tester) async {
    await pump(
      tester,
      const TodayGlanceRow(),
      overrides: [
        todayFuelProvider.overrideWithValue(
          const AsyncValue.data(
            TodayFuel(eatenKcal: 0, kcalLeft: null, hasEntries: false),
          ),
        ),
        todaySpendProvider.overrideWith(
          (ref) => Stream.value(const TodaySpend(125000)),
        ),
      ],
    );

    expect(find.text('Wallet'), findsOneWidget);
    // Lakh grouping from the shared Paisa formatter.
    expect(find.text('Rs 1,250'), findsOneWidget);
    expect(find.text('spent today'), findsOneWidget);
  });

  group('Next up', () {
    PlanOccurrence occurrence(int startMinute) => PlanOccurrence(
      day: today,
      source: PlanSource.oneOff,
      sourceId: 1,
      name: 'Math class',
      kind: PlanKind.classSession,
      startMinute: startMinute,
      endMinute: startMinute + 60,
    );

    testWidgets('shows the block and the minutes until it starts', (
      tester,
    ) async {
      await pump(
        tester,
        const TodayNextUpCard(),
        overrides: [
          planNextAheadProvider.overrideWith(
            (ref) => Stream.value(
              PlanLookahead(
                occurrence: occurrence(10 * 60),
                isRunning: false,
                daysAhead: 0,
              ),
            ),
          ),
        ],
      );

      expect(find.text('Next up · 10:00'), findsOneWidget);
      expect(find.text('Math class'), findsOneWidget);
      expect(find.text('in 54 min'), findsOneWidget);
    });

    testWidgets('keeps a running block as Now until it ends', (tester) async {
      await pump(
        tester,
        const TodayNextUpCard(),
        overrides: [
          planNextAheadProvider.overrideWith(
            (ref) => Stream.value(
              PlanLookahead(
                occurrence: occurrence(9 * 60 + 6),
                isRunning: true,
                daysAhead: 0,
              ),
            ),
          ),
        ],
      );

      expect(find.text('Now · until 10:06'), findsOneWidget);
      expect(find.text('Math class'), findsOneWidget);
      expect(find.text('60 min left'), findsOneWidget);
      expect(find.textContaining('Next up'), findsNothing);
    });

    testWidgets('shows the kind emoji before the block name', (tester) async {
      await pump(
        tester,
        const TodayNextUpCard(),
        overrides: [
          planNextAheadProvider.overrideWith(
            (ref) => Stream.value(
              PlanLookahead(
                occurrence: occurrence(10 * 60),
                isRunning: false,
                daysAhead: 0,
              ),
            ),
          ),
          planKindEmojiProvider.overrideWith(
            (ref) => Stream.value(const {'class': '🎓'}),
          ),
        ],
      );
      await tester.pumpAndSettle();

      expect(find.text('🎓'), findsOneWidget);
      expect(find.text('Math class'), findsOneWidget);
    });

    testWidgets('is hidden when nothing else is planned', (tester) async {
      await pump(
        tester,
        const TodayNextUpCard(),
        overrides: [
          planNextAheadProvider.overrideWith((ref) => Stream.value(null)),
        ],
      );

      expect(find.byKey(const Key('today-next-up')), findsNothing);
      expect(find.textContaining('Next up'), findsNothing);
    });
  });

  group('Mono glance cards', () {
    List<Override> nowOverrides() => [
      todayFuelProvider.overrideWithValue(
        const AsyncValue.data(
          TodayFuel(eatenKcal: 950, kcalLeft: null, hasEntries: true),
        ),
      ),
      todaySpendProvider.overrideWith(
        (ref) => Stream.value(const TodaySpend(125000)),
      ),
    ];

    testWidgets('both cards are plain surface, with no area colour', (
      tester,
    ) async {
      await pump(tester, const TodayGlanceRow(), overrides: nowOverrides());

      final context = tester.element(find.byKey(const Key('glance-fuel')));
      for (final key in ['glance-fuel', 'glance-wallet']) {
        final card = tester.widget<Material>(
          find
              .descendant(
                of: find.byKey(Key(key)),
                matching: find.byType(Material),
              )
              .first,
        );
        expect(card.color, context.orbitColors.surface, reason: key);
      }
    });

    testWidgets('tapping a card opens its tab', (tester) async {
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const Scaffold(body: TodayGlanceRow()),
          ),
          GoRoute(
            path: '/fuel',
            builder: (_, _) => const Scaffold(body: Text('fuel tab')),
          ),
          GoRoute(
            path: '/wallet',
            builder: (_, _) => const Scaffold(body: Text('wallet tab')),
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            clockProvider.overrideWithValue(() => fixedInstant),
            nowTickProvider.overrideWith((ref) => Stream.value(fixedInstant)),
            ...nowOverrides(),
          ],
          child: MaterialApp.router(
            debugShowCheckedModeBanner: false,
            theme: buildOrbitTheme(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.byKey(const Key('glance-fuel')));
      await tester.pumpAndSettle();
      expect(find.text('fuel tab'), findsOneWidget);

      router.go('/');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('glance-wallet')));
      await tester.pumpAndSettle();
      expect(find.text('wallet tab'), findsOneWidget);
    });
  });
}
