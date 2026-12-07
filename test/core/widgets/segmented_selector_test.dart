import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/theme/orbit_theme.dart';
import 'package:orbit/core/theme/orbit_colors.dart';
import 'package:orbit/core/widgets/segmented_selector.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    theme: buildOrbitTheme(),
    home: Scaffold(body: Center(child: child)),
  );
}

const _segments = [
  OrbitSegment(label: 'One'),
  OrbitSegment(label: 'Two'),
  OrbitSegment(label: 'Three'),
];

void main() {
  testWidgets('renders all segments and reports selection', (tester) async {
    int? selected;
    await tester.pumpWidget(
      _wrap(
        SizedBox(
          width: 300,
          child: SegmentedSelector(
            segments: _segments,
            selectedIndex: 0,
            accentColor: OrbitColors.dark.food,
            onSelected: (i) => selected = i,
          ),
        ),
      ),
    );

    expect(find.text('One'), findsOneWidget);
    expect(find.text('Two'), findsOneWidget);
    expect(find.text('Three'), findsOneWidget);

    await tester.tap(find.text('Three'));
    expect(selected, 2);
  });

  testWidgets('pill uses the accent colour', (tester) async {
    await tester.pumpWidget(
      _wrap(
        SizedBox(
          width: 300,
          child: SegmentedSelector(
            segments: _segments,
            selectedIndex: 1,
            accentColor: OrbitColors.dark.money,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final pill = tester.widget<DecoratedBox>(
      find.byWidgetPredicate(
        (w) =>
            w is DecoratedBox &&
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).color == OrbitColors.dark.money,
      ),
    );
    expect(pill, isNotNull);
  });
}
