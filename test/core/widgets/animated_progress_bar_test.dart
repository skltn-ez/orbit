import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/widgets/animated_progress_bar.dart';

import '../../helpers/orbit_test_harness.dart';

/// AnimatedProgressBar: slides to a new value, snaps under reduce motion, and
/// keeps one bar thickness/rounding for every screen.
void main() {
  setUp(useOrbitReducedMotion);

  const fill = Color(0xFF112233);
  const track = Color(0xFF445566);

  Widget bar(double value) => Align(
    alignment: Alignment.topLeft,
    child: SizedBox(
      width: 100,
      child: AnimatedProgressBar(
        value: value,
        color: fill,
        trackColor: track,
      ),
    ),
  );

  double fillWidth(WidgetTester tester) => tester
      .getSize(
        find.byWidgetPredicate((w) => w is ColoredBox && w.color == fill),
      )
      .width;

  testWidgets('disabled animations show the target width immediately', (
    tester,
  ) async {
    await tester.pumpWidget(orbitTestFrame(child: bar(0.25)));

    expect(fillWidth(tester), closeTo(25, 0.5));
    expect(tester.hasRunningAnimations, isFalse);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('disabled animations follow a value change without a ticker', (
    tester,
  ) async {
    var value = 0.1;
    late StateSetter setHost;
    await tester.pumpWidget(
      orbitTestFrame(
        child: StatefulBuilder(
          builder: (context, setState) {
            setHost = setState;
            return bar(value);
          },
        ),
      ),
    );
    expect(fillWidth(tester), closeTo(10, 0.5));

    setHost(() => value = 0.6);
    await tester.pump();

    expect(fillWidth(tester), closeTo(60, 0.5));
    expect(tester.hasRunningAnimations, isFalse);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('slides to the new value over 250 ms', (tester) async {
    useOrbitMotion(true);
    var value = 0.2;
    late StateSetter setHost;
    await tester.pumpWidget(
      orbitTestFrame(
        animationsEnabled: true,
        child: StatefulBuilder(
          builder: (context, setState) {
            setHost = setState;
            return bar(value);
          },
        ),
      ),
    );

    setHost(() => value = 1.0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final middle = fillWidth(tester);
    expect(middle, greaterThan(20));
    expect(middle, lessThan(100));

    await tester.pump(const Duration(milliseconds: 160));
    expect(fillWidth(tester), closeTo(100, 0.5));
    expect(tester.hasRunningAnimations, isFalse);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('clamps out-of-range values', (tester) async {
    await tester.pumpWidget(orbitTestFrame(child: bar(1.8)));
    expect(fillWidth(tester), closeTo(100, 0.5));

    await tester.pumpWidget(orbitTestFrame(child: bar(-0.5)));
    expect(fillWidth(tester), closeTo(0, 0.5));
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('uses the design bar thickness', (tester) async {
    await tester.pumpWidget(orbitTestFrame(child: bar(0.5)));
    expect(
      tester.getSize(find.byType(AnimatedProgressBar)).height,
      AnimatedProgressBar.thickness,
    );
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });
}
