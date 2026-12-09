import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/theme/orbit_colors.dart';
import 'package:orbit/core/theme/orbit_palette.dart';
import 'package:orbit/core/theme/orbit_theme.dart';

/// Every preset must be readable: `onBlock` on each block colour, `ink` and
/// `muted` on ground and surface. Contrast is WCAG 2 (relative luminance).
void main() {
  group('presets pass WCAG AA (4.5:1)', () {
    for (final palette in OrbitPalette.presets) {
      test(palette.name, () {
        for (final role in OrbitPalette.blockRoles) {
          final ratio = contrastRatio(palette.onBlock, palette.colorFor(role));
          expect(
            ratio,
            greaterThanOrEqualTo(4.5),
            reason:
                '${palette.name}: onBlock on $role is '
                '${ratio.toStringAsFixed(2)}:1',
          );
        }
        for (final (textName, text, backgroundName, background) in [
          ('ink', palette.ink, 'ground', palette.ground),
          ('ink', palette.ink, 'surface', palette.surface),
          ('muted', palette.muted, 'ground', palette.ground),
          ('muted', palette.muted, 'surface', palette.surface),
        ]) {
          final ratio = contrastRatio(text, background);
          expect(
            ratio,
            greaterThanOrEqualTo(4.5),
            reason:
                '${palette.name}: $textName on $backgroundName is '
                '${ratio.toStringAsFixed(2)}:1',
          );
        }
        expect(palette.passesContrast, isTrue);
      });
    }
  });

  test('Blocks keeps today\'s token values exactly', () {
    final colors = OrbitColors.fromPalette(OrbitPalette.blocks);
    expect(colors.ground, OrbitColors.tokenValues['ground']);
    expect(colors.surface, OrbitColors.tokenValues['surface']);
    expect(colors.surfaceNav, OrbitColors.tokenValues['surface-nav']);
    expect(colors.hairline, OrbitColors.tokenValues['hairline']);
    expect(colors.ink, OrbitColors.tokenValues['ink']);
    expect(colors.muted, OrbitColors.tokenValues['muted']);
    expect(colors.onBlock, OrbitColors.tokenValues['on-block']);
    expect(colors.habit, OrbitColors.tokenValues['habit']);
    expect(colors.habitMid, OrbitColors.tokenValues['habit-mid']);
    expect(colors.habitLow, OrbitColors.tokenValues['habit-low']);
    expect(colors.food, OrbitColors.tokenValues['food']);
    expect(colors.money, OrbitColors.tokenValues['money']);
    expect(colors.train, OrbitColors.tokenValues['train']);
    expect(colors.alert, OrbitColors.tokenValues['alert']);
    expect(colors.blockTrack, OrbitColors.tokenValues['block-track']);
  });

  group('derived colours', () {
    test('habit mid/low sit between habit and ground', () {
      final p = OrbitPalette.catppuccin;
      final mid = OrbitPalette.blend(p.habit, p.ground, 0.35);
      final low = OrbitPalette.blend(p.habit, p.ground, 0.60);
      expect(p.habitMid, mid);
      expect(p.habitLow, low);
      // Mid is lighter than low for every preset.
      expect(
        relativeLuminance(p.habitMid),
        greaterThan(relativeLuminance(p.habitLow)),
      );
    });

    test('blockTrack is onBlock at 18% alpha', () {
      for (final p in OrbitPalette.presets) {
        expect(p.blockTrack.a, closeTo(0.18, 0.01));
        expect(p.blockTrack.r, closeTo(p.onBlock.r, 0.001));
      }
    });

    test('surfaceNav and hairline follow ground and surface', () {
      final p = OrbitPalette.tokyoNight;
      expect(p.surfaceNav, OrbitPalette.blend(p.ground, p.surface, 0.75));
      expect(p.hairline, OrbitPalette.blend(p.surface, p.ink, 0.04));
    });
  });

  group('custom palettes', () {
    test('start from a preset copy and keep its derived colours', () {
      final copy = OrbitPalette.custom(
        ground: OrbitPalette.nord.ground,
        surface: OrbitPalette.nord.surface,
        ink: OrbitPalette.nord.ink,
        habit: OrbitPalette.nord.habit,
        food: OrbitPalette.nord.food,
        money: OrbitPalette.nord.money,
        train: OrbitPalette.nord.train,
        alert: OrbitPalette.nord.alert,
        from: 'nord',
      );
      expect(copy.onBlock, OrbitPalette.nord.onBlock);
      expect(copy.habitMid, OrbitPalette.nord.habitMid);
      expect(copy.passesContrast, isTrue);
    });

    test('JSON round-trips the eight picks', () {
      final custom = OrbitPalette.custom(
        ground: const Color(0xFF101010),
        surface: const Color(0xFF1C1C1C),
        ink: const Color(0xFFF0F0F0),
        habit: const Color(0xFFC4B5FD),
        food: const Color(0xFFFDE68A),
        money: const Color(0xFF86EFAC),
        train: const Color(0xFF93C5FD),
        alert: const Color(0xFFFCA5A5),
        from: 'blocks',
      );
      final parsed = OrbitPalette.fromJson(custom.toJson());
      expect(parsed, isNotNull);
      expect(parsed!.id, 'custom');
      expect(parsed.ground, custom.ground);
      expect(parsed.surface, custom.surface);
      expect(parsed.ink, custom.ink);
      expect(parsed.habit, custom.habit);
      expect(parsed.food, custom.food);
      expect(parsed.money, custom.money);
      expect(parsed.train, custom.train);
      expect(parsed.alert, custom.alert);
      expect(parsed.customFrom, 'blocks');
      expect(parsed.habitMid, custom.habitMid);
      expect(parsed.blockTrack, custom.blockTrack);
    });

    test('invalid or missing JSON returns null', () {
      expect(OrbitPalette.fromJson('not json'), isNull);
      expect(OrbitPalette.fromJson('{}'), isNull);
      expect(
        OrbitPalette.fromJson(
          '{"ground":"#121212","surface":"#1e1e1e","ink":"#f4f4f4",'
          '"habit":"oops","food":"#fde68a","money":"#86efac",'
          '"train":"#93c5fd","alert":"#fca5a5"}',
        ),
        isNull,
      );
    });
  });

  group('hex helpers', () {
    test('parses #RRGGBB and RRGGBB', () {
      expect(parseHexColor('#121214'), const Color(0xFF121214));
      expect(parseHexColor('121214'), const Color(0xFF121214));
      expect(parseHexColor(' #FDE68A '), const Color(0xFFFDE68A));
    });

    test('rejects bad hex', () {
      expect(parseHexColor(''), isNull);
      expect(parseHexColor('#12345'), isNull);
      expect(parseHexColor('#1234567'), isNull);
      expect(parseHexColor('zzzzzz'), isNull);
      expect(parseHexColor('#GGGGGG'), isNull);
    });

    test('formats uppercase hex', () {
      expect(colorToHex(const Color(0xFFFDE68A)), '#FDE68A');
      expect(colorToHex(const Color(0xFF0A0B0C)), '#0A0B0C');
    });
  });

  group('value equality', () {
    test('OrbitColors == and hashCode cover every field', () {
      final a = OrbitColors.fromPalette(OrbitPalette.blocks);
      final b = OrbitColors.fromPalette(OrbitPalette.blocks);
      expect(a, b);
      expect(a.hashCode, b.hashCode);

      // Every field participates: changing any one breaks equality.
      Color other(Color c) =>
          c == const Color(0xFF000000) ? const Color(0xFF111111) : const Color(0xFF000000);
      expect(a.copyWith(ground: other(a.ground)), isNot(b));
      expect(a.copyWith(surface: other(a.surface)), isNot(b));
      expect(a.copyWith(surfaceNav: other(a.surfaceNav)), isNot(b));
      expect(a.copyWith(hairline: other(a.hairline)), isNot(b));
      expect(a.copyWith(ink: other(a.ink)), isNot(b));
      expect(a.copyWith(muted: other(a.muted)), isNot(b));
      expect(a.copyWith(onBlock: other(a.onBlock)), isNot(b));
      expect(a.copyWith(habit: other(a.habit)), isNot(b));
      expect(a.copyWith(habitMid: other(a.habitMid)), isNot(b));
      expect(a.copyWith(habitLow: other(a.habitLow)), isNot(b));
      expect(a.copyWith(food: other(a.food)), isNot(b));
      expect(a.copyWith(money: other(a.money)), isNot(b));
      expect(a.copyWith(train: other(a.train)), isNot(b));
      expect(a.copyWith(alert: other(a.alert)), isNot(b));
      expect(a.copyWith(blockTrack: other(a.blockTrack)), isNot(b));
    });

    test('OrbitPalette == covers every field', () {
      final a = OrbitPalette.custom(
        ground: const Color(0xFF101010),
        surface: const Color(0xFF1C1C1C),
        ink: const Color(0xFFF0F0F0),
        habit: const Color(0xFFC4B5FD),
        food: const Color(0xFFFDE68A),
        money: const Color(0xFF86EFAC),
        train: const Color(0xFF93C5FD),
        alert: const Color(0xFFFCA5A5),
        from: 'blocks',
      );
      final b = OrbitPalette.fromJson(a.toJson())!;
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a.withRole('habit', const Color(0xFF000000)), isNot(b));
      expect(OrbitPalette.blocks, OrbitPalette.blocks);
      expect(OrbitPalette.nord, isNot(OrbitPalette.gruvbox));
    });

    test('an unchanged palette builds an equal ThemeData', () {
      // AnimatedTheme only animates when `data != oldData`; OrbitColors ==
      // keeps ThemeData equal for the same palette, so nothing schedules
      // frames when the palette has not changed.
      expect(
        buildOrbitTheme(OrbitPalette.blocks),
        buildOrbitTheme(OrbitPalette.blocks),
      );
      expect(
        buildOrbitTheme(OrbitPalette.blocks),
        isNot(buildOrbitTheme(OrbitPalette.nord)),
      );
    });
  });

  test('custom contrast check flags an unreadable text pick', () {
    final bad = OrbitPalette.custom(
      ground: const Color(0xFFF5F5F5),
      surface: const Color(0xFFFFFFFF),
      ink: const Color(0xFFF4F4F5),
      habit: const Color(0xFFC4B5FD),
      food: const Color(0xFFFDE68A),
      money: const Color(0xFF86EFAC),
      train: const Color(0xFF93C5FD),
      alert: const Color(0xFFFCA5A5),
    );
    expect(bad.passesContrast, isFalse);
    expect(bad.contrastFailures(), contains('ground'));
    expect(bad.contrastFailures(), contains('surface'));
  });
}
