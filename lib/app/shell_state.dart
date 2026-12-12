import 'package:flutter/material.dart';

/// Index of the tab being drag-previewed in the nav bar, or null when the
/// committed tab is shown. Written by [OrbitShell]'s nav-bar callbacks and
/// read by the shell route's `navigatorContainerBuilder` so the body can
/// preview a branch without committing navigation.
final ValueNotifier<int?> orbitTabPreview = ValueNotifier<int?>(null);

/// Scroll-collapse driver for the nav pill: 0 = full pill with labels,
/// 1 = compact icon-only pill. Written by [OrbitShell]'s scroll listener
/// with hysteresis (compact past 56px scrolling down, expand 12px back up
/// or under 24px) on every tab, read by [OrbitNavBar] and the snackbar
/// placement. The Today header itself does not use this — it follows the
/// sliver's shrink offset directly.
final ValueNotifier<double> orbitCollapse = ValueNotifier<double>(0);
