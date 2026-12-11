import 'package:flutter/material.dart';

import '../theme/orbit_theme.dart';

/// Neutral `surface` card (`card` radius squircle, `space-4` padding, no
/// border) used for lists and sections that are not colour-owned blocks.
class OrbitCard extends StatelessWidget {
  const OrbitCard({
    required this.child,
    this.padding,
    this.borderRadius,
    this.onTap,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;

  /// Overrides the default `card` radius (callers still on the old radius
  /// tokens pass them here until they are restyled).
  final double? borderRadius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final radius = context.orbitRadius;
    final space = context.orbitSpace;
    final shape = orbitShape(borderRadius ?? radius.card);

    return Material(
      color: colors.surface,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        customBorder: shape,
        child: Padding(
          padding: padding ?? EdgeInsets.all(space.space4),
          child: child,
        ),
      ),
    );
  }
}
