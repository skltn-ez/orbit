import 'package:flutter/material.dart';

import '../theme/orbit_theme.dart';

/// A 48dp round header button (`surface` fill, `ink` icon) used by the
/// sticky Today header. Icon-only, so it always carries an accessibility
/// label. Notes and Focus buttons slot in next to it in a later phase.
class OrbitHeaderButton extends StatelessWidget {
  const OrbitHeaderButton({
    required this.icon,
    required this.label,
    required this.onTap,
    double? size,
    super.key,
  }) : diameter = size ?? OrbitHeaderButton.size;

  /// Stroke icon shown inside the button.
  final IconData icon;

  /// Accessibility label describing the action (e.g. "Settings").
  final String label;

  final VoidCallback onTap;

  /// Button diameter — the minimum touch target at rest; the Today header
  /// shrinks it to 44 while collapsed.
  final double diameter;

  /// Resting button diameter — the minimum touch target.
  static const double size = 48;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;

    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: colors.surface,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: diameter,
            height: diameter,
            child: Icon(icon, size: 22, color: colors.ink),
          ),
        ),
      ),
    );
  }
}
