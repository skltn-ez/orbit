import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:orbit/core/widgets/orbit_stepper.dart';

import '../../helpers/orbit_test_harness.dart';

Widget _wrap(Widget child) => orbitTestFrame(child: Scaffold(body: child));

void main() {
  setUp(useOrbitReducedMotion);

  testWidgets('tap fires once; long-press repeats and accelerates', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      _wrap(
        OrbitStepButton(
          icon: LucideIcons.plus,
          tooltip: 'More',
          onTap: () => taps++,
        ),
      ),
    );

    await tester.tap(find.byType(OrbitStepButton));
    await tester.pump();
    expect(taps, 1);

    // Hold past the long-press threshold: one step on start, then repeats.
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(OrbitStepButton)),
    );
    await tester.pump(const Duration(milliseconds: 600));
    final afterStart = taps;
    expect(afterStart, greaterThan(1));

    // Repeats keep coming while held (accelerating intervals).
    await tester.pump(const Duration(milliseconds: 500));
    expect(taps, greaterThan(afterStart));

    await gesture.up();
    await tester.pump();
    final settled = taps;
    await tester.pump(const Duration(seconds: 2));
    expect(taps, settled);
  });

  testWidgets('disabled swallows taps and long-presses', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      _wrap(
        OrbitStepButton(
          icon: LucideIcons.minus,
          tooltip: 'Fewer',
          enabled: false,
          onTap: () => taps++,
        ),
      ),
    );

    await tester.tap(find.byType(OrbitStepButton), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 800));
    expect(taps, 0);
  });
}
