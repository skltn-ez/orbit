import 'package:flutter/material.dart';

import '../theme/orbit_theme.dart';

/// Shared bottom-sheet helper for the whole app.
///
/// `useRootNavigator: true` puts the sheet on the ROOT navigator so it
/// renders ABOVE the shell's floating [OrbitNavBar] (sheets opened on a
/// branch navigator would slide in underneath it — the nav bar covered
/// the Save button). `isScrollControlled: true` lets the sheet grow with
/// its content; callers must pad the bottom by
/// `MediaQuery.viewInsets.bottom` so Save stays above the keyboard.
Future<T?> showOrbitSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) {
  return showModalBottomSheet<T>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: context.orbitColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: builder,
  );
}
