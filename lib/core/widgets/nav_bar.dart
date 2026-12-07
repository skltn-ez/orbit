import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../theme/orbit_theme.dart';

/// The five Orbit tabs, in order.
enum OrbitTab {
  today,
  plan,
  fuel,
  wallet,
  insights;

  String get label => switch (this) {
        OrbitTab.today => 'Today',
        OrbitTab.plan => 'Plan',
        OrbitTab.fuel => 'Fuel',
        OrbitTab.wallet => 'Wallet',
        OrbitTab.insights => 'Insights',
      };

  IconData get icon => switch (this) {
        OrbitTab.today => LucideIcons.sun,
        OrbitTab.plan => LucideIcons.calendarDays,
        OrbitTab.fuel => LucideIcons.flame,
        OrbitTab.wallet => LucideIcons.wallet,
        OrbitTab.insights => LucideIcons.barChart3,
      };
}

/// Orbit's floating nav bar: 68px tall, `surface-nav` fill, `hairline`
/// border, `radius-lg`. The active tab shows a `habit` pill with `on-block`
/// icon and label; inactive tabs are `muted`.
///
/// Press-and-drag across the bar previews tabs live — the pill follows the
/// finger with haptic ticks and the tab only changes on release.
/// Reduce-motion users get an instant pill.
class OrbitNavBar extends StatefulWidget {
  const OrbitNavBar({
    required this.currentIndex,
    required this.onSelected,
    super.key,
  });

  /// Index into [OrbitTab.values].
  final int currentIndex;
  final ValueChanged<int> onSelected;

  /// Visual height of the bar; the shell insets it 16px from the edges.
  static const double height = 68;

  @override
  State<OrbitNavBar> createState() => _OrbitNavBarState();
}

class _OrbitNavBarState extends State<OrbitNavBar> {
  /// Tab being previewed while dragging, or -1 when idle.
  int _preview = -1;
  int _dragStart = 0;
  double _dragDistance = 0;
  double _itemWidth = 0;

  static const int _count = 5;

  int get _displayIndex =>
      _preview >= 0 ? _preview : widget.currentIndex;

  void _onDragStart(DragStartDetails _) {
    setState(() {
      _preview = widget.currentIndex;
      _dragStart = widget.currentIndex;
      _dragDistance = 0;
    });
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (_itemWidth <= 0) return;
    _dragDistance += details.delta.dx;
    // Dragging left (negative dx) previews the next tab.
    final next = (_dragStart - (_dragDistance / _itemWidth).round())
        .clamp(0, _count - 1);
    if (next != _preview) {
      HapticFeedback.selectionClick();
      setState(() => _preview = next);
    }
  }

  void _onDragEnd(DragEndDetails _) {
    final target = _preview;
    setState(() => _preview = -1);
    if (target >= 0 && target != widget.currentIndex) {
      widget.onSelected(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        _itemWidth = constraints.maxWidth / _count;
        final pillWidth = _itemWidth;

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: _onDragStart,
          onHorizontalDragUpdate: _onDragUpdate,
          onHorizontalDragEnd: _onDragEnd,
          onHorizontalDragCancel: () => setState(() => _preview = -1),
          child: Container(
            height: OrbitNavBar.height,
            decoration: BoxDecoration(
              color: colors.surfaceNav,
              borderRadius: BorderRadius.circular(radius.radiusLg),
              border: Border.all(color: colors.hairline),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(radius.radiusLg),
              child: Stack(
                children: [
                  // Selection pill — slides between tabs, follows the drag.
                  AnimatedPositioned(
                    duration:
                        reduceMotion ? Duration.zero : const Duration(milliseconds: 200),
                    curve: Curves.easeOut,
                    left: _displayIndex * pillWidth,
                    top: space.space1,
                    bottom: space.space1,
                    width: pillWidth,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.habit,
                        borderRadius:
                            BorderRadius.circular(radius.radiusLg - space.space1),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      for (var i = 0; i < _count; i++)
                        Expanded(
                          child: _NavItem(
                            tab: OrbitTab.values[i],
                            active: i == _displayIndex,
                            onTap: () {
                              if (i != widget.currentIndex) {
                                widget.onSelected(i);
                              }
                            },
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.tab,
    required this.active,
    required this.onTap,
  });

  final OrbitTab tab;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final color = active ? colors.onBlock : colors.muted;

    return Semantics(
      button: true,
      selected: active,
      label: tab.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(tab.icon, size: 22, color: color),
            const SizedBox(height: 2),
            Text(tab.label, style: text.navLabel.copyWith(color: color)),
          ],
        ),
      ),
    );
  }
}
