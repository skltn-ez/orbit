import 'package:flutter/material.dart';

/// Orbit motion tokens — the single source of every duration, curve and
/// travel distance used by the app.
///
/// The Blocks design asks for calm motion (`DESIGN-SYSTEM.md`): 200–250 ms on
/// a decelerating `Curves.easeOut`, nothing bounces, nothing overshoots.
/// Reduce motion — Android "Remove animations", iOS Reduce Motion, or a
/// `MediaQuery` with `disableAnimations: true` (the default in widget tests)
/// — turns every duration into [Duration.zero] so the final state is drawn on
/// the first frame with no ticker running.
abstract final class OrbitMotion {
  /// Small feedback: count-ups, the habit-tile tick.
  static const Duration quick = Duration(milliseconds: 200);

  /// Structural motion: bars, row entrances, pushed-route transitions.
  static const Duration normal = Duration(milliseconds: 250);

  /// Press feedback on a tappable surface (scale + fill change).
  static const Duration press = Duration(milliseconds: 120);

  /// The only curve Orbit uses. Decelerating, never overshoots.
  static const Curve curve = Curves.easeOut;

  /// How far (logical px) a newly mounted list row travels up while fading in.
  static const double slide = 8;

  /// Peak of the habit-tile tick: 1.0 -> 1.12 -> 1.0.
  static const double popScale = 1.12;

  /// Whether motion should run at all for [context].
  ///
  /// Honours the platform reduce-motion setting through [MediaQuery], so the
  /// same code path serves production and tests.
  static bool enabled(BuildContext context) =>
      !MediaQuery.disableAnimationsOf(context);

  /// [base] when motion runs, [Duration.zero] when it is disabled.
  ///
  /// Use this instead of checking the MediaQuery by hand: every animated
  /// Orbit widget funnels its duration through here.
  static Duration of(BuildContext context, [Duration base = normal]) =>
      enabled(context) ? base : Duration.zero;
}
