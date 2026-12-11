import 'package:flutter/material.dart';

/// Index of the tab being drag-previewed in the nav bar, or null when the
/// committed tab is shown. Written by [OrbitShell]'s nav-bar callbacks and
/// read by the shell route's `navigatorContainerBuilder` so the body can
/// preview a branch without committing navigation.
final ValueNotifier<int?> orbitTabPreview = ValueNotifier<int?>(null);

/// Scroll-collapse driver for the Today header and the nav pill: 0 = at
/// rest, 1 = collapsed. Written by Today's scroll listener, read by the
/// Today header and [OrbitNavBar]. Only the Today tab drives it; the shell
/// resets it when another tab is committed (and restores it when Today is
/// scrolled far enough to still be collapsed).
final ValueNotifier<double> orbitCollapse = ValueNotifier<double>(0);

/// Today's current scroll offset in pixels. Mirrored so the shell can
/// restore [orbitCollapse] when the user returns to the Today tab without
/// needing a new scroll event.
final ValueNotifier<double> orbitTodayScrollOffset = ValueNotifier<double>(0);

/// Scroll distance past which Today collapses its header and the nav pill.
const double orbitCollapseThreshold = 40;
