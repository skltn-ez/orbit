import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/theme/orbit_theme.dart';
import '../core/widgets/nav_bar.dart';

/// Shell for the five main tabs: full-bleed tab body with the floating
/// [OrbitNavBar] overlaid 16px from the sides and bottom.
class OrbitShell extends StatelessWidget {
  const OrbitShell({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  static const double _navInset = 16;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.orbitColors.ground,
      body: Stack(
        children: [
          Positioned.fill(child: navigationShell),
          Positioned(
            left: _navInset,
            right: _navInset,
            bottom: _navInset,
            child: OrbitNavBar(
              currentIndex: navigationShell.currentIndex,
              onSelected: (i) => navigationShell.goBranch(
                i,
                initialLocation: i == navigationShell.currentIndex,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
