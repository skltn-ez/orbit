import 'package:flutter/material.dart';

import '../theme/orbit_theme.dart';
import 'animated_number.dart';
import 'animated_progress_bar.dart';

/// Orbit "Blocks" colour card: a coloured block (`radius-lg`) with a label
/// row on top, a big number at the bottom and an optional caption.
///
/// All text and icons on a block are always `on-block` (Mono: `ink` on a
/// flat surface, `onAccent` on alert). Area colour is passed in by the
/// caller — never duplicated inside features.
class Block extends StatelessWidget {
  const Block({
    required this.color,
    this.number,
    this.numberValue,
    this.numberFormat,
    this.label,
    this.icon,
    this.caption,
    this.progress,
    super.key,
  }) : assert(
         number != null || numberValue != null,
         'Block needs a number or a numberValue',
       );

  /// The owner/area colour of this block.
  final Color color;

  /// Noun label above the number (e.g. "Calories left").
  final String? label;

  /// Optional Lucide-style stroke icon shown next to the label.
  final IconData? icon;

  /// The hero number — digits, already formatted (NPR grouping etc.).
  /// Ignored when [numberValue] is set.
  final String? number;

  /// A live number: counts to its new value instead of jumping.
  final num? numberValue;

  /// Tweened value -> text for [numberValue] (e.g. `(v) => '${v.round()}%'`).
  final String Function(num value)? numberFormat;

  /// One-line explanation under the number.
  final String? caption;

  /// Optional progress in `0..1`; track `block-track`, fill `on-block`.
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final value = numberValue;
    // Mono paints area blocks as flat surface cards with ink text; other
    // themes keep the area colour and onBlock.
    final on = colors.onBlockFill(color);

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(space.space4),
      decoration: ShapeDecoration(
        color: colors.blockFill(color),
        shape: orbitShape(radius.radiusLg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (label != null)
            Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 18, color: on),
                  SizedBox(width: space.space1),
                ],
                Expanded(
                  child: Text(
                    label!,
                    style: text.label.copyWith(color: on),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          const Spacer(),
          if (value != null)
            AnimatedNumber(
              value: value,
              format: numberFormat ?? (v) => '${v.round()}',
              style: text.blockNumber.copyWith(color: on),
            )
          else
            Text(number!, style: text.blockNumber.copyWith(color: on)),
          if (caption != null) ...[
            SizedBox(height: space.space1),
            Text(
              caption!,
              style: text.caption.copyWith(color: on),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (progress != null) ...[
            SizedBox(height: space.space3),
            AnimatedProgressBar(
              value: progress!,
              color: on,
              // on at 18% == blockTrack for coloured blocks; stays visible
              // on Mono's flat surface blocks too.
              trackColor: on.withValues(alpha: 0.18),
              borderRadius: radius.radiusSm,
            ),
          ],
        ],
      ),
    );
  }
}
