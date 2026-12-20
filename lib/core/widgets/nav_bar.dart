import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../haptics.dart';
import '../motion/orbit_motion.dart';
import '../theme/orbit_sizes.dart';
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

/// Orbit's floating nav bar: 68px tall, `surface-nav` fill, `nav-edge`
/// border, `nav-pill` squircle. The active tab shows a `habit` pill
/// (`nav-item` squircle) with `on-block` icon and label; inactive tabs are
/// `muted`.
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
    this.collapse,
    this.hapticsEnabled = true,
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

  /// Collapse driver (0 = full pill with labels, 1 = icon-only pill),
  /// normally `orbitCollapse` from `app/shell_state.dart`. Null means the
  /// bar never collapses.
  final ValueListenable<double>? collapse;

  /// The `prefs.haptics` flag resolved by the caller; false silences the
  /// drag-preview tick.
  final bool hapticsEnabled;

  /// Visual height of the full bar; the shell insets it 16px from the
  /// edges. Collapsed height is [OrbitSizes.navPillCompactHeight].
  static const double height = 68;

  /// Width the full pill animates from: the available width capped at
  /// [OrbitSizes.navPillWidth]; compact width is
  /// [OrbitSizes.navPillCompactWidth].
  static double fullWidth(double available) =>
      math.min(available, OrbitSizes.navPillWidth);

  /// Collapse animation: 280 ms easeOutCubic (spec), zero under reduce
  /// motion via [OrbitMotion.of].
  static const Duration collapseDuration = Duration(milliseconds: 280);
  static const Curve collapseCurve = Curves.easeOutCubic;

  /// Fraction of [collapseDuration] during which labels only fade
  /// (120 ms); the label's height collapses over the rest.
  static const double _labelFadeEnd = 120 / 280;

  @override
  State<OrbitNavBar> createState() => _OrbitNavBarState();
}

class _OrbitNavBarState extends State<OrbitNavBar> {
  /// Tab highlighted under the finger while dragging, or -1 when idle.
  int _preview = -1;

  /// Width of one tab slot inside the pill's padding, tracked from the
  /// last layout so drag preview follows the animated pill width.
  double _slotWidth = 0;

  static const int _count = 5; // OrbitTab.values.length

  int get _displayIndex => _preview >= 0 ? _preview : widget.currentIndex;

  int _slotFor(double dx) {
    if (_slotWidth <= 0) return widget.currentIndex;
    final inner = dx - OrbitSizes.navPillPadding;
    return (inner / _slotWidth).floor().clamp(0, _count - 1);
  }

  void _highlight(int slot) {
    if (slot == _preview) return;
    orbitHapticIf(widget.hapticsEnabled, HapticFeedback.selectionClick);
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
    return ValueListenableBuilder<double>(
      valueListenable: widget.collapse ?? _navBarNoCollapse,
      builder: (context, collapseValue, _) {
        final collapsed = collapseValue > 0.5;
        return LayoutBuilder(
          builder: (context, constraints) {
            return TweenAnimationBuilder<double>(
              tween: Tween<double>(end: collapsed ? 1 : 0),
              duration: OrbitMotion.of(
                context,
                OrbitNavBar.collapseDuration,
              ),
              curve: OrbitNavBar.collapseCurve,
              builder: (context, t, _) {
                // The pill shrinks to a centred icon-only strip; drag
                // preview keeps working because the slot width tracks
                // the animated pill width.
                final pillWidth = lerpDouble(
                  OrbitNavBar.fullWidth(constraints.maxWidth),
                  OrbitSizes.navPillCompactWidth,
                  t,
                )!;
                final pillHeight = lerpDouble(
                  OrbitNavBar.height,
                  OrbitSizes.navPillCompactHeight,
                  t,
                )!;
                final pad = OrbitSizes.navPillPadding;
                final innerWidth = pillWidth - pad * 2;
                _slotWidth = innerWidth / _count;

                // Labels leave first: opacity over the first 120 ms of
                // the 280 ms collapse, then the label's height closes.
                final labelOpacity =
                    (1 - t / OrbitNavBar._labelFadeEnd).clamp(0.0, 1.0);
                final labelCollapse =
                    ((t - OrbitNavBar._labelFadeEnd) /
                            (1 - OrbitNavBar._labelFadeEnd))
                        .clamp(0.0, 1.0);

                final colors = context.orbitColors;
                final radius = context.orbitRadius;
                final indicatorWidth = lerpDouble(
                  _slotWidth,
                  OrbitSizes.navItemCompact,
                  t,
                )!;
                final indicatorRadius = lerpDouble(
                  radius.navItem,
                  OrbitSizes.navItemCompactRadius,
                  t,
                )!;

                return SizedBox(
                  height: pillHeight,
                  child: Center(
                    child: SizedBox(
                      width: pillWidth,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onHorizontalDragStart: _onDragStart,
                        onHorizontalDragUpdate: _onDragUpdate,
                        onHorizontalDragEnd: _onDragEnd,
                        onHorizontalDragCancel: _onDragCancel,
                        child: ClipRSuperellipse(
                          borderRadius: BorderRadius.circular(radius.navPill),
                          child: Container(
                            height: pillHeight,
                            padding: EdgeInsets.all(pad),
                            decoration: ShapeDecoration(
                              color: colors.surfaceNav,
                              shape: orbitShape(
                                radius.navPill,
                                side: BorderSide(color: colors.navEdge),
                              ),
                            ),
                            child: Stack(
                              children: [
                                // Selection indicator — slides between
                                // tabs, follows the finger. Compact it
                                // is a 40px circle inside the 52px pill.
                                AnimatedPositioned(
                                  duration: OrbitMotion.of(
                                    context,
                                    const Duration(milliseconds: 200),
                                  ),
                                  curve: OrbitMotion.curve,
                                  left:
                                      _displayIndex * _slotWidth +
                                      (_slotWidth - indicatorWidth) / 2,
                                  top: 0,
                                  bottom: 0,
                                  width: indicatorWidth,
                                  child: DecoratedBox(
                                    decoration: ShapeDecoration(
                                      color: colors.habit,
                                      shape: orbitShape(indicatorRadius),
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
                                          labelOpacity: labelOpacity,
                                          labelCollapse: labelCollapse,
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
                      ),
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }
}

/// Shared zero driver for [OrbitNavBar.collapse] when none is supplied.
final ValueNotifier<double> _navBarNoCollapse = ValueNotifier<double>(0);

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.tab,
    required this.active,
    required this.labelOpacity,
    required this.labelCollapse,
    required this.onTap,
  });

  final OrbitTab tab;
  final bool active;

  /// Label opacity 1 -> 0 over the first 120 ms of the collapse.
  final double labelOpacity;

  /// Label height factor 0 -> 1 over the rest of the collapse; at 1 the
  /// label is unmounted so compact pills carry no label at all.
  final double labelCollapse;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final color = active ? colors.onBlock : colors.muted;
    final labelLine = MediaQuery.textScalerOf(context)
        .scale(
          (text.navLabel.fontSize ?? 11) * (text.navLabel.height ?? 1),
        )
        .ceilToDouble();

    return Semantics(
      button: true,
      selected: active,
      label: tab.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(tab.icon, size: OrbitSizes.iconXLarge, color: color),
              SizedBox(height: 3 * (1 - labelCollapse)),
              if (labelCollapse < 1)
                Opacity(
                  opacity: labelOpacity,
                  child: ClipRect(
                    child: SizedBox(
                      height: labelLine * (1 - labelCollapse),
                      child: Text(
                        tab.label,
                        style: text.navLabel.copyWith(color: color),
                        maxLines: 1,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
