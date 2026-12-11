import 'package:flutter/material.dart';

import '../motion/orbit_motion.dart';
import '../theme/orbit_theme.dart';

/// A thin progress bar that slides to its new value.
///
/// Orbit used to hand-roll this five times (Today, Fuel, Wallet budgets, the
/// Block card and the Coach cards) with slightly different radii, heights and
/// colours. This is the one bar: it keeps the design's 6 px thickness and its
/// rounding comes from the radius token, so every bar on every screen matches.
///
/// * Slides (250 ms, `Curves.easeOut`) when [value] changes, and is static on
///   a plain rebuild.
/// * Reduce motion / disabled animations snap straight to [value].
class AnimatedProgressBar extends StatelessWidget {
  const AnimatedProgressBar({
    required this.value,
    required this.color,
    required this.trackColor,
    this.borderRadius,
    super.key,
  });

  /// Progress in `0..1`; values outside the range are clamped.
  final double value;

  /// Fill colour (the area colour, `on-block` on a colour block, `alert` when
  /// something is over its limit).
  final Color color;

  /// Track colour behind the fill (`hairline` on a card, `block-track` on a
  /// colour block, `ground` inside a card).
  final Color trackColor;

  /// Defaults to the `radius-round` token — a pill end on a 6 px bar.
  final double? borderRadius;

  /// The design's bar thickness.
  static const double thickness = 6;

  @override
  Widget build(BuildContext context) {
    final radius = borderRadius ?? context.orbitRadius.radiusRound;
    final target = value.clamp(0.0, 1.0).toDouble();
    final duration = OrbitMotion.of(context);

    final bar = duration == Duration.zero
        ? _bar(context, target)
        : TweenAnimationBuilder<double>(
            tween: Tween<double>(end: target),
            duration: duration,
            curve: OrbitMotion.curve,
            builder: (context, animated, _) => _bar(context, animated),
          );

    return ClipRSuperellipse(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(height: thickness, width: double.infinity, child: bar),
    );
  }

  Widget _bar(BuildContext context, double fraction) {
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: trackColor),
        Align(
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: fraction,
            heightFactor: 1,
            child: ColoredBox(color: color),
          ),
        ),
      ],
    );
  }
}
