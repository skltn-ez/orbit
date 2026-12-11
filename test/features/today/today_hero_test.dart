import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/theme/orbit_theme.dart';
import 'package:orbit/features/today/providers/today_providers.dart';
import 'package:orbit/features/today/ui/today_hero.dart';

import '../../helpers/orbit_test_harness.dart';

/// The Today hero card (Mono): counts, streak, ring, all-done and empty.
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
    await tester.pumpAndSettle();
  }

  testWidgets('shows the count, caption, streak and the progress ring', (
    tester,
  ) async {
    await pumpHero(
      tester,
      const TodayHero(scheduled: 3, done: 2, bestStreak: 4, days: days),
    );

    expect(find.text('Habits today'), findsOneWidget);
    expect(find.text('2 of 3'), findsOneWidget);
    expect(find.text('one to go'), findsOneWidget);
    expect(find.text('4 day streak'), findsOneWidget);
    expect(find.text('67%'), findsOneWidget);
    expect(find.byKey(const Key('hero-strip-2026-03-11')), findsNothing);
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

  testWidgets('0 of 3 shows a 0% ring and no All done title', (tester) async {
    await pumpHero(
      tester,
      const TodayHero(scheduled: 3, done: 0, bestStreak: 0, days: days),
    );

    expect(find.text('0 of 3'), findsOneWidget);
    expect(find.text('0%'), findsOneWidget);
    expect(find.text('All done'), findsNothing);
  });

  testWidgets('all done flips the card to the done colour', (tester) async {
    await pumpHero(
      tester,
      const TodayHero(scheduled: 3, done: 3, bestStreak: 2, days: days),
    );

    expect(find.text('All done'), findsOneWidget);
    expect(find.text('3 of 3'), findsOneWidget);
    expect(find.text('streak now 2 days'), findsOneWidget);

    final card = tester.widget<Container>(find.byKey(const Key('today-hero')));
    final decoration = card.decoration! as ShapeDecoration;
    final context = tester.element(find.byKey(const Key('today-hero')));
    expect(decoration.color, context.orbitColors.done);
    final title = tester.widget<Text>(find.text('All done'));
    expect(title.style?.color, context.orbitColors.onAccent);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no overflow at 320 px with a 1.3 text scale in every state', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    const states = [
      TodayHero(scheduled: 3, done: 0, bestStreak: 0, days: days),
      TodayHero(scheduled: 3, done: 2, bestStreak: 12, days: days),
      TodayHero(scheduled: 3, done: 3, bestStreak: 120, days: days),
      TodayHero(scheduled: 0, done: 0, bestStreak: 0, days: days),
    ];
    for (final hero in states) {
      await pumpHero(tester, hero);
      expect(tester.takeException(), isNull, reason: '$hero');
    }
  });

  testWidgets('empty state offers Add your first habit', (tester) async {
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
    await tester.pumpAndSettle();

    expect(find.text('Welcome to Orbit'), findsOneWidget);
    expect(find.text('Your day starts here'), findsOneWidget);
    await tester.tap(find.text('Add your first habit'));
    expect(added, 1);
  });
}
