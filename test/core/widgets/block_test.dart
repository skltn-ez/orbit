import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/theme/orbit_theme.dart';
import 'package:orbit/core/theme/orbit_palette.dart';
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

Widget _wrapWith(OrbitPalette palette, Widget child) {
  return MaterialApp(
    theme: buildOrbitTheme(palette),
    home: Scaffold(body: child),
  );
}

/// The Container that paints the block (its ShapeDecoration colour).
Color _fillOf(WidgetTester tester) {
  final box = tester.widget<Container>(
    find.descendant(
      of: find.byType(Block),
      matching: find.byType(Container),
    ).first,
  );
  return (box.decoration! as ShapeDecoration).color!;
}

void main() {
  setUp(useOrbitReducedMotion);

  testWidgets('Blocks: block renders label, number and caption in on-block', (
    tester,
  ) async {
    final onBlock = OrbitPalette.blocks.onBlock;

    await tester.pumpWidget(
      _wrapWith(
        OrbitPalette.blocks,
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
    expect(_fillOf(tester), const Color(0xFFFDE68A));
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('Mono: area block is a flat surface with ink text', (
    tester,
  ) async {
    final mono = OrbitPalette.mono;

    await tester.pumpWidget(
      _wrap(
        Block(
          color: mono.food,
          label: 'Calories left',
          icon: Icons.local_fire_department,
          number: '1,800',
          caption: 'Of 2,400 kcal',
          progress: 0.25,
        ),
      ),
    );

    expect(_fillOf(tester), mono.surface);
    final number = tester.widget<Text>(find.text('1,800'));
    expect(number.style!.color, mono.ink);
    final label = tester.widget<Text>(find.text('Calories left'));
    expect(label.style!.color, mono.ink);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('Mono: alert block keeps coral with onAccent text', (
    tester,
  ) async {
    final mono = OrbitPalette.mono;

    await tester.pumpWidget(
      _wrap(const Block(color: Color(0xFFFF8A7A), number: '-420')),
    );

    expect(mono.alert, const Color(0xFFFF8A7A));
    expect(_fillOf(tester), mono.alert);
    final number = tester.widget<Text>(find.text('-420'));
    expect(number.style!.color, mono.onAccent);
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
