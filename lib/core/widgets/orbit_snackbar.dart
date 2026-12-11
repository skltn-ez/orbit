import 'package:flutter/material.dart';

import '../theme/orbit_theme.dart';
import 'add_fab.dart';
import 'nav_bar.dart';

/// How long an Orbit snackbar stays up (the tick "Undo" window).
const Duration orbitSnackBarDuration = Duration(seconds: 4);

/// Shows a floating Orbit snackbar on the bottom left, clear of the FAB.
///
/// Surface-2 background, ink text, 4 s. The right margin leaves room for the
/// FAB (its size plus the spacing from the tokens); the bottom sits above the
/// nav bar. An optional [actionLabel] ("Undo") runs [onAction] and hides it.
void showOrbitSnackBar(
  BuildContext context,
  String message, {
  String? actionLabel,
  VoidCallback? onAction,
}) {
  final colors = context.orbitColors;
  final text = context.orbitText;
  final space = context.orbitSpace;
  final radius = context.orbitRadius;

  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      duration: orbitSnackBarDuration,
      // Flutter keeps a snackbar with an action on screen by default; the
      // Undo window is 4 s, so it must dismiss on its own.
      persist: false,
      backgroundColor: colors.surface2,
      elevation: 0,
      shape: orbitShape(radius.card),
      margin: EdgeInsets.only(
        left: space.space5,
        right: space.space5 + AddFab.size + space.space3,
        bottom: OrbitNavBar.height + space.space4 + space.space3,
      ),
      content: Text(message, style: text.body.copyWith(color: colors.ink)),
      action: actionLabel == null
          ? null
          : SnackBarAction(
              label: actionLabel,
              textColor: colors.done,
              onPressed: onAction ?? () {},
            ),
    ),
  );
}
