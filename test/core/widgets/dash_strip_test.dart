import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/theme/orbit_theme.dart';
import 'package:orbit/core/widgets/dash_strip.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    theme: buildOrbitTheme(),
    home: Scaffold(body: SizedBox(width: 320, child: child)),
  );
}

Color _barColor(WidgetTester tester, int index) {
  final bar = tester.widget<Container>(find.byKey(Key('dash-$index')));
  return (bar.decoration! as BoxDecoration).color!;
}

void main() {
  const states = [
    DashState.done,
    DashState.partial,
    DashState.empty,
    DashState.muted,
    DashState.done,
    DashState.empty,
    DashState.empty,
  ];

  testWidgets('renders one dash per state with the matching colour', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(const DashStrip(states: states, todayIndex: 6)),
    );

    final colors = tester.element(find.byType(DashStrip)).orbitColors;
    expect(find.byKey(const Key('dash-cell-0')), findsOneWidget);
    expect(find.byKey(const Key('dash-cell-6')), findsOneWidget);
    expect(find.byKey(const Key('dash-cell-7')), findsNothing);

    expect(_barColor(tester, 0), colors.done);
    expect(_barColor(tester, 1), colors.donePartial);
    expect(_barColor(tester, 2), colors.line);
    expect(_barColor(tester, 3), colors.line.withValues(alpha: 0.4));
    expect(_barColor(tester, 4), colors.done);
  });

  testWidgets('only today gets the 1.5 px ring', (tester) async {
    await tester.pumpWidget(
      _wrap(const DashStrip(states: states, todayIndex: 6)),
    );

    expect(find.byKey(const Key('dash-ring-6')), findsOneWidget);
    expect(find.byKey(const Key('dash-ring-5')), findsNothing);

    final ring = tester.widget<Container>(find.byKey(const Key('dash-ring-6')));
    final shape =
        (ring.decoration! as ShapeDecoration).shape
            as RoundedSuperellipseBorder;
    expect(shape.side.width, DashStrip.ringWidth);
    expect(DashStrip.ringWidth, 1.5);
  });

  testWidgets('no ring when today is not in the strip', (tester) async {
    await tester.pumpWidget(
      _wrap(const DashStrip(states: states, todayIndex: -1)),
    );

    for (var i = 0; i < states.length; i++) {
      expect(find.byKey(Key('dash-ring-$i')), findsNothing);
    }
  });

  testWidgets('tapping a tappable dash reports its index', (tester) async {
    final taps = <int>[];
    await tester.pumpWidget(
      _wrap(DashStrip(states: states, todayIndex: 6, onTapIndex: taps.add)),
    );

    await tester.tap(find.byKey(const Key('dash-cell-2')));
    await tester.tap(find.byKey(const Key('dash-cell-4')));
    expect(taps, [2, 4]);
  });

  testWidgets('dashes marked not tappable ignore taps', (tester) async {
    final taps = <int>[];
    await tester.pumpWidget(
      _wrap(
        DashStrip(
          states: states,
          todayIndex: 6,
          onTapIndex: taps.add,
          tappable: const [false, true, true, false, true, true, true],
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('dash-cell-0')));
    await tester.tap(find.byKey(const Key('dash-cell-3')));
    expect(taps, isEmpty);

    await tester.tap(find.byKey(const Key('dash-cell-1')));
    expect(taps, [1]);
  });

  testWidgets('tappable dashes have a 48 dp hit area', (tester) async {
    await tester.pumpWidget(
      _wrap(DashStrip(states: states, todayIndex: 6, onTapIndex: (_) {})),
    );

    final cell = tester.getSize(find.byKey(const Key('dash-cell-0')));
    expect(cell.height, greaterThanOrEqualTo(48));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  });
}
