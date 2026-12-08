import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/motion/orbit_motion.dart';
import 'package:orbit/core/motion/orbit_page_transition.dart';

import '../helpers/orbit_test_harness.dart';

/// Pushed routes fade + lift in over 250 ms and arrive instantly under reduce
/// motion. Tab switches never use this page — they stay in the shell.
void main() {
  setUp(useOrbitReducedMotion);

  const child = Text('settings');

  /// Builds the transition for [animation] against a context that carries the
  /// requested reduce-motion setting.
  Future<Widget> transitionAt(
    WidgetTester tester,
    double value, {
    required bool animationsEnabled,
  }) async {
    await tester.pumpWidget(
      orbitTestFrame(
        animationsEnabled: animationsEnabled,
        child: const Text('host'),
      ),
    );
    final context = tester.element(find.text('host'));
    final animation = AnimationController(
      vsync: const TestVSync(),
      duration: OrbitMotion.normal,
    )..value = value;
    addTearDown(animation.dispose);

    final page = orbitPage<void>(key: const ValueKey('page'), child: child);
    expect(page.transitionDuration, OrbitMotion.normal);
    expect(page.reverseTransitionDuration, OrbitMotion.normal);
    return page.transitionsBuilder(
      context,
      animation,
      const AlwaysStoppedAnimation<double>(0),
      child,
    );
  }

  double opacityFor(WidgetTester tester) => tester
      .widget<Opacity>(
        find.ancestor(of: find.text('settings'), matching: find.byType(Opacity)),
      )
      .opacity;

  double liftFor(WidgetTester tester) => tester
      .widget<Transform>(
        find.ancestor(
          of: find.text('settings'),
          matching: find.byType(Transform),
        ),
      )
      .transform
      .getTranslation()
      .y;

  testWidgets('reduce motion returns the page untouched', (tester) async {
    final built = await transitionAt(
      tester,
      0.4,
      animationsEnabled: false,
    );

    expect(built, same(child));
  });

  testWidgets('fades in and lifts 8 px, settling at full opacity', (
    tester,
  ) async {
    final built = await transitionAt(tester, 0.5, animationsEnabled: true);

    await tester.pumpWidget(
      orbitTestFrame(animationsEnabled: true, child: built),
    );

    final eased = OrbitMotion.curve.transform(0.5);
    expect(opacityFor(tester), closeTo(eased, 0.001));
    expect(liftFor(tester), closeTo(8 * (1 - eased), 0.001));

    final done = await transitionAt(tester, 1, animationsEnabled: true);
    await tester.pumpWidget(
      orbitTestFrame(animationsEnabled: true, child: done),
    );
    expect(opacityFor(tester), 1);
    expect(liftFor(tester), closeTo(0, 0.001));
  });
}
