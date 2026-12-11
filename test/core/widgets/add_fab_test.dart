import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/theme/orbit_theme.dart';
import 'package:orbit/core/theme/orbit_colors.dart';
import 'package:orbit/core/widgets/add_fab.dart';

void main() {
  testWidgets('AddFab is a 58px accent square with an a11y label', (
    tester,
  ) async {
    var tapped = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildOrbitTheme(),
        home: Scaffold(
          body: Center(
            child: AddFab(
              color: OrbitColors.dark.food,
              label: 'Log food',
              onPressed: () => tapped++,
            ),
          ),
        ),
      ),
    );

    expect(find.bySemanticsLabel('Log food'), findsOneWidget);
    expect(
      tester.getSize(find.byType(AddFab)),
      const Size(AddFab.size, AddFab.size),
    );

    await tester.tap(find.byType(AddFab));
    expect(tapped, 1);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });
}
