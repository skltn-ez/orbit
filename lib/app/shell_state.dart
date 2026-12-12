import 'package:flutter/material.dart';

/// Index of the tab being drag-previewed in the nav bar, or null when the
/// committed tab is shown. Written by [OrbitShell]'s nav-bar callbacks and
/// read by the shell route's `navigatorContainerBuilder` so the body can
/// preview a branch without committing navigation.
final ValueNotifier<int?> orbitTabPreview = ValueNotifier<int?>(null);

/// Scroll-collapse driver for the nav pill: 0 = full pill with labels,
/// 1 = compact icon-only pill. Written by Today's scroll listener with
/// hysteresis (compact past 56px scrolling down, expand 12px back up or
/// under 24px), read by [OrbitNavBar] and the snackbar placement. Only
/// the Today tab drives it; the shell resets it when another tab is
/// committed. The Today header itself no longer uses this — it follows
/// the sliver's shrink offset directly.
final ValueNotifier<double> orbitCollapse = ValueNotifier<double>(0);
