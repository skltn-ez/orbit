import 'package:flutter/material.dart';

import '../../app/shell_state.dart';
import '../theme/orbit_sizes.dart';
import '../theme/orbit_theme.dart';
import 'add_fab.dart';
import 'nav_bar.dart';

/// How long an Orbit snackbar stays up (the tick "Undo" window).
const Duration orbitSnackBarDuration = Duration(seconds: 4);

/// The floating nav pill's inset from the screen bottom — the same 16 the
/// shell uses to position it (`OrbitShell._navInset`).
const double _navPillBottomInset = 16;

/// Gap between the nav pill's top edge and the snackbar at rest.
const double _snackBarRestGap = 18;

/// Gap between the collapsed nav pill's top edge and the snackbar.
const double _snackBarCollapsedGap = 16;

/// Bottom margin that keeps the snackbar above the nav pill: bottom inset
/// + pill height + gap (102 at rest, 84 collapsed — docs/redesign values).
double _snackBarBottom(bool collapsed) =>
    _navPillBottomInset +
    (collapsed ? OrbitSizes.navPillCompactHeight : OrbitNavBar.height) +
    (collapsed ? _snackBarCollapsedGap : _snackBarRestGap);

/// Shows a floating Orbit snackbar on the bottom left, clear of the FAB.
///
/// `accent` background with `on-accent` text, card radius, 48 dp tall, 4 s.
/// The right margin leaves room for the FAB (its size plus the spacing from
/// the tokens); the bottom sits above the nav pill — higher at rest, lower
/// once [orbitCollapse] shrinks it. An optional [actionLabel] ("Undo") runs
/// [onAction] and hides it.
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
      backgroundColor: colors.accent,
      elevation: 0,
      shape: orbitShape(radius.card),
      // Left 16, right 6: with an action Flutter derives the action's own
      // insets from the right padding, landing the Undo button ~6 dp in.
      padding: EdgeInsets.fromLTRB(
        space.space4,
        space.space3,
        space.space1,
        space.space3,
      ),
      margin: EdgeInsets.only(
        left: space.space5,
        right: space.space5 + AddFab.size + space.space3,
        bottom: _snackBarBottom(orbitCollapse.value > 0.5),
      ),
      content: SizedBox(
        height: kMinInteractiveDimension - space.space3 * 2,
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            message,
            style: text.body.copyWith(color: colors.onAccent),
          ),
        ),
      ),
      action: actionLabel == null
          ? null
          : SnackBarAction(
              label: actionLabel,
              textColor: colors.onAccent,
              onPressed: onAction ?? () {},
            ),
    ),
  );
}
