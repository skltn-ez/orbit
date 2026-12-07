import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/theme/orbit_colors.dart';
import 'package:orbit/core/theme/orbit_radius.dart';
import 'package:orbit/core/theme/orbit_space.dart';
import 'package:orbit/core/theme/orbit_text.dart';

/// Every token in `docs/design/tokens.json` (the design source of truth)
/// must exist in the Dart theme extensions.
void main() {
  final tokens =
      jsonDecode(File('docs/design/tokens.json').readAsStringSync())
          as Map<String, dynamic>;

  Color parseColor(String value) {
    if (value.startsWith('#')) {
      return Color(int.parse('FF${value.substring(1)}', radix: 16));
    }
    final match = RegExp(r'rgba?\(([^)]+)\)').firstMatch(value);
    expect(match, isNotNull, reason: 'Unparseable colour token: $value');
    final parts = match!
        .group(1)!
        .split(',')
        .map((e) => double.parse(e.trim()))
        .toList();
    return Color.fromRGBO(
      parts[0].round(),
      parts[1].round(),
      parts[2].round(),
      parts.length > 3 ? parts[3] : 1.0,
    );
  }

  double px(String value) =>
      double.parse(value.replaceAll('px', '').trim());

  group('colour tokens', () {
    final colorTokens =
        (tokens['color'] as Map<String, dynamic>)['tokens'] as List;

    test('every colour token exists in OrbitColors.tokenValues', () {
      for (final raw in colorTokens) {
        final token = raw as Map<String, dynamic>;
        final name = token['name'] as String;
        final dart = OrbitColors.tokenValues[name];
        expect(dart, isNotNull, reason: 'Missing colour token: $name');
        expect(
          dart!.toARGB32(),
          parseColor(token['value'] as String).toARGB32(),
          reason: 'Mismatched colour token: $name',
        );
      }
    });

    test('OrbitColors.dark exposes the same values', () {
      final dark = OrbitColors.dark;
      expect(dark.ground, OrbitColors.tokenValues['ground']);
      expect(dark.surfaceNav, OrbitColors.tokenValues['surface-nav']);
      expect(dark.onBlock, OrbitColors.tokenValues['on-block']);
    });
  });

  group('spacing tokens', () {
    final spacingTokens =
        (tokens['spacing'] as Map<String, dynamic>)['tokens'] as List;

    test('every spacing token exists in OrbitSpace.tokenValues', () {
      for (final raw in spacingTokens) {
        final token = raw as Map<String, dynamic>;
        final name = token['name'] as String;
        expect(
          OrbitSpace.tokenValues,
          containsPair(name, px(token['value'] as String)),
          reason: 'Missing or mismatched spacing token: $name',
        );
      }
    });
  });

  group('radius tokens', () {
    final radiusTokens =
        (tokens['radius'] as Map<String, dynamic>)['tokens'] as List;

    test('every radius token exists in OrbitRadius.tokenValues', () {
      for (final raw in radiusTokens) {
        final token = raw as Map<String, dynamic>;
        final name = token['name'] as String;
        expect(
          OrbitRadius.tokenValues,
          containsPair(name, px(token['value'] as String)),
          reason: 'Missing or mismatched radius token: $name',
        );
      }
    });
  });

  group('type tokens', () {
    final groups = (tokens['type'] as Map<String, dynamic>)['groups'] as List;

    test('every type style exists in OrbitText.tokenValues', () {
      for (final rawGroup in groups) {
        final group = rawGroup as Map<String, dynamic>;
        for (final rawStyle in group['styles'] as List) {
          final style = rawStyle as Map<String, dynamic>;
          final name = style['name'] as String;
          final dart = OrbitText.tokenValues[name];
          expect(dart, isNotNull, reason: 'Missing type style: $name');
          expect(
            dart!.fontSize,
            px(style['fontSize'] as String),
            reason: '$name fontSize',
          );
          expect(
            dart.fontWeight!.value,
            style['fontWeight'] as int,
            reason: '$name fontWeight',
          );
          expect(
            dart.height,
            closeTo(
              px(style['lineHeight'] as String) /
                  px(style['fontSize'] as String),
              0.001,
            ),
            reason: '$name lineHeight',
          );
          final tracking = style['letterSpacing'];
          expect(
            dart.letterSpacing ?? 0,
            tracking == null ? 0 : px(tracking as String),
            reason: '$name letterSpacing',
          );
          expect(dart.fontFamily, OrbitText.fontFamily);
        }
      }
    });
  });
}
