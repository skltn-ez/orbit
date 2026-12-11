import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../theme/orbit_theme.dart';

/// Orbit's single primary action: a 58px rounded square (`fab` radius
/// squircle) in the current area's colour with an `on-block` plus icon.
/// Icon-only, so it always carries an accessibility label.
///
/// Position it above the nav bar: 20px from the right edge.
class AddFab extends StatelessWidget {
  const AddFab({
    required this.color,
    required this.label,
    this.onPressed,
    super.key,
  });

  /// The owner/area colour of this screen.
  final Color color;

  /// Accessibility label describing the action (e.g. "Log food").
  final String label;

  final VoidCallback? onPressed;

  static const double size = 58;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final radius = context.orbitRadius;

    final shape = orbitShape(radius.fab);

    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: color,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          customBorder: shape,
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(
              LucideIcons.plus,
              size: 26,
              color: onPressed == null ? colors.onBlock.withValues(alpha: 0.5) : colors.onBlock,
            ),
          ),
        ),
      ),
    );
  }
}
