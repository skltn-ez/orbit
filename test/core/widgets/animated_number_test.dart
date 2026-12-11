import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/money/paisa.dart';
import 'package:orbit/core/widgets/animated_number.dart';

import '../../helpers/orbit_test_harness.dart';

/// AnimatedNumber: counts to a new value, stays still otherwise, and draws
/// the final value immediately when animations are disabled.
void main() {
  setUp(useOrbitReducedMotion);

  testWidgets('disabled animations draw the final value on the first frame', (
    tester,
  ) async {
    await tester.pumpWidget(
      orbitTestFrame(
        child: AnimatedNumber(value: 7, format: (v) => '${v.round()} kcal'),
      ),
    );

    expect(find.text('7 kcal'), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('disabled animations never leave a ticker running on change', (
    tester,
  ) async {
    var value = 0;
    late StateSetter setHost;
    await tester.pumpWidget(
      orbitTestFrame(
        child: StatefulBuilder(
          builder: (context, setState) {
            setHost = setState;
            return AnimatedNumber(value: value, format: (v) => '${v.round()}');
          },
        ),
      ),
    );

    setHost(() => value = 12);
    await tester.pump();

    expect(find.text('12'), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('counts up through the tween, then settles on the value', (
    tester,
  ) async {
    useOrbitMotion(true);
    var value = 0;
    late StateSetter setHost;
    await tester.pumpWidget(
      orbitTestFrame(
        animationsEnabled: true,
        child: StatefulBuilder(
          builder: (context, setState) {
            setHost = setState;
            return AnimatedNumber(value: value, format: (v) => '${v.round()}');
          },
        ),
      ),
    );
    expect(find.text('0'), findsOneWidget);

    setHost(() => value = 10);
    await tester.pump(); // start the tween at its current value
    expect(find.text('0'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 100));
    final middle = _valueOnScreen(tester);
    expect(middle, greaterThan(0));
    expect(middle, lessThan(10));

    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('10'), findsOneWidget);
    // One more frame lets the completed controller drop its tick.
    await tester.pump(const Duration(milliseconds: 1));
    expect(tester.hasRunningAnimations, isFalse);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('a rebuild with the same value does not restart the tween', (
    tester,
  ) async {
    useOrbitMotion(true);
    late StateSetter setHost;
    await tester.pumpWidget(
      orbitTestFrame(
        animationsEnabled: true,
        child: StatefulBuilder(
          builder: (context, setState) {
            setHost = setState;
            return AnimatedNumber(value: 5, format: (v) => '${v.round()}');
          },
        ),
      ),
    );
    expect(find.text('5'), findsOneWidget);

    setHost(() {});
    await tester.pump();

    expect(find.text('5'), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('formats tweened paisa with the NPR formatter', (tester) async {
    await tester.pumpWidget(
      orbitTestFrame(
        animationsEnabled: true,
        child: AnimatedNumber(
          value: 12500050,
          format: (v) => formatPaisa(v.round()),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Rs 1,25,000.50'), findsOneWidget);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });
}

/// The integer currently rendered by the only [AnimatedNumber] on screen.
int _valueOnScreen(WidgetTester tester) {
  final text = tester.widget<Text>(
    find.descendant(
      of: find.byType(AnimatedNumber),
      matching: find.byType(Text),
    ),
  );
  return int.parse(text.data!);
}
