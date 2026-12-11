import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/theme/orbit_theme.dart';
import 'package:orbit/core/theme/orbit_colors.dart';
import 'package:orbit/core/widgets/segment_pager.dart';
import 'package:orbit/core/widgets/segmented_selector.dart';

void main() {
  testWidgets('swipe moves pages and syncs the selector', (tester) async {
    final changed = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildOrbitTheme(),
        home: Scaffold(
          body: SegmentPager(
            segments: const [
              OrbitSegment(label: 'A'),
              OrbitSegment(label: 'B'),
              OrbitSegment(label: 'C'),
            ],
            accentColor: OrbitColors.dark.train,
            onPageChanged: changed.add,
            children: const [
              Center(child: Text('page-a')),
              Center(child: Text('page-b')),
              Center(child: Text('page-c')),
            ],
          ),
        ),
      ),
    );

    expect(find.text('page-a'), findsOneWidget);

    await tester.fling(
      find.byType(PageView),
      const Offset(-400, 0),
      1000,
    );
    await tester.pumpAndSettle();

    expect(find.text('page-b'), findsOneWidget);
    expect(changed, contains(1));

    final selector = tester.widget<SegmentedSelector>(
      find.byType(SegmentedSelector),
    );
    expect(selector.selectedIndex, 1);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('tapping a segment animates to that page', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildOrbitTheme(),
        home: Scaffold(
          body: SegmentPager(
            segments: const [
              OrbitSegment(label: 'A'),
              OrbitSegment(label: 'B'),
            ],
            accentColor: OrbitColors.dark.habit,
            children: const [
              Center(child: Text('page-a')),
              Center(child: Text('page-b')),
            ],
          ),
        ),
      ),
    );

    await tester.tap(find.text('B'));
    await tester.pumpAndSettle();

    expect(find.text('page-b'), findsOneWidget);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });
}
