import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/theme/orbit_theme.dart';
import '../core/widgets/nav_bar.dart';
import 'shell_state.dart';

/// Shell for the five main tabs: full-bleed tab body with the floating
/// [OrbitNavBar] overlaid 16px from the sides and bottom.
///
/// While the nav bar is dragged, [orbitTabPreview] holds the highlighted
/// slot so the branch container can show that tab live; the real
/// `goBranch` navigation only happens on release (or tap).
class OrbitShell extends StatelessWidget {
  const OrbitShell({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  static const double _navInset = 16;

  /// Container for the branch navigators. Uses the drag-preview index when
  /// one is active so the body previews the tab under the finger.
  static Widget branchContainer(
    BuildContext context,
    StatefulNavigationShell shell,
    List<Widget> children,
  ) {
    return ValueListenableBuilder<int?>(
      valueListenable: orbitTabPreview,
      builder: (context, preview, _) {
        return IndexedStack(
          index: preview ?? shell.currentIndex,
          children: children,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    // Hide the floating nav bar while the keyboard is open: with
    // resizeToAvoidBottomInset the body shrinks, and without this guard
    // the bar would ride up and sit on top of the keyboard.
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Scaffold(
      backgroundColor: context.orbitColors.ground,
      body: Stack(
        children: [
          Positioned.fill(child: navigationShell),
          if (!keyboardOpen)
            Positioned(
              left: _navInset,
              right: _navInset,
              bottom: _navInset,
              child: OrbitNavBar(
                // Always the committed index — the nav bar tracks the
                // drag-preview slot internally and reports it via callbacks.
                currentIndex: navigationShell.currentIndex,
                collapse: orbitCollapse,
                onSelected: (i) => _commitTab(navigationShell, i),
                onPreviewChanged: (i) => orbitTabPreview.value = i,
                onPreviewEnded: (i) {
                  orbitTabPreview.value = null;
                  if (i != null && i != navigationShell.currentIndex) {
                    _commitTab(navigationShell, i);
                  }
                },
              ),
            ),
        ],
      ),
    );
  }

  /// Commits a tab switch: resets the scroll-collapse driver (restoring it
  /// when Today is still scrolled past the threshold) and navigates.
  static void _commitTab(StatefulNavigationShell shell, int index) {
    orbitCollapse.value =
        index == OrbitTab.today.index &&
            orbitTodayScrollOffset.value > orbitCollapseThreshold
        ? 1
        : 0;
    shell.goBranch(index, initialLocation: index == shell.currentIndex);
  }
}
