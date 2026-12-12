import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/data/quotes.dart';
import 'package:orbit/core/prefs/prefs_providers.dart';
import 'package:orbit/core/theme/orbit_sizes.dart';
import 'package:orbit/core/theme/orbit_theme.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/features/today/providers/quote_providers.dart';
import 'package:orbit/features/today/providers/today_providers.dart';
import 'package:orbit/features/today/ui/today_quote.dart';

import '../../helpers/orbit_test_harness.dart';

/// The quote under Next up on Today.
void main() {
  setUp(useOrbitReducedMotion);

  // 2026-03-11 08:00 NPT (Wednesday 02:15 UTC).
  final fixedInstant = DateTime.utc(2026, 3, 11, 2, 15);

  const hero = TodayHero(
    scheduled: 3,
    done: 1,
    bestStreak: 0,
    days: [
      HeroDay(day: '2026-03-11', label: 'We', state: HeroDayState.partial),
    ],
  );

  Future<void> pump(
    WidgetTester tester, {
    DateTime? instant,
    PrefsState prefs = const PrefsState(),
    TodayHero heroData = hero,
    Size? size,
  }) async {
    if (size != null) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
    }
    final now = instant ?? fixedInstant;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clockProvider.overrideWithValue(() => now),
          nowTickProvider.overrideWith((ref) => Stream.value(now)),
          todayHeroProvider.overrideWith((ref) => Stream.value(heroData)),
          prefsProvider.overrideWith((ref) => Stream.value(prefs)),
        ],
        child: orbitTestFrame(child: const Scaffold(body: TodayQuote())),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows one line of the day quote', (tester) async {
    await pump(tester);
    final quote = quotes[quoteIndexForDay('2026-03-11')];
    expect(find.text(quote), findsOneWidget);
    final widget = tester.widget<Text>(find.text(quote));
    expect(widget.maxLines, 1);
    expect(widget.overflow, TextOverflow.ellipsis);
  });

  testWidgets('the same quote holds all day and the next day differs', (
    tester,
  ) async {
    // A fresh provider scope per instant: overrides only apply when the
    // container is created, which is also how a real app day changes.
    await tester.pumpWidget(const SizedBox.shrink());
    await pump(tester, instant: DateTime.utc(2026, 3, 11, 2, 15));
    final morning = quotes[quoteIndexForDay('2026-03-11')];
    expect(find.text(morning), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await pump(tester, instant: DateTime.utc(2026, 3, 11, 15, 0));
    expect(find.text(morning), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await pump(tester, instant: DateTime.utc(2026, 3, 12, 2, 15));
    final nextDay = quotes[quoteIndexForDay('2026-03-12')];
    expect(find.text(nextDay), findsOneWidget);
    expect(nextDay, isNot(morning));
  });

  testWidgets('tap advances to the next quote', (tester) async {
    await pump(tester);
    final start = quoteIndexForDay('2026-03-11');
    expect(find.text(quotes[start]), findsOneWidget);

    await tester.tap(find.byKey(const Key('today-quote')));
    await tester.pump();
    expect(find.text(quotes[(start + 1) % quotes.length]), findsOneWidget);
    expect(find.text(quotes[start]), findsNothing);
  });

  testWidgets('the tap target is at least 48dp tall', (tester) async {
    await pump(tester);
    final size = tester.getSize(find.byKey(const Key('today-quote')));
    expect(size.height, greaterThanOrEqualTo(OrbitSizes.controlHeight));
  });

  testWidgets('one line with an ellipsis at 320 px', (tester) async {
    await pump(tester, size: const Size(320, 640));
    final text = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const Key('today-quote')),
        matching: find.byType(Text),
      ),
    );
    expect(text.maxLines, 1);
    expect(text.overflow, TextOverflow.ellipsis);
    expect(tester.takeException(), isNull);
  });

  testWidgets('hidden for a new user with no habits', (tester) async {
    await pump(
      tester,
      heroData: const TodayHero(scheduled: 0, done: 0, bestStreak: 0, days: []),
    );
    expect(find.byKey(const Key('today-quote')), findsNothing);
  });

  testWidgets('hidden when Quotes is off', (tester) async {
    await pump(tester, prefs: const PrefsState(quotes: false));
    expect(find.byKey(const Key('today-quote')), findsNothing);
  });

  testWidgets('the rule and text use the quote tokens', (tester) async {
    await pump(tester);
    final context = tester.element(find.byKey(const Key('today-quote')));
    final quote = quotes[quoteIndexForDay('2026-03-11')];
    final text = tester.widget<Text>(find.text(quote));
    expect(text.style?.color, context.orbitColors.quoteText);
    expect(context.orbitColors.quoteRule, const Color(0xFF3A3A42));
  });
}
