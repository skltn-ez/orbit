import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/widgets/appear_on_mount.dart';

import '../../helpers/orbit_test_harness.dart';

/// AppearOnMount: a new row fades + lifts in once, and does nothing at all
/// when animations are disabled.
void main() {
  setUp(useOrbitReducedMotion);

  Widget frame({required Widget child, bool animationsEnabled = false}) =>
      orbitTestFrame(
        animationsEnabled: animationsEnabled,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: 200, child: child),
        ),
      );

  double opacityOf(WidgetTester tester) => tester
      .widget<Opacity>(
        find.descendant(
          of: find.byType(AppearOnMount),
          matching: find.byType(Opacity),
        ),
      )
      .opacity;

  double offsetY(WidgetTester tester) {
    final transform = tester.widget<Transform>(
      find.descendant(
        of: find.byType(AppearOnMount),
        matching: find.byType(Transform),
      ),
    );
    return transform.transform.getTranslation().y;
  }

  testWidgets('disabled animations show the row fully, with no Opacity', (
    tester,
  ) async {
    await tester.pumpWidget(
      frame(child: const AppearOnMount(child: Text('row'))),
    );

    expect(find.text('row'), findsOneWidget);
    expect(find.byType(Opacity), findsNothing);
    expect(tester.hasRunningAnimations, isFalse);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('enabled animations start hidden and 8 px low, then settle', (
    tester,
  ) async {
    useOrbitMotion(true);
    await tester.pumpWidget(
      frame(animationsEnabled: true, child: const AppearOnMount(child: Text('row'))),
    );

    expect(opacityOf(tester), 0);
    expect(offsetY(tester), 8);

    await tester.pump(const Duration(milliseconds: 100));
    expect(opacityOf(tester), greaterThan(0));
    expect(opacityOf(tester), lessThan(1));
    expect(offsetY(tester), greaterThan(0));
    expect(offsetY(tester), lessThan(8));

    await tester.pump(const Duration(milliseconds: 160));
    expect(opacityOf(tester), 1);
    expect(offsetY(tester), closeTo(0, 0.001));
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('a rebuild with the same state does not replay the entrance', (
    tester,
  ) async {
    useOrbitMotion(true);
    var label = 'row';
    late StateSetter setHost;
    await tester.pumpWidget(
      frame(
        animationsEnabled: true,
        child: StatefulBuilder(
          builder: (context, setState) {
            setHost = setState;
            return AppearOnMount(child: Text(label));
          },
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 260));
    expect(opacityOf(tester), 1);

    setHost(() => label = 'row 2');
    await tester.pump();

    expect(find.text('row 2'), findsOneWidget);
    expect(opacityOf(tester), 1);
    expect(offsetY(tester), closeTo(0, 0.001));
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('a newly keyed row animates while existing rows stay settled', (
    tester,
  ) async {
    useOrbitMotion(true);
    var extra = false;
    late StateSetter setHost;
    await tester.pumpWidget(
      frame(
        animationsEnabled: true,
        child: StatefulBuilder(
          builder: (context, setState) {
            setHost = setState;
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const AppearOnMount(
                  key: ValueKey('a'),
                  child: Text('row a'),
                ),
                const AppearOnMount(
                  key: ValueKey('b'),
                  child: Text('row b'),
                ),
                if (extra)
                  const AppearOnMount(
                    key: ValueKey('c'),
                    child: Text('row c'),
                  ),
              ],
            );
          },
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 260));

    // Insert a third row: it starts its own entrance, the first two do not
    // replay theirs.
    setHost(() => extra = true);
    await tester.pump();

    double opacityOfKey(String key) => tester
        .widget<Opacity>(
          find.descendant(
            of: find.byKey(ValueKey(key)),
            matching: find.byType(Opacity),
          ),
        )
        .opacity;

    expect(opacityOfKey('a'), 1);
    expect(opacityOfKey('b'), 1);
    expect(opacityOfKey('c'), 0);

    await tester.pump(const Duration(milliseconds: 260));
    expect(opacityOfKey('c'), 1);
    expect(tester.hasRunningAnimations, isFalse);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });
}
