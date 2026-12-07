import 'package:flutter/material.dart';

/// Index of the tab being drag-previewed in the nav bar, or null when the
/// committed tab is shown. Written by [OrbitShell]'s nav-bar callbacks and
/// read by the shell route's `navigatorContainerBuilder` so the body can
/// preview a branch without committing navigation.
final ValueNotifier<int?> orbitTabPreview = ValueNotifier<int?>(null);
