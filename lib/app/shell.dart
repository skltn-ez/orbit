import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/prefs/prefs_providers.dart';
import '../core/theme/orbit_theme.dart';
import '../core/widgets/nav_bar.dart';
import 'shell_state.dart';

/// Shell for the five main tabs: full-bleed tab body with the floating
/// [OrbitNavBar] overlaid 16px from the sides and bottom.
///
/// While the nav bar is dragged, [orbitTabPreview] holds the highlighted
/// slot so the branch container can show that tab live; the real
/// `goBranch` navigation only happens on release (or tap).
class OrbitShell extends ConsumerStatefulWidget {
  const OrbitShell({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  static const double _navInset = 16;

  @override
  ConsumerState<OrbitShell> createState() => _OrbitShellState();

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
}

class _OrbitShellState extends ConsumerState<OrbitShell> {
  /// Last reported scroll offset, for the nav pill's hysteresis.
  double _lastPixels = 0;

  /// Highest offset reached since the nav pill compacted; scrolling back
  /// up more than 12 px from it expands the pill again.
  double _peakPixels = 0;

  /// Drives [orbitCollapse] for the nav pill on every tab.
  ///
  /// Compact when the offset passes 56 px while scrolling down; expand
  /// when scrolling up more than 12 px from the peak, or back under 24 px.
  /// Only the outermost vertical list of the visible tab reports: the
  /// notification must be vertical and must not come from a scroller
  /// nested inside another vertical one. Horizontal strips (the Plan day
  /// strip) and lists inside them are ignored; the Plan day/week lists
  /// sit inside a horizontal PageView, so they still count as outermost.
  bool _onScrollNotification(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return false;
    final context = notification.context;
    if (context != null && _insideVerticalScrollable(context)) {
      return false;
    }
    final pixels = notification.metrics.pixels;
    final delta = pixels - _lastPixels;
    _lastPixels = pixels;
    final collapsed = orbitCollapse.value > 0.5;
    if (!collapsed) {
      if (pixels > 56 && delta > 0) {
        orbitCollapse.value = 1;
        _peakPixels = pixels;
      }
    } else {
      _peakPixels = math.max(_peakPixels, pixels);
      if (pixels < 24 || _peakPixels - pixels > 12) {
        orbitCollapse.value = 0;
      }
    }
    return false;
  }

  /// Whether [context] sits inside a second vertical [Scrollable] — used
  /// to keep nested vertical lists (inside the tab's main scroller) from
  /// driving the pill. [context] is the dispatching Scrollable's gesture
  /// detector, so the first Scrollable ancestor is the dispatcher itself
  /// and is skipped; horizontal ancestors such as the Plan PageView do
  /// not count either.
  static bool _insideVerticalScrollable(BuildContext context) {
    var skippedDispatcher = false;
    var found = false;
    context.visitAncestorElements((element) {
      final widget = element.widget;
      if (widget is! Scrollable) return true;
      if (!skippedDispatcher) {
        skippedDispatcher = true;
        return true;
      }
      if (widget.axisDirection == AxisDirection.down ||
          widget.axisDirection == AxisDirection.up) {
        found = true;
        return false;
      }
      return true;
    });
    return found;
  }

  void _resetCollapse() {
    orbitCollapse.value = 0;
    _lastPixels = 0;
    _peakPixels = 0;
  }

  @override
  void initState() {
    super.initState();
    // Fresh shell = fresh collapse state (the notifier is app-lifetime, so
    // a new app instance must not inherit a collapsed header).
    _resetCollapse();
  }

  @override
  Widget build(BuildContext context) {
    final navigationShell = widget.navigationShell;
    // Hide the floating nav bar while the keyboard is open: with
    // resizeToAvoidBottomInset the body shrinks, and without this guard
    // the bar would ride up and sit on top of the keyboard.
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    // `prefs.shrinkNav` off keeps the full pill; the Today header still
    // collapses — only the nav bar opts out of `orbitCollapse`.
    final prefs = ref.watch(prefsProvider).value;
    final shrinkNav = prefs?.shrinkNav ?? true;
    return Scaffold(
      backgroundColor: context.orbitColors.ground,
      body: Stack(
        children: [
          Positioned.fill(
            child: NotificationListener<ScrollNotification>(
              onNotification: _onScrollNotification,
              child: navigationShell,
            ),
          ),
          if (!keyboardOpen)
            Positioned(
              left: OrbitShell._navInset,
              right: OrbitShell._navInset,
              bottom: OrbitShell._navInset,
              child: OrbitNavBar(
                // Always the committed index — the nav bar tracks the
                // drag-preview slot internally and reports it via callbacks.
                currentIndex: navigationShell.currentIndex,
                collapse: shrinkNav ? orbitCollapse : null,
                hapticsEnabled: prefs?.haptics ?? true,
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

  /// Commits a tab switch: resets the scroll-collapse driver and navigates.
  void _commitTab(StatefulNavigationShell shell, int index) {
    _resetCollapse();
    shell.goBranch(index, initialLocation: index == shell.currentIndex);
  }
}
