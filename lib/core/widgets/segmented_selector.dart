import 'package:flutter/material.dart';

import '../theme/orbit_theme.dart';

/// One entry in a [SegmentedSelector].
class OrbitSegment {
  const OrbitSegment({required this.label, this.icon});

  final String label;
  final IconData? icon;
}

/// Orbit segmented control: `surface2` track (`seg-track` squircle) with a
/// 5px inset; the selected pill takes the accent colour with `on-block`
/// text, the rest stay `muted`.
///
/// The painted track stays 44px tall, but the widget is 48px so every
/// segment's tap target meets the 48dp minimum — the extra 4px is invisible
/// hit area above and below the track. Each segment's label lives inside
/// its own gesture cell, so the text itself stays hit-testable.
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

  /// Painted track height.
  static const double _trackHeight = 44;

  /// Widget height — the 48dp tap-target minimum.
  static const double _hitHeight = 48;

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

        return SizedBox(
          height: _hitHeight,
          child: Stack(
            children: [
              // Visual track, centered in the 48px hit area.
              Positioned(
                top: (_hitHeight - _trackHeight) / 2,
                bottom: (_hitHeight - _trackHeight) / 2,
                left: 0,
                right: 0,
                child: Container(
                  padding: const EdgeInsets.all(_inset),
                  decoration: ShapeDecoration(
                    color: colors.surface2,
                    shape: orbitShape(radius.segTrack),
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
                          decoration: ShapeDecoration(
                            color: accentColor,
                            shape: orbitShape(radius.segment),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // Labels + tap targets: one 48dp-tall cell per segment,
              // aligned with the track's 5px inset. The pill slides behind.
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: _inset),
                  child: Row(
                    children: [
                      for (var i = 0; i < count; i++)
                        Expanded(
                          child: GestureDetector(
                            key: Key('segment-target-$i'),
                            behavior: HitTestBehavior.opaque,
                            onTap: onSelected == null
                                ? null
                                : () => onSelected!(i),
                            child: Center(
                              child: _SegmentLabel(
                                segment: segments[i],
                                active: i == pos.round(),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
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
  const _SegmentLabel({required this.segment, required this.active});

  final OrbitSegment segment;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    // Selected label sits on the accent pill, so it uses on-block.
    final color = active ? colors.onBlock : colors.muted;

    return Row(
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
    );
  }
}
