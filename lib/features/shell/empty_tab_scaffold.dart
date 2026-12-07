import 'package:flutter/material.dart';

import '../../core/theme/orbit_theme.dart';
import '../../core/widgets/add_fab.dart';
import '../../core/widgets/nav_bar.dart';

/// Shared layout for a Phase-0 tab: honest empty state (title + one line),
/// an optional area-coloured [AddFab] above the nav bar, and room for the
/// floating nav bar at the bottom.
class EmptyTabScaffold extends StatelessWidget {
  const EmptyTabScaffold({
    required this.title,
    required this.emptyMessage,
    required this.areaColor,
    this.fabLabel,
    this.onFabPressed,
    this.trailing,
    super.key,
  });

  final String title;

  /// One line telling the user what to do next.
  final String emptyMessage;

  /// The owner/area colour of this tab.
  final Color areaColor;

  /// Accessibility label for the FAB; omit to hide the FAB entirely.
  final String? fabLabel;

  final VoidCallback? onFabPressed;

  /// Optional widget at the top-right (e.g. the settings gear on Today).
  final Widget? trailing;

  /// Height reserved for the floating nav bar + its inset.
  static const double navBarReserve =
      OrbitNavBar.height + OrbitNavBarReserve.inset * 2;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;

    return Stack(
      children: [
        SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              space.space5,
              space.space4,
              space.space5,
              navBarReserve,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: text.screenTitle.copyWith(color: colors.ink),
                      ),
                    ),
                    ?trailing,
                  ],
                ),
                SizedBox(height: space.space6),
                Text(
                  emptyMessage,
                  style: text.body.copyWith(color: colors.muted),
                ),
              ],
            ),
          ),
        ),
        if (fabLabel != null)
          Positioned(
            right: space.space5,
            bottom: navBarReserve - OrbitNavBarReserve.inset +
                OrbitNavBarReserve.gap,
            child: AddFab(
              color: areaColor,
              label: fabLabel!,
              onPressed: onFabPressed,
            ),
          ),
      ],
    );
  }
}

/// Placeholder action for Phase-0 FABs: honest "not yet" feedback.
void showOrbitComingSoon(BuildContext context) {
  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(content: Text('Coming in a later phase.')),
  );
}

/// Geometry shared between the shell's nav bar and screen content that must
/// clear it.
abstract final class OrbitNavBarReserve {
  static const double inset = 16;
  static const double gap = 12;
}
