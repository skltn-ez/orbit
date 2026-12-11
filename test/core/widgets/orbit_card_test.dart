import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/theme/orbit_theme.dart';
import 'package:orbit/core/widgets/orbit_card.dart';

void main() {
  testWidgets('OrbitCard renders child and reports taps', (tester) async {
    var tapped = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildOrbitTheme(),
        home: Scaffold(
          body: OrbitCard(
            onTap: () => tapped++,
            child: const Text('Hello'),
          ),
        ),
      ),
    );

    expect(find.text('Hello'), findsOneWidget);
    await tester.tap(find.text('Hello'));
    expect(tapped, 1);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });
}
