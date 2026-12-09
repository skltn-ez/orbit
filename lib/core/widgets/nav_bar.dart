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
        OrbitTab.today => LucideIcons.home,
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
/// Press-and-drag previews tabs live: the highlighted slot is the tab
/// directly under the finger's x position (absolute position, not a swipe
/// delta), the body previews that tab via [onPreviewChanged], and the real
/// navigation commits on release via [onPreviewEnded]. Leaving the bar
/// vertically by more than its height, or a cancelled drag, reverts to the
/// tab that was active before the drag started. One haptic tick per slot
/// change; reduce-motion users get an instant pill.
class OrbitNavBar extends StatefulWidget {
  const OrbitNavBar({
    required this.currentIndex,
    required this.onSelected,
    this.onPreviewChanged,
    this.onPreviewEnded,
    super.key,
  });

  /// Index into [OrbitTab.values] of the committed tab.
  final int currentIndex;

  /// Tap on a tab (unchanged behaviour).
  final ValueChanged<int> onSelected;

  /// Called during a drag whenever the highlighted slot changes.
  final ValueChanged<int>? onPreviewChanged;

  /// Called once when a drag finishes. [index] is the slot under the finger
  /// on release (commit), or null when the drag was cancelled — the caller
  /// must then restore [currentIndex]'s content.
  final ValueChanged<int?>? onPreviewEnded;

  /// Visual height of the bar; the shell insets it 16px from the edges.
  static const double height = 68;

  @override
  State<OrbitNavBar> createState() => _OrbitNavBarState();
}

class _OrbitNavBarState extends State<OrbitNavBar> {
  /// Tab highlighted under the finger while dragging, or -1 when idle.
  int _preview = -1;
  double _itemWidth = 0;

  static const int _count = 5; // OrbitTab.values.length

  int get _displayIndex =>
      _preview >= 0 ? _preview : widget.currentIndex;

  int _slotFor(double dx) {
    if (_itemWidth <= 0) return widget.currentIndex;
    return (dx / _itemWidth).floor().clamp(0, _count - 1);
  }

  void _highlight(int slot) {
    if (slot == _preview) return;
    HapticFeedback.selectionClick();
    setState(() => _preview = slot);
    widget.onPreviewChanged?.call(slot);
  }

  void _onDragStart(DragStartDetails details) {
    _preview = widget.currentIndex;
    _highlight(_slotFor(details.localPosition.dx));
  }

  void _onDragUpdate(DragUpdateDetails details) {
    // Cancel when the finger leaves the bar vertically by more than the
    // bar's height.
    final dy = details.localPosition.dy;
    if (dy < -OrbitNavBar.height || dy > OrbitNavBar.height * 2) {
      _finishDrag(null);
      return;
    }
    _highlight(_slotFor(details.localPosition.dx));
  }

  void _onDragEnd(DragEndDetails _) {
    final slot = _preview;
    _finishDrag(slot >= 0 ? slot : null);
  }

  void _onDragCancel() => _finishDrag(null);

  void _finishDrag(int? slot) {
    if (slot == null) {
      setState(() => _preview = -1);
    }
    // On commit, keep _preview until the parent's currentIndex catches up
    // (cleared in didUpdateWidget) so the pill does not flicker back.
    if (slot == widget.currentIndex) {
      setState(() => _preview = -1);
    }
    widget.onPreviewEnded?.call(slot);
  }

  @override
  void didUpdateWidget(covariant OrbitNavBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_preview >= 0 && widget.currentIndex == _preview) {
      _preview = -1;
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
          onHorizontalDragCancel: _onDragCancel,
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
                  // Selection pill — slides between tabs, follows the finger.
                  AnimatedPositioned(
                    duration: reduceMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 200),
                    curve: Curves.easeOut,
                    left: _displayIndex * pillWidth,
                    top: space.space1,
                    bottom: space.space1,
                    width: pillWidth,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.habit,
                        borderRadius: BorderRadius.circular(
                          radius.radiusLg - space.space1,
                        ),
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
