import 'package:flutter/material.dart';

import '../theme/orbit_theme.dart';

/// Orbit "Blocks" colour card: a coloured block (`radius-lg`) with a label
/// row on top, a big number at the bottom and an optional caption.
///
/// All text and icons on a block are always `on-block`. Area colour is
/// passed in by the caller — never duplicated inside features.
class Block extends StatelessWidget {
  const Block({
    required this.color,
    required this.number,
    this.label,
    this.icon,
    this.caption,
    this.progress,
    super.key,
  });

  /// The owner/area colour of this block.
  final Color color;

  /// Noun label above the number (e.g. "Calories left").
  final String? label;

  /// Optional Lucide-style stroke icon shown next to the label.
  final IconData? icon;

  /// The hero number — digits, already formatted (NPR grouping etc.).
  final String number;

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

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(space.space4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius.radiusLg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (label != null)
            Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 18, color: colors.onBlock),
                  SizedBox(width: space.space1),
                ],
                Expanded(
                  child: Text(
                    label!,
                    style: text.label.copyWith(color: colors.onBlock),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          const Spacer(),
          Text(
            number,
            style: text.blockNumber.copyWith(color: colors.onBlock),
          ),
          if (caption != null) ...[
            SizedBox(height: space.space1),
            Text(
              caption!,
              style: text.caption.copyWith(color: colors.onBlock),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (progress != null) ...[
            SizedBox(height: space.space3),
            ClipRRect(
              borderRadius: BorderRadius.circular(radius.radiusSm),
              child: LinearProgressIndicator(
                value: progress!.clamp(0.0, 1.0),
                minHeight: 6,
                backgroundColor: colors.blockTrack,
                valueColor: AlwaysStoppedAnimation<Color>(colors.onBlock),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
