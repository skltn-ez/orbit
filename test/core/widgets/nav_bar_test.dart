import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/theme/orbit_theme.dart';
import 'package:orbit/core/widgets/nav_bar.dart';

Widget _wrap({required int index, required ValueChanged<int> onSelected}) {
  return MaterialApp(
    theme: buildOrbitTheme(),
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: 360,
          height: OrbitNavBar.height,
          child: OrbitNavBar(currentIndex: index, onSelected: onSelected),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('renders the five tabs', (tester) async {
    await tester.pumpWidget(_wrap(index: 0, onSelected: (_) {}));
    for (final tab in OrbitTab.values) {
      expect(find.text(tab.label), findsOneWidget);
    }
  });

  testWidgets('tap selects a tab', (tester) async {
    int? selected;
    await tester.pumpWidget(_wrap(index: 0, onSelected: (i) => selected = i));

    await tester.tap(find.text('Fuel'));
    expect(selected, OrbitTab.fuel.index);
  });

  testWidgets('drag previews and commits on release', (tester) async {
    int? selected;
    await tester.pumpWidget(_wrap(index: 0, onSelected: (i) => selected = i));

    // Each tab is 360/5 = 72px wide; drag left ~2.4 tabs.
    await tester.drag(find.byType(OrbitNavBar), const Offset(-170, 0));
    await tester.pumpAndSettle();

    expect(selected, OrbitTab.fuel.index);
  });
}
