import 'package:flutter/material.dart';

import '../theme/orbit_theme.dart';

/// One entry in a [SegmentedSelector].
class OrbitSegment {
  const OrbitSegment({required this.label, this.icon});

  final String label;
  final IconData? icon;
}

/// Orbit segmented control: `surface` track with a 5px inset; the selected
/// pill takes the area's colour with `on-block` text, the rest stay `muted`.
///
/// [position] is an optional continuous index (e.g. a [PageController]'s
/// `page`) so the pill can follow a swipe; when null the pill sits on
/// [selectedIndex].
class SegmentedSelector extends StatelessWidget {
  const SegmentedSelector({
    required this.segments,
    required this.selectedIndex,
    required this.accentColor,
    this.onSelected,
    this.position,
    super.key,
  });

  final List<OrbitSegment> segments;
  final int selectedIndex;

  /// The owner/area colour of the pill (passed in, not duplicated).
  final Color accentColor;

  /// Continuous pill position in segment units; defaults to [selectedIndex].
  final double? position;

  final ValueChanged<int>? onSelected;

  static const double _inset = 5;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final radius = context.orbitRadius;

    return LayoutBuilder(
      builder: (context, constraints) {
        final count = segments.length;
        final segmentWidth =
            (constraints.maxWidth - _inset * 2) / count;
        final pos = (position ?? selectedIndex.toDouble())
            .clamp(0.0, (count - 1).toDouble());

        return Container(
          height: 44,
          padding: const EdgeInsets.all(_inset),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(radius.radiusMd),
          ),
          child: Stack(
            children: [
              AnimatedPositioned(
                duration: _motionDuration(context),
                curve: Curves.easeOut,
                left: pos * segmentWidth,
                top: 0,
                bottom: 0,
                width: segmentWidth,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: accentColor,
                    borderRadius: BorderRadius.circular(radius.radiusMd - 5),
                  ),
                ),
              ),
              Row(
                children: [
                  for (var i = 0; i < count; i++)
                    Expanded(
                      child: _SegmentLabel(
                        segment: segments[i],
                        active: i == pos.round(),
                        onTap: onSelected == null ? null : () => onSelected!(i),
                      ),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  static Duration _motionDuration(BuildContext context) {
    return MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 220);
  }
}

class _SegmentLabel extends StatelessWidget {
  const _SegmentLabel({
    required this.segment,
    required this.active,
    this.onTap,
  });

  final OrbitSegment segment;
  final bool active;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    // Selected label sits on the accent pill, so it uses on-block.
    final color = active ? colors.onBlock : colors.muted;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (segment.icon != null) ...[
              Icon(segment.icon, size: 16, color: color),
              SizedBox(width: space.space1),
            ],
            Flexible(
              child: Text(
                segment.label,
                style: text.label.copyWith(color: color),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
