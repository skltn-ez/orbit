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
///
/// Sheets draw on the `sheet` colour with a `sheet-top` squircle and a 1px
/// `sheet-edge` line across the top.
Future<T?> showOrbitSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) {
  final colors = context.orbitColors;
  final sheetTop = context.orbitRadius.sheetTop;
  return showModalBottomSheet<T>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: colors.sheet,
    shape: orbitSheetShape(sheetTop),
    builder: (context) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(height: 1, color: colors.sheetEdge),
        Flexible(child: builder(context)),
      ],
    ),
  );
}
