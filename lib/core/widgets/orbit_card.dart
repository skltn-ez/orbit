import 'package:flutter/material.dart';

import '../theme/orbit_theme.dart';

/// Neutral `surface` card (`radius-md`, `space-4` padding) used for lists
/// and sections that are not colour-owned blocks.
class OrbitCard extends StatelessWidget {
  const OrbitCard({
    required this.child,
    this.padding,
    this.onTap,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final radius = context.orbitRadius;
    final space = context.orbitSpace;

    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(radius.radiusMd),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius.radiusMd),
        child: Padding(
          padding: padding ?? EdgeInsets.all(space.space4),
          child: child,
        ),
      ),
    );
  }
}
