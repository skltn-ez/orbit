import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:orbit/core/data/emoji_set.dart';
import 'package:orbit/core/theme/orbit_theme.dart';
import 'package:orbit/core/widgets/emoji_icon_picker.dart';
import 'package:orbit/core/widgets/orbit_glyph.dart';

void main() {
  test('the bundled set contains only single emoji glyphs', () {
    expect(allEmoji.length, greaterThanOrEqualTo(100));
    for (final emoji in allEmoji) {
      expect(isEmojiGlyph(emoji), isTrue, reason: emoji);
    }
    expect(
      emojiGroups.map((g) => g.label),
      containsAll([
        'Activity',
        'Food',
        'Money',
        'Study',
        'Health',
        'Home',
        'Travel',
        'Symbols',
      ]),
    );
  });

  Future<String?> pumpPicker(
    WidgetTester tester, {
    String? selected,
    bool allowNone = false,
  }) async {
    String? picked;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildOrbitTheme(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: EmojiIconPicker(
              selected: selected,
              allowNone: allowNone,
              onSelected: (value) => picked = value,
              onNone: () => picked = '',
              iconBuilder: (context, current) => Icon(
                LucideIcons.moon,
                key: const Key('picker-icon-tile'),
              ),
            ),
          ),
        ),
      ),
    );
    return picked;
  }

  testWidgets('Icons tab is first and shows the caller grid', (tester) async {
    await pumpPicker(tester);
    expect(find.byKey(const Key('picker-icon-tile')), findsOneWidget);
    expect(find.byKey(const Key('glyph-emoji-🏃')), findsNothing);
  });

  testWidgets('Emoji tab selects an emoji', (tester) async {
    String? picked;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildOrbitTheme(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: EmojiIconPicker(
              selected: null,
              onSelected: (value) => picked = value,
              iconBuilder: (context, current) => const SizedBox(),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('glyph-tab-emoji')));
    await tester.pump();

    final tile = find.byKey(const Key('glyph-emoji-🏃'));
    await tester.ensureVisible(tile);
    await tester.pumpAndSettle();
    expect(
      find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == 'Emoji 🏃',
      ),
      findsOneWidget,
    );
    await tester.tap(tile);
    expect(picked, '🏃');
  });

  testWidgets('typed input accepts one emoji and rejects junk', (
    tester,
  ) async {
    String? picked;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildOrbitTheme(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: EmojiIconPicker(
              selected: null,
              onSelected: (value) => picked = value,
              iconBuilder: (context, current) => const SizedBox(),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('glyph-tab-emoji')));
    await tester.pump();

    final field = find.byKey(const Key('glyph-type-emoji'));
    await tester.enterText(field, 'abc');
    await tester.pump();
    expect(picked, isNull);
    expect(find.text('One emoji only'), findsOneWidget);

    await tester.enterText(field, '🍎');
    await tester.pump();
    expect(picked, '🍎');
    expect(find.text('One emoji only'), findsNothing);
  });

  testWidgets('allowNone renders a None chip', (tester) async {
    String? picked;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildOrbitTheme(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: EmojiIconPicker(
              selected: null,
              allowNone: true,
              onSelected: (value) => picked = value,
              onNone: () => picked = '',
              iconBuilder: (context, current) => const SizedBox(),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('glyph-tab-emoji')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('glyph-none')));
    expect(picked, '');
  });
}
