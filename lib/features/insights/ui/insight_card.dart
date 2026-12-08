import 'package:flutter/material.dart';

import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/block.dart';

/// One Insights card: a Blocks colour card in its area colour that opens the
/// tab owning the data.
///
/// The [Block] inside needs a bounded height (it ends with a `Spacer`), so
/// the card fixes its own from the spacing token instead of hard-coding a
/// pixel size in a feature.
class InsightCard extends StatelessWidget {
  const InsightCard({
    required this.color,
    required this.label,
    required this.icon,
    required this.number,
    required this.caption,
    required this.onTap,
    this.numberValue,
    this.numberFormat,
    this.progress,
    this.compact = false,
    super.key,
  });

  /// The area colour (passed in by the screen, never looked up here).
  final Color color;
  final String label;
  final IconData icon;

  /// Static text, used as the "nothing yet" (`—`) fallback.
  final String number;

  /// Live value: when set the big number counts to it instead of jumping.
  final num? numberValue;

  /// Tweened value -> text for [numberValue].
  final String Function(num value)? numberFormat;

  final String caption;
  final double? progress;

  /// One spacing step shorter — the Coach chat shows the same card inline.
  final bool compact;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final space = context.orbitSpace;

    return Semantics(
      button: true,
      label: '$label insights',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: space.space6 * (compact ? 6 : 7),
          child: Block(
            color: color,
            label: label,
            icon: icon,
            number: number,
            numberValue: numberValue,
            numberFormat: numberFormat,
            caption: caption,
            progress: progress,
          ),
        ),
      ),
    );
  }
}
