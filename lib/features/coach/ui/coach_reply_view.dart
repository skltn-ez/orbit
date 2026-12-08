import 'package:flutter/material.dart';

import '../domain/coach_card_tags.dart';
import 'coach_cards.dart';
import 'coach_markdown_view.dart';

/// One coach reply: prose through the tiny markdown renderer, cards through
/// [CoachCardTile]. A reply with no tags renders exactly as before.
class CoachReplyView extends StatelessWidget {
  const CoachReplyView({required this.text, required this.style, super.key});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final parts = parseCoachReply(text);

    if (parts.length == 1 && parts.first is CoachTextPart) {
      // The parsed text is the tag-free one; with no tags it is [text].
      return CoachMarkdownView(
        source: (parts.first as CoachTextPart).text,
        style: style,
      );
    }
    if (parts.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final part in parts)
          switch (part) {
            CoachTextPart(:final text) => CoachMarkdownView(
              source: text,
              style: style,
            ),
            CoachCardPart(:final card) => CoachCardTile(card: card),
          },
      ],
    );
  }
}
