import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:orbit/core/theme/orbit_theme.dart';
import 'package:orbit/core/widgets/orbit_glyph.dart';

void main() {
  group('isEmojiGlyph', () {
    test('accepts common single emoji', () {
      for (final value in [
        '🏃',
        '📚',
        '🍎',
        '💸',
        '🏠',
        '❤️',
        '☀',
        '✅',
        '💪',
        '🧠',
      ]) {
        expect(isEmojiGlyph(value), isTrue, reason: value);
      }
    });

    test('accepts skin tones, ZWJ sequences and flags', () {
      for (final value in [
        '👍🏽',
        '👩‍💻',
        '👨‍👩‍👧‍👦',
        '🏳️‍🌈',
        '🇳🇵',
        '🇺🇸',
      ]) {
        expect(isEmojiGlyph(value), isTrue, reason: value);
      }
    });

    test('accepts keycap sequences', () {
      expect(isEmojiGlyph('1️⃣'), isTrue);
      expect(isEmojiGlyph('#️⃣'), isTrue);
    });

    test('rejects letters, digits, whitespace and junk', () {
      for (final value in [
        '',
        'a',
        'run',
        '1',
        '12',
        'book-open',
        ' ',
        ' 🏃',
        '🏃 ',
        '🏃🏃',
        '🏻',
        'ab🏃',
        '\n',
      ]) {
        expect(isEmojiGlyph(value), isFalse, reason: '"$value"');
      }
    });

    test('rejects long strings and lone regional indicators', () {
      expect(isEmojiGlyph('🏃' * 9), isFalse);
      expect(isEmojiGlyph('🇳'), isFalse);
    });
  });

  group('lucideGlyphFor', () {
    test('resolves habit and wallet names', () {
      expect(lucideGlyphFor('dumbbell'), LucideIcons.dumbbell);
      expect(lucideGlyphFor('utensils'), LucideIcons.utensils);
      expect(lucideGlyphFor('piggy-bank'), LucideIcons.piggyBank);
    });

    test('returns null for emoji, junk and null', () {
      expect(lucideGlyphFor('🏃'), isNull);
      expect(lucideGlyphFor('not-an-icon'), isNull);
      expect(lucideGlyphFor(null), isNull);
    });
  });

  group('OrbitGlyph', () {
    Future<void> pump(WidgetTester tester, Widget child) {
      return tester.pumpWidget(
        MaterialApp(
          theme: buildOrbitTheme(),
          home: Scaffold(body: Center(child: child)),
        ),
      );
    }

    testWidgets('renders a known Lucide icon', (tester) async {
      await pump(
        tester,
        const OrbitGlyph(icon: 'dumbbell', fallback: LucideIcons.repeat),
      );
      final icon = tester.widget<Icon>(find.byType(Icon));
      expect(icon.icon, LucideIcons.dumbbell);
      expect(find.byType(Text), findsNothing);
    });

    testWidgets('renders an emoji as text with a semantics label', (
      tester,
    ) async {
      await pump(
        tester,
        const OrbitGlyph(icon: '🏃', fallback: LucideIcons.repeat),
      );
      expect(find.byType(Icon), findsNothing);
      expect(find.text('🏃'), findsOneWidget);
      expect(find.bySemanticsLabel('Emoji 🏃'), findsOneWidget);
    });

    testWidgets('renders the fallback for junk and null', (tester) async {
      for (final icon in ['not-an-icon', null]) {
        await pump(
          tester,
          OrbitGlyph(icon: icon, fallback: LucideIcons.repeat),
        );
        final glyph = tester.widget<Icon>(find.byType(Icon));
        expect(glyph.icon, LucideIcons.repeat, reason: '$icon');
      }
    });
  });
}
