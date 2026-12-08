import 'package:flutter/material.dart';

import '../theme/orbit_theme.dart';

/// Neutral `surface` card (`radius-md`, `space-4` padding) used for lists
/// and sections that are not colour-owned blocks.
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
  final double? borderRadius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final radius = context.orbitRadius;
    final space = context.orbitSpace;
    final effectiveRadius = BorderRadius.circular(borderRadius ?? radius.radiusMd);

    return Material(
      color: colors.surface,
      borderRadius: effectiveRadius,
      child: InkWell(
        onTap: onTap,
        borderRadius: effectiveRadius,
        child: Padding(
          padding: padding ?? EdgeInsets.all(space.space4),
          child: child,
        ),
      ),
    );
  }
}
