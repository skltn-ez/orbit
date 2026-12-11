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

const _accent = Color(0xFF86EFAC);
const _accent2 = Color(0xFF93C5FD);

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
            accentColor: _accent,
            onSelected: (i) => selected = i,
          ),
        ),
      ),
    );

    expect(find.text('One'), findsOneWidget);
    expect(find.text('Two'), findsOneWidget);
    expect(find.text('Three'), findsOneWidget);
    expect(tester, meetsGuideline(androidTapTargetGuideline));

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
            accentColor: _accent2,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final pill = tester.widget<DecoratedBox>(
      find.byWidgetPredicate(
        (w) =>
            w is DecoratedBox &&
            w.decoration is ShapeDecoration &&
            (w.decoration as ShapeDecoration).color == _accent2,
      ),
    );
    expect(pill, isNotNull);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('the painted track stays 44px inside a 48px target', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        SizedBox(
          width: 300,
          child: SegmentedSelector(
            segments: _segments,
            selectedIndex: 0,
            accentColor: _accent,
          ),
        ),
      ),
    );

    // Widget height is the 48dp tap-target minimum.
    expect(
      tester.getSize(find.byType(SegmentedSelector)).height,
      greaterThanOrEqualTo(48),
    );
    // The surface2 track is the 44px visual inside it.
    final track = tester.widget<Container>(
      find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.decoration is ShapeDecoration &&
            (w.decoration as ShapeDecoration).color ==
                OrbitColors.dark.surface2,
      ),
    );
    expect(tester.getSize(find.byWidget(track)).height, closeTo(44, 0.5));
  });
}
