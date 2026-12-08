import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../motion/orbit_motion.dart';
import '../theme/orbit_theme.dart';
import 'add_fab.dart';

/// One tile inside an open [CreateMenu].
@immutable
class CreateMenuItem {
  const CreateMenuItem({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  /// Lucide stroke icon shown in the tile, in [color].
  final IconData icon;

  /// Tile caption ("Food", "Weight", …).
  final String label;

  /// The area colour this action belongs to (food / money / train / habit).
  final Color color;

  /// Runs after the menu has closed itself.
  final VoidCallback onTap;
}

/// A "Create new" disclosure: a pill that morphs into a menu panel.
///
/// Behaviour ported from Watermelon UI's *Create New disclosure*
/// (MIT, https://ui.watermelon.sh/animated-components/create-new-disclosure) —
/// reimplemented in Dart with Flutter primitives; see
/// `THIRD_PARTY_NOTICES.md`.
///
/// Closed it is a fully rounded pill the height of [AddFab] (58), filled with
/// the screen's area colour: a plus and the [label]. Open it is the same
/// container grown up and left from its bottom-right corner into a `surface`
/// panel (`radius-lg`, hairline border) holding a 3-column grid of [items],
/// with a scrim behind it.
///
/// Place it as a `Positioned.fill` child of the screen's `Stack` and pass the
/// same insets the screen uses for its [AddFab]; the pill then sits exactly
/// where the FAB sits on the other tabs while the scrim still covers the
/// whole screen.
///
/// The whole morph is one `TweenAnimationBuilder` (0 closed -> 1 open) on
/// [OrbitMotion.normal] and [OrbitMotion.curve]; the pill fades out over the
/// first 40% of that, the panel fades in over the last 60%. Reduce motion
/// (`MediaQuery.disableAnimationsOf`, the default in tests) makes every state
/// change a single frame with no ticker.
class CreateMenu extends StatefulWidget {
  const CreateMenu({
    required this.color,
    required this.label,
    required this.items,
    required this.bottom,
    this.right,
    super.key,
  });

  /// The owner/area colour of the screen; the pill is filled with it.
  final Color color;

  /// Pill and panel heading text ("Create new").
  final String label;

  /// Actions shown in the open panel, left to right, top to bottom.
  final List<CreateMenuItem> items;

  /// Distance from the screen bottom — the screen's FAB `bottom:` value.
  final double bottom;

  /// Distance from the right edge; defaults to `space-5`, like the FAB.
  final double? right;

  /// Diameter of the round close button in the panel header.
  static const double closeButtonSize = 28;

  /// Stroke icon size inside a tile.
  static const double tileIconSize = 26;

  /// Tiles per row.
  static const int columns = 3;

  @override
  State<CreateMenu> createState() => _CreateMenuState();
}

class _CreateMenuState extends State<CreateMenu> {
  bool _open = false;

  /// Completes when the closing morph has finished (tiles wait for it).
  Completer<void>? _closing;

  void _openMenu() {
    HapticFeedback.selectionClick();
    setState(() => _open = true);
  }

  /// Closes the panel; resolves once it is fully gone.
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

  /// A tile closes the menu first, then runs its action exactly once.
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

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    final pillWidth = _pillWidth(context);
    final panelWidth = math.max(
      pillWidth,
      MediaQuery.sizeOf(context).width - space.space5 * 2,
    );
    final panelHeight = _panelHeight(context);

    return PopScope(
      // System Back closes the panel first, then the screen.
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
          final fill = Color.lerp(widget.color, colors.surface, t)!;
          final width = lerpDouble(AddFab.size, panelWidth, t)!;
          final height = lerpDouble(AddFab.size, panelHeight, t)!;
          final corner = lerpDouble(AddFab.size / 2, radius.radiusLg, t)!;
          final pillOpacity = (1 - t / 0.4).clamp(0.0, 1.0);
          final panelOpacity = ((t - 0.4) / 0.6).clamp(0.0, 1.0);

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
                      child: ColoredBox(
                        // Scrim: ground at 60%, so the panel reads as a layer.
                        color: colors.ground.withValues(alpha: 0.6 * t),
                      ),
                    ),
                  ),
                ),
              Positioned(
                right: widget.right ?? space.space5,
                bottom: widget.bottom,
                child: Container(
                  width: width,
                  height: height,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: fill,
                    borderRadius: BorderRadius.circular(corner),
                    border: Border.all(
                      color: colors.hairline.withValues(alpha: t),
                    ),
                  ),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      // Panel: always laid out at its final size and pinned to
                      // the bottom-right, so it grows up and left out of the
                      // pill's corner instead of reflowing.
                      if (panelOpacity > 0)
                        Positioned.fill(
                          child: Opacity(
                            opacity: panelOpacity,
                            child: IgnorePointer(
                              ignoring: t < 1,
                              child: OverflowBox(
                                alignment: Alignment.bottomRight,
                                minWidth: panelWidth,
                                maxWidth: panelWidth,
                                minHeight: 0,
                                maxHeight: double.infinity,
                                child: SizedBox(
                                  width: panelWidth,
                                  child: _panel(context),
                                ),
                              ),
                            ),
                          ),
                        ),
                      // Pill: bottom-right anchored, fades out first.
                      if (pillOpacity > 0)
                        Positioned.fill(
                          child: Opacity(
                            opacity: pillOpacity,
                            child: IgnorePointer(
                              ignoring: t > 0,
                              child: Align(
                                alignment: Alignment.bottomRight,
                                child: SizedBox(
                                  width: pillWidth,
                                  height: AddFab.size,
                                  child: Semantics(
                                    button: true,
                                    label: widget.label,
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: _openMenu,
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            LucideIcons.plus,
                                            size: 24,
                                            color: colors.onBlock,
                                          ),
                                          SizedBox(width: space.space2),
                                          Flexible(
                                            child: Text(
                                              widget.label,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: text.rowTitle.copyWith(
                                                color: colors.onBlock,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// The panel body: header row + the inset card holding the tile grid.
  Widget _panel(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final scaledLine = _scaledLineHeight(context);
    final rows = <List<CreateMenuItem?>>[];
    for (var i = 0; i < widget.items.length; i += CreateMenu.columns) {
      rows.add([
        for (var c = 0; c < CreateMenu.columns; c++)
          i + c < widget.items.length ? widget.items[i + c] : null,
      ]);
    }

    return Padding(
      padding: EdgeInsets.all(space.space4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: math.max(CreateMenu.closeButtonSize, scaledLine),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.label.copyWith(color: colors.ink),
                  ),
                ),
                SizedBox(width: space.space2),
                Semantics(
                  button: true,
                  label: 'Close',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _close,
                    child: SizedBox(
                      width: CreateMenu.closeButtonSize,
                      height: CreateMenu.closeButtonSize,
                      child: Icon(
                        LucideIcons.x,
                        size: 16,
                        color: colors.muted,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: space.space3),
          Container(
            padding: EdgeInsets.all(space.space3),
            decoration: BoxDecoration(
              color: colors.ground,
              borderRadius: BorderRadius.circular(radius.radiusMd),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var r = 0; r < rows.length; r++) ...[
                  if (r > 0) SizedBox(height: space.space2),
                  Row(
                    children: [
                      for (var c = 0; c < CreateMenu.columns; c++) ...[
                        if (c > 0) SizedBox(width: space.space2),
                        Expanded(
                          child: switch (rows[r][c]) {
                            final item? => _CreateTile(
                              item: item,
                              onTap: () => _run(item),
                            ),
                            null => const SizedBox.shrink(),
                          },
                        ),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Width the closed pill needs for its plus + label.
  double _pillWidth(BuildContext context) {
    final text = context.orbitText;
    final space = context.orbitSpace;
    final painter = TextPainter(
      text: TextSpan(text: widget.label, style: text.rowTitle),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width =
        space.space4 + 24 + space.space2 + painter.width + space.space4;
    painter.dispose();
    return math.max(width, AddFab.size);
  }

  /// One scaled caption line (the tile label).
  double _scaledLineHeight(BuildContext context) {
    final caption = context.orbitText.caption;
    final fontSize = caption.fontSize ?? 12;
    final factor = caption.height ?? 1;
    return MediaQuery.textScalerOf(
      context,
    ).scale(fontSize * factor);
  }

  /// Height the open panel occupies, derived from the tokens so a bigger
  /// system font still fits (tile captions clip instead of overflowing).
  double _panelHeight(BuildContext context) {
    final space = context.orbitSpace;
    final line = _scaledLineHeight(context);
    final rows = (widget.items.length / CreateMenu.columns).ceil();
    final tile =
        space.space2 * 2 + CreateMenu.tileIconSize + space.space1 + line;
    final grid = rows * tile + math.max(0, rows - 1) * space.space2;
    final card = space.space3 * 2 + grid;
    final header = math.max(CreateMenu.closeButtonSize, line);
    // One `space-1` of slack absorbs sub-pixel line-height rounding.
    return space.space4 * 2 + header + space.space3 + card + space.space1;
  }
}

/// One grid tile: icon in the item's colour, caption under it, and press
/// feedback (hairline fill, 0.96 scale) instead of hover.
class _CreateTile extends StatefulWidget {
  const _CreateTile({required this.item, required this.onTap});

  final CreateMenuItem item;
  final VoidCallback onTap;

  @override
  State<_CreateTile> createState() => _CreateTileState();
}

class _CreateTileState extends State<_CreateTile> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final duration = OrbitMotion.of(context, OrbitMotion.press);

    return Semantics(
      button: true,
      label: widget.item.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _setPressed(true),
        onTapUp: (_) => _setPressed(false),
        onTapCancel: () => _setPressed(false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _pressed ? 0.96 : 1,
          duration: duration,
          curve: OrbitMotion.curve,
          child: AnimatedContainer(
            duration: duration,
            curve: OrbitMotion.curve,
            padding: EdgeInsets.symmetric(vertical: space.space2),
            decoration: BoxDecoration(
              color: _pressed ? colors.hairline : colors.ground,
              borderRadius: BorderRadius.circular(radius.radiusMd),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  widget.item.icon,
                  size: CreateMenu.tileIconSize,
                  color: widget.item.color,
                ),
                SizedBox(height: space.space1),
                Text(
                  widget.item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: text.caption.copyWith(color: colors.ink),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
