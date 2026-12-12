import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../haptics.dart';
import '../motion/orbit_motion.dart';
import '../theme/orbit_theme.dart';
import 'add_fab.dart';

/// One action inside an open [CreateMenu] speed dial.
@immutable
class CreateMenuItem {
  const CreateMenuItem({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  /// Lucide stroke icon shown in the button.
  final IconData icon;

  /// Button caption ("Plan entry", "Fuel", …) — its accessibility name and
  /// the optional floating label.
  final String label;

  /// Runs after the menu has closed itself.
  final VoidCallback onTap;
}

/// Today's "Create new" speed dial (docs/redesign/REDESIGN-SPEC.md §2).
///
/// Closed it is a 58px accent squircle FAB ([AddFab.size], `fab` radius,
/// `accent` fill, `on-accent` plus). Open it keeps the FAB in place — the
/// plus rotates 45° into an X — while a blurred scrim covers the screen and
/// two groups of icon-only 52px `surface` buttons fan out: [columnItems] in
/// a column above the FAB (top to bottom, the last item nearest the FAB)
/// and [rowItems] in a row to its left.
///
/// Labels float beside each button (left of the column, above the row) on
/// the first [labelledOpens] opens — the caller passes the persisted count
/// as [menuLabelOpens] and bumps it via [onOpened] — and on every open
/// after that only when the FAB is long-pressed.
///
/// [compact] is the Wallet variant (docs/redesign/REDESIGN-SPEC.md §9.4):
/// 56px buttons at the FAB radius, never any floating labels.
///
/// Place it as a `Positioned.fill` child of the screen's `Stack` and pass
/// the same insets the screen uses for its [AddFab]. The whole open/close
/// is one `TweenAnimationBuilder` (0 closed -> 1 open) on
/// [OrbitMotion.normal]; reduce motion makes every state change a single
/// frame with no ticker.
class CreateMenu extends StatefulWidget {
  const CreateMenu({
    required this.label,
    required this.bottom,
    required this.rowItems,
    required this.columnItems,
    this.right,
    this.menuLabelOpens = 0,
    this.onOpened,
    this.hapticsEnabled = true,
    this.compact = false,
    super.key,
  });

  /// FAB accessibility name ("Create new"); becomes "Close menu" while open.
  final String label;

  /// Distance from the screen bottom — the screen's FAB `bottom:` value.
  final double bottom;

  /// Distance from the right edge; defaults to `space-5`, like the FAB.
  final double? right;

  /// Actions in the row to the left of the FAB, left to right.
  final List<CreateMenuItem> rowItems;

  /// Actions in the column above the FAB, top to bottom (last is nearest
  /// the FAB).
  final List<CreateMenuItem> columnItems;

  /// How many times the dial has been opened so far (persisted by the
  /// caller in `app_settings`). Labels show while this is below
  /// [labelledOpens].
  final int menuLabelOpens;

  /// Called once each time the dial opens; the caller increments the
  /// persisted open count here.
  final VoidCallback? onOpened;

  /// The `prefs.haptics` flag resolved by the caller; false silences the
  /// open tick.
  final bool hapticsEnabled;

  /// Wallet dial: 56px [dial], icon-only, no floating labels.
  final bool compact;

  /// Opens that still show the floating labels.
  static const int labelledOpens = 3;

  /// FAB edge length ([AddFab.size]).
  static const double fabSize = AddFab.size;

  /// Speed-dial button edge length.
  static const double dialSize = 52;

  /// Edge length of the [compact] (Wallet) dial buttons.
  static const double compactDialSize = 56;

  /// Gap between the FAB, the column and the row.
  static const double dialGap = 12;

  @override
  State<CreateMenu> createState() => _CreateMenuState();
}

class _CreateMenuState extends State<CreateMenu> {
  bool _open = false;

  double get _dialSize =>
      widget.compact ? CreateMenu.compactDialSize : CreateMenu.dialSize;

  /// Whether floating labels are visible for this open (captured at open
  /// time so a counter write cannot hide them mid-animation).
  bool _labelsOn = false;

  /// Completes when the closing animation has finished (items wait for it).
  Completer<void>? _closing;

  void _openMenu({bool forceLabels = false}) {
    orbitHapticIf(widget.hapticsEnabled, HapticFeedback.selectionClick);
    setState(() {
      _open = true;
      _labelsOn = !widget.compact &&
          (forceLabels ||
              widget.menuLabelOpens < CreateMenu.labelledOpens);
    });
    widget.onOpened?.call();
  }

  /// Long-press reveals the labels: opens the dial labelled when closed,
  /// or just shows labels when already open.
  void _onLongPress() {
    if (_open) {
      setState(() => _labelsOn = true);
    } else {
      _openMenu(forceLabels: true);
    }
  }

  /// Closes the dial; resolves once it is fully gone.
  Future<void> _close() {
    if (!_open) return Future<void>.value();
    if (!OrbitMotion.enabled(context)) {
      setState(() => _open = false);
      return Future<void>.value();
    }
    final done = Completer<void>();
    _closing = done;
    setState(() => _open = false);
    return done.future;
  }

  /// An item closes the menu first, then runs its action exactly once.
  Future<void> _run(CreateMenuItem item) async {
    await _close();
    if (!mounted) return;
    item.onTap();
  }

  void _handleEnd() {
    final done = _closing;
    _closing = null;
    if (done != null && !done.isCompleted) done.complete();
  }

  /// Per-item reveal progress: a short stagger so the dial fans out from
  /// the FAB instead of popping in as one block.
  double _stagger(double t, int index, int total) {
    if (total <= 1) return t;
    const step = 0.07;
    final maxDelay = (total - 1) * step;
    final p = (t - index * step) / (1 - maxDelay);
    return p.clamp(0.0, 1.0).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final space = context.orbitSpace;
    final fabRight = widget.right ?? space.space5;

    return PopScope(
      // System Back closes the dial first, then the screen.
      canPop: !_open,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _open) _close();
      },
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: _open ? 1 : 0),
        duration: OrbitMotion.of(context),
        curve: OrbitMotion.curve,
        onEnd: _handleEnd,
        builder: (context, t, _) {
          return Stack(
            clipBehavior: Clip.none,
            children: [
              if (t > 0)
                Positioned.fill(
                  child: IgnorePointer(
                    ignoring: !_open,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _close,
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
                        child: ColoredBox(
                          // Scrim: ground at 62%, like the mockup.
                          color: colors.ground.withValues(alpha: 0.62 * t),
                        ),
                      ),
                    ),
                  ),
                ),
              // Dial contents exist only while (partially) open — at t == 0
              // they unmount so labels and semantics are really gone.
              if (t > 0) ...[
                // Column above the FAB — bottom item nearest the FAB.
                Positioned(
                  right: fabRight + (CreateMenu.fabSize - _dialSize) / 2,
                  bottom: widget.bottom + CreateMenu.fabSize + CreateMenu.dialGap,
                  child: _dialColumn(context, t),
                ),
                // Row to the left of the FAB.
                Positioned(
                  right: fabRight + CreateMenu.fabSize + CreateMenu.dialGap,
                  bottom:
                      widget.bottom + (CreateMenu.fabSize - _dialSize) / 2,
                  child: _dialRow(context, t),
                ),
              ],
              // The FAB itself.
              Positioned(
                right: fabRight,
                bottom: widget.bottom,
                child: _fab(context, t),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _dialColumn(BuildContext context, double t) {
    final total = widget.rowItems.length + widget.columnItems.length;
    final children = <Widget>[];
    for (var i = 0; i < widget.columnItems.length; i++) {
      if (i > 0) {
        children.add(SizedBox(height: CreateMenu.dialGap));
      }
      children.add(
        _dialItem(
          context,
          widget.columnItems[i],
          t,
          // Bottom item (nearest the FAB) appears first.
          _stagger(t, widget.columnItems.length - 1 - i, total),
          labelOnLeft: true,
        ),
      );
    }
    return Column(mainAxisSize: MainAxisSize.min, children: children);
  }

  Widget _dialRow(BuildContext context, double t) {
    final total = widget.rowItems.length + widget.columnItems.length;
    final offset = widget.columnItems.length;
    final children = <Widget>[];
    for (var j = 0; j < widget.rowItems.length; j++) {
      if (j > 0) {
        children.add(SizedBox(width: CreateMenu.dialGap));
      }
      children.add(
        _dialItem(
          context,
          widget.rowItems[j],
          t,
          _stagger(t, offset + j, total),
          labelOnLeft: false,
        ),
      );
    }
    return Row(mainAxisSize: MainAxisSize.min, children: children);
  }

  /// One 52px dial button plus its optional floating label.
  Widget _dialItem(
    BuildContext context,
    CreateMenuItem item,
    double t,
    double p, {
    required bool labelOnLeft,
  }) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    final button = Semantics(
      button: true,
      label: item.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _run(item),
        child: Container(
          width: _dialSize,
          height: _dialSize,
          decoration: ShapeDecoration(
            color: colors.surface,
            shape: orbitShape(widget.compact ? radius.fab : radius.dial),
          ),
          child: Icon(item.icon, size: 20, color: colors.ink),
        ),
      ),
    );

    if (widget.compact) {
      return Opacity(
        opacity: p,
        child: Transform.translate(
          offset: Offset(0, (1 - p) * space.space2),
          child: IgnorePointer(ignoring: !_open, child: button),
        ),
      );
    }

    final label = Container(
      padding: EdgeInsets.symmetric(
        horizontal: space.space2,
        vertical: space.space1,
      ),
      decoration: ShapeDecoration(
        color: colors.surface2,
        shape: orbitShape(radius.chip),
      ),
      child: Text(
        item.label,
        style: text.labelS.copyWith(color: colors.ink),
        maxLines: 1,
      ),
    );

    final floatingLabel = IgnorePointer(child: ExcludeSemantics(child: label));

    // Column items carry their label on the left of the button; row items
    // carry it above. The label overlays the 52px button (Stack does not
    // clip), centred on a box wider than the button so long captions are
    // not clipped.
    return Opacity(
      opacity: p,
      child: Transform.translate(
        offset: Offset(0, (1 - p) * space.space2),
        child: IgnorePointer(
          ignoring: !_open,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              button,
              if (_labelsOn)
                labelOnLeft
                    ? Positioned(
                        right: _dialSize + space.space3,
                        top: 0,
                        bottom: 0,
                        child: Center(child: floatingLabel),
                      )
                    : Positioned(
                        bottom: _dialSize + space.space2,
                        left: -space.space5 * 2,
                        right: -space.space5 * 2,
                        child: Center(child: floatingLabel),
                      ),
            ],
          ),
        ),
      ),
    );
  }

  /// The FAB: accent squircle, plus icon rotating 45° into an X on open.
  Widget _fab(BuildContext context, double t) {
    final colors = context.orbitColors;
    final radius = context.orbitRadius;

    return Semantics(
      button: true,
      label: _open ? 'Close menu' : widget.label,
      child: GestureDetector(
        key: const Key('create-menu-open'),
        behavior: HitTestBehavior.opaque,
        onTap: _open ? () => _close() : () => _openMenu(),
        onLongPress: _onLongPress,
        child: Container(
          width: CreateMenu.fabSize,
          height: CreateMenu.fabSize,
          decoration: ShapeDecoration(
            color: colors.accent,
            shape: orbitShape(radius.fab),
          ),
          child: Center(
            child: Transform.rotate(
              angle: t * math.pi / 4,
              child: Icon(LucideIcons.plus, size: 26, color: colors.onAccent),
            ),
          ),
        ),
      ),
    );
  }
}
