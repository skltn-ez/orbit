import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/theme/orbit_theme.dart';

/// Shared motion harness for Orbit widget tests.
///
/// Every animated Orbit widget reads `MediaQuery.disableAnimationsOf(context)`
/// through `OrbitMotion` (`lib/core/motion/orbit_motion.dart`). Flutter fills
/// that MediaQuery value from the platform's accessibility features, so tests
/// flip the same switch the phone's "Remove animations" setting does — there
/// is no test-only flag in production code.
///
/// Default for the whole suite: **animations OFF**, i.e. final values on the
/// first frame and no ticker left running. That is what keeps the existing
/// tests fast and deterministic.
///
/// Usage (call from `setUp` so one file cannot leak the flag into the next):
///
/// ```dart
/// setUp(useOrbitReducedMotion);        // every test that is not about motion
/// setUp(() => useOrbitMotion(true));   // motion tests: animate, then
///                                      // advance with tester.pump(Duration)
/// ```
void useOrbitMotion(bool animationsEnabled) {
  TestWidgetsFlutterBinding.ensureInitialized()
          .platformDispatcher
          .accessibilityFeaturesTestValue =
      FakeAccessibilityFeatures(disableAnimations: !animationsEnabled);
}

/// `setUp(useOrbitReducedMotion)` — the default for every test file.
void useOrbitReducedMotion() => useOrbitMotion(false);

/// A tiny host for isolated widget tests (no router, no database).
///
/// Wraps [child] in the real Orbit theme and in a `MediaQuery` whose
/// `disableAnimations` follows [animationsEnabled] (default: disabled), so a
/// widget test can exercise both the "snap" and the "animate" path without a
/// full app. The MediaQuery sits *inside* [MaterialApp] because MaterialApp
/// installs its own from the view and would ignore an outer one.
///
/// **A real `AnimationController` also needs [useOrbitMotion]`(true)`.**
/// `AnimationController` shortens every duration to 5% when
/// `SemanticsBinding.disableAnimations` is set (the platform flag this
/// harness's `setUp(useOrbitReducedMotion)` flips), and that flag is *not*
/// the same thing as the MediaQuery value. A test that measures a mid-frame
/// value of an implicitly animated widget must therefore do both:
///
/// ```dart
/// useOrbitMotion(true);
/// await pumpWidget(orbitTestFrame(animationsEnabled: true, child: ...));
/// ```
Widget orbitTestFrame({required Widget child, bool animationsEnabled = false}) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: buildOrbitTheme(),
    builder: (context, navigator) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(disableAnimations: !animationsEnabled),
      child: navigator ?? const SizedBox.shrink(),
    ),
    home: child,
  );
}
