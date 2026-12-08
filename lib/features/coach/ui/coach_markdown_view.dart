import 'package:flutter/material.dart';

import '../../../core/theme/orbit_theme.dart';
import '../domain/coach_markdown.dart';

/// Draws a coach reply: plain paragraphs, `- ` bullet rows, and `**bold**`
/// runs. Everything else markdown-ish is stripped by [parseCoachMarkdown],
/// so no raw `*` or `#` ever reaches the screen.
class CoachMarkdownView extends StatelessWidget {
  const CoachMarkdownView({super.key, required this.source, required this.style});

  final String source;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final space = context.orbitSpace;
    final blocks = parseCoachMarkdown(source);

    // Nothing parseable (an empty reply) — show the raw text rather than a
    // silently empty bubble.
    if (blocks.isEmpty) {
      return Text(source, style: style);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < blocks.length; i++) ...[
          if (i > 0) SizedBox(height: space.space1),
          _Block(block: blocks[i], style: style),
        ],
      ],
    );
  }
}

class _Block extends StatelessWidget {
  const _Block({required this.block, required this.style});

  final CoachBlock block;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final space = context.orbitSpace;
    final spans = <TextSpan>[
      for (final span in block.spans)
        TextSpan(
          text: span.text,
          style: span.bold
              ? const TextStyle(fontWeight: FontWeight.w700)
              : null,
        ),
    ];

    if (!block.bullet) {
      return Text.rich(TextSpan(children: spans), style: style);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('•', style: style),
        SizedBox(width: space.space1),
        Expanded(child: Text.rich(TextSpan(children: spans), style: style)),
      ],
    );
  }
}
