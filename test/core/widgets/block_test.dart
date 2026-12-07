import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/theme/orbit_theme.dart';
import 'package:orbit/core/theme/orbit_colors.dart';
import 'package:orbit/core/widgets/block.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    theme: buildOrbitTheme(),
    home: Scaffold(body: child),
  );
}

void main() {
  testWidgets('Block renders label, number and caption in on-block', (
    tester,
  ) async {
    final onBlock = buildOrbitTheme()
        .extension<OrbitColors>()!
        .onBlock;

    await tester.pumpWidget(
      _wrap(
        Block(
          color: const Color(0xFFFDE68A),
          label: 'Calories left',
          icon: Icons.local_fire_department,
          number: '1,800',
          caption: 'Of 2,400 kcal',
          progress: 0.25,
        ),
      ),
    );

    expect(find.text('Calories left'), findsOneWidget);
    expect(find.text('1,800'), findsOneWidget);
    expect(find.text('Of 2,400 kcal'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);

    final number = tester.widget<Text>(find.text('1,800'));
    expect(number.style!.color, onBlock);
  });

  testWidgets('Block without optional fields still lays out', (tester) async {
    await tester.pumpWidget(
      _wrap(const Block(color: Colors.blue, number: '42')),
    );
    expect(find.text('42'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
