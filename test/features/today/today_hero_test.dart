import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/features/today/providers/today_providers.dart';
import 'package:orbit/features/today/ui/today_hero.dart';

import '../../helpers/orbit_test_harness.dart';

/// The lilac hero block on Today (approved Blocks mockup).
void main() {
  setUp(useOrbitReducedMotion);

  const days = [
    HeroDay(day: '2026-03-05', label: 'Th', state: HeroDayState.none),
    HeroDay(day: '2026-03-06', label: 'Fr', state: HeroDayState.none),
    HeroDay(day: '2026-03-07', label: 'Sa', state: HeroDayState.none),
    HeroDay(day: '2026-03-08', label: 'Su', state: HeroDayState.none),
    HeroDay(day: '2026-03-09', label: 'Mo', state: HeroDayState.done),
    HeroDay(day: '2026-03-10', label: 'Tu', state: HeroDayState.partial),
    HeroDay(day: '2026-03-11', label: 'We', state: HeroDayState.partial),
  ];

  Future<void> pumpHero(WidgetTester tester, TodayHero hero) async {
    await tester.pumpWidget(
      orbitTestFrame(
        child: Scaffold(
          body: TodayHeroCard(hero: hero, today: '2026-03-11'),
        ),
      ),
    );
  }

  testWidgets('shows the numbers, caption, streak and 7 strip cells', (
    tester,
  ) async {
    await pumpHero(
      tester,
      const TodayHero(
        scheduled: 3,
        done: 2,
        bestStreak: 4,
        days: days,
      ),
    );

    expect(find.text('Habits done'), findsOneWidget);
    expect(find.text('2 of 3'), findsOneWidget);
    expect(find.text('one to go'), findsOneWidget);
    expect(find.text('4 day streak'), findsOneWidget);
    expect(find.text('We'), findsOneWidget);
    for (final day in days) {
      expect(find.byKey(Key('hero-strip-${day.day}')), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('hides the streak line when it is zero', (tester) async {
    await pumpHero(
      tester,
      const TodayHero(scheduled: 5, done: 2, bestStreak: 0, days: days),
    );

    expect(find.text('3 to go'), findsOneWidget);
    expect(find.textContaining('day streak'), findsNothing);
  });

  testWidgets('says all done when every habit is done', (tester) async {
    await pumpHero(
      tester,
      const TodayHero(scheduled: 3, done: 3, bestStreak: 2, days: days),
    );

    expect(find.text('3 of 3'), findsOneWidget);
    expect(find.text('all done'), findsOneWidget);
  });

  testWidgets('empty state offers Add a habit', (tester) async {
    var added = 0;
    await tester.pumpWidget(
      orbitTestFrame(
        child: Scaffold(
          body: TodayHeroCard(
            hero: const TodayHero(
              scheduled: 0,
              done: 0,
              bestStreak: 0,
              days: days,
            ),
            onAddHabit: () => added++,
          ),
        ),
      ),
    );

    expect(find.text('No habits yet'), findsOneWidget);
    await tester.tap(find.text('Add a habit'));
    expect(added, 1);
  });
}
