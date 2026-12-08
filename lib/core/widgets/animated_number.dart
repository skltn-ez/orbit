import 'package:flutter/material.dart';

import '../motion/orbit_motion.dart';

/// A number that counts up — or down — to [value] instead of jumping.
///
/// * Animates **only when [value] changes**. A rebuild with the same value
///   (a scroll, an unrelated `setState`, a parent rebuilding every minute)
///   never restarts the tween, because `TweenAnimationBuilder` compares the
///   tween's `end`.
/// * [format] converts the tweened value to the displayed string, so callers
///   keep their own NPR lakh grouping, `%` or `kcal` suffix. The formatter is
///   always handed a `double`; round it when the value is a count.
/// * Reduce motion (or `MediaQuery(disableAnimations: true)` in tests) skips
///   the ticker completely and draws the final value immediately.
class AnimatedNumber extends StatelessWidget {
  const AnimatedNumber({
    required this.value,
    required this.format,
    this.style,
    this.textAlign,
    this.maxLines,
    this.duration = OrbitMotion.quick,
    super.key,
  });

  /// The value to count to. Paisa counts stay `int` here — only the display
  /// interpolates, every amount is still integer paisa in storage.
  final num value;

  /// Tweened value -> displayed text, e.g. `(v) => '${v.round()} of 8'`.
  final String Function(num value) format;

  /// Text style; callers pass the design token style they would have used.
  final TextStyle? style;

  final TextAlign? textAlign;

  /// `null` (default) keeps the text on one line like a normal [Text].
  final int? maxLines;

  /// Defaults to [OrbitMotion.quick].
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final effective = OrbitMotion.enabled(context) ? duration : Duration.zero;
    // No ticker at all under reduce motion: the first frame is final.
    if (effective == Duration.zero) return _text(value.toDouble());

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: value.toDouble()),
      duration: effective,
      curve: OrbitMotion.curve,
      builder: (context, animated, _) => _text(animated),
    );
  }

  Widget _text(num v) => Text(
    format(v),
    style: style,
    textAlign: textAlign,
    maxLines: maxLines,
  );
}
