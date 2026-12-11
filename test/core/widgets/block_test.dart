import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/theme/orbit_theme.dart';
import 'package:orbit/core/theme/orbit_colors.dart';
import 'package:orbit/core/widgets/animated_number.dart';
import 'package:orbit/core/widgets/animated_progress_bar.dart';
import 'package:orbit/core/widgets/block.dart';

import '../../helpers/orbit_test_harness.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    theme: buildOrbitTheme(),
    home: Scaffold(body: child),
  );
}

void main() {
  setUp(useOrbitReducedMotion);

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
    expect(find.byType(AnimatedProgressBar), findsOneWidget);

    final number = tester.widget<Text>(find.text('1,800'));
    expect(number.style!.color, onBlock);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('Block without optional fields still lays out', (tester) async {
    await tester.pumpWidget(
      _wrap(const Block(color: Colors.blue, number: '42')),
    );
    expect(find.text('42'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('a live numberValue counts up instead of jumping', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        const Block(
          color: Colors.blue,
          number: 'ignored',
          numberValue: 72,
          numberFormat: _percent,
        ),
      ),
    );

    expect(find.byType(AnimatedNumber), findsOneWidget);
    expect(find.text('72%'), findsOneWidget);
    expect(find.text('ignored'), findsNothing);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });
}

String _percent(num value) => '${value.round()}%';
