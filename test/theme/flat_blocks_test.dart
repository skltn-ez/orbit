import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/theme/orbit_colors.dart';
import 'package:orbit/core/theme/orbit_palette.dart';

void main() {
  group('flatBlocks', () {
    test('only Mono and Mono OLED are flat', () {
      expect(OrbitPalette.mono.flatBlocks, isTrue);
      expect(OrbitPalette.monoOled.flatBlocks, isTrue);
      for (final palette in OrbitPalette.presets.skip(2)) {
        expect(palette.flatBlocks, isFalse, reason: palette.id);
      }
    });

    test('custom palettes are never flat and JSON does not store it', () {
      final custom = OrbitPalette.custom(
        ground: OrbitPalette.mono.ground,
        surface: OrbitPalette.mono.surface,
        ink: OrbitPalette.mono.ink,
        habit: const Color(0xFFC4B5FD),
        food: const Color(0xFFFDE68A),
        money: const Color(0xFF86EFAC),
        train: const Color(0xFF93C5FD),
        alert: const Color(0xFFFCA5A5),
        from: 'mono',
      );
      expect(custom.flatBlocks, isFalse);
      expect(custom.toJson().contains('flat'), isFalse);
      expect(OrbitPalette.fromJson(custom.toJson())!.flatBlocks, isFalse);
    });

    test('flatBlocks is part of palette equality and hashCode', () {
      final flat = OrbitPalette.mono;
      final notFlat = OrbitPalette.derived(
        id: flat.id,
        name: flat.name,
        ground: flat.ground,
        surface: flat.surface,
        ink: flat.ink,
        muted: flat.muted,
        onBlock: flat.onBlock,
        habit: flat.habit,
        food: flat.food,
        money: flat.money,
        train: flat.train,
        alert: flat.alert,
        surfaceNav: flat.surfaceNav,
        hairline: flat.hairline,
        surface2: flat.surface2,
        sheet: flat.sheet,
        text3: flat.text3,
        disabled: flat.disabled,
        onAccent: flat.onAccent,
      );
      expect(notFlat.flatBlocks, isFalse);
      expect(flat == notFlat, isFalse);
      expect(flat.hashCode == notFlat.hashCode, isFalse);
    });

    test('OrbitColors copies the flag from its palette', () {
      expect(OrbitColors.dark.flatBlocks, isTrue);
      final blocks = OrbitColors.fromPalette(OrbitPalette.blocks);
      expect(blocks.flatBlocks, isFalse);
      expect(OrbitColors.dark == blocks, isFalse);
    });
  });

  group('blockFill and onBlockFill', () {
    final mono = OrbitColors.dark;
    final blocks = OrbitColors.fromPalette(OrbitPalette.blocks);

    test('Mono: area roles become surface with ink text', () {
      for (final role in [mono.habit, mono.food, mono.money, mono.train]) {
        expect(mono.blockFill(role), mono.surface);
        expect(mono.onBlockFill(role), mono.ink);
      }
    });

    test('Mono: alert keeps coral with onAccent text', () {
      expect(mono.blockFill(mono.alert), mono.alert);
      expect(mono.onBlockFill(mono.alert), mono.onAccent);
      expect(mono.onAccent, const Color(0xFF141416));
    });

    test('Blocks: every role keeps its colour and onBlock text', () {
      for (final role in [
        blocks.habit,
        blocks.food,
        blocks.money,
        blocks.train,
        blocks.alert,
      ]) {
        expect(blocks.blockFill(role), role);
        expect(blocks.onBlockFill(role), blocks.onBlock);
      }
    });
  });

  group('Mono habit tints derive from done', () {
    test('habitMid and habitLow blend done, not the surface', () {
      final mono = OrbitPalette.mono;
      expect(
        mono.habitMid,
        OrbitPalette.blend(mono.done, mono.ground, 0.35),
      );
      expect(
        mono.habitLow,
        OrbitPalette.blend(mono.done, mono.ground, 0.60),
      );
    });
  });
}
