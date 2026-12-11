import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/theme/orbit_colors.dart';
import 'package:orbit/core/theme/orbit_palette.dart';
import 'package:orbit/core/theme/orbit_theme.dart';
import 'package:orbit/core/widgets/block.dart';

import '../helpers/orbit_test_harness.dart';

/// Pumps one Mono [Block] and returns the painted fill and the on-block text
/// colour. Reads the real widget tree, not the palette, so a regression in
/// `Block` shows up here.
Future<({Color fill, Color text})> _pumpMonoBlock(
  WidgetTester tester,
  Color role,
) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: buildOrbitTheme(OrbitPalette.mono),
      home: Scaffold(
        body: Block(color: role, label: 'Label', number: '1,800'),
      ),
    ),
  );
  final box = tester.widget<Container>(
    find
        .descendant(of: find.byType(Block), matching: find.byType(Container))
        .first,
  );
  final fill = (box.decoration! as ShapeDecoration).color!;
  final number = tester.widget<Text>(find.text('1,800'));
  final label = tester.widget<Text>(find.text('Label'));
  expect(
    number.style!.color,
    label.style!.color,
    reason: 'label and number share one on-block colour',
  );
  return (fill: fill, text: number.style!.color!);
}

void main() {
  setUp(useOrbitReducedMotion);

  final mono = OrbitPalette.mono;

  // Each Mono block background the app paints, with the role colour that
  // `Block` and the feature cards pass in.
  final monoBlocks = <String, Color>{
    'habit': mono.habit,
    'food': mono.food,
    'money': mono.money,
    'train': mono.train,
    'alert': mono.alert,
  };

  for (final entry in monoBlocks.entries) {
    testWidgets('Mono ${entry.key} block text passes 4.5:1 on its fill', (
      tester,
    ) async {
      final painted = await _pumpMonoBlock(tester, entry.value);

      expect(
        contrastRatio(painted.text, painted.fill),
        greaterThanOrEqualTo(4.5),
        reason: '${entry.key} text ${painted.text} on fill ${painted.fill}',
      );
      expect(tester, meetsGuideline(androidTapTargetGuideline));
    });
  }

  testWidgets('Mono area blocks are flat surface with ink text', (
    tester,
  ) async {
    final painted = await _pumpMonoBlock(tester, mono.money);
    expect(painted.fill, mono.surface);
    expect(painted.text, mono.ink);
  });

  testWidgets('Mono alert block keeps coral with onAccent text', (
    tester,
  ) async {
    final painted = await _pumpMonoBlock(tester, mono.alert);
    expect(painted.fill, mono.alert);
    expect(painted.text, mono.onAccent);
  });

  test('the helpers agree with the painted pairs for every Mono block', () {
    final colors = OrbitColors.dark;
    for (final role in monoBlocks.values) {
      expect(
        contrastRatio(colors.onBlockFill(role), colors.blockFill(role)),
        greaterThanOrEqualTo(4.5),
      );
    }
  });

  test('every preset, including Mono, passes passesContrast', () {
    for (final palette in OrbitPalette.presets) {
      expect(palette.passesContrast, isTrue, reason: palette.id);
    }
  });
}
