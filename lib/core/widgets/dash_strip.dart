import 'package:flutter/material.dart';

import '../theme/orbit_colors.dart';
import '../theme/orbit_theme.dart';

/// The state of one dash in a [DashStrip].
enum DashState {
  /// Scheduled and done (full credit): the `done` colour.
  done,

  /// Scheduled and partly done: `done` at 45% alpha.
  partial,

  /// Scheduled, nothing done: the `line` colour.
  empty,

  /// Unscheduled, paused, before the habit started or in the future: `line`
  /// at lower alpha.
  muted,
}

/// A thin row of dashes, one per day or month, used under habit cards.
///
/// Takes plain data only: [states] (oldest first) and the index of today,
/// which gets a 1.5 px ring. When [onTapIndex] is set, the dashes are tappable
/// (each has a 48 dp hit area); [tappable] switches single dashes off.
class DashStrip extends StatelessWidget {
  const DashStrip({
    required this.states,
    required this.todayIndex,
    this.onTapIndex,
    this.tappable,
    super.key,
  });

  /// One state per dash, oldest first.
  final List<DashState> states;

  /// Index of today's dash, or -1 when today is not in the strip.
  final int todayIndex;

  /// Called with the dash index when a tappable dash is tapped.
  final ValueChanged<int>? onTapIndex;

  /// Per-dash tap permission, same length as [states]. Null = every dash
  /// is tappable while [onTapIndex] is set.
  final List<bool>? tappable;

  /// Height of the painted dash.
  static const double barHeight = 6;

  /// Height of a non-tappable strip (just the dash and its ring).
  static const double _restingHeight = 12;

  /// Tap target for a tappable dash (24 — the redesign spec's dash row;
  /// deliberately below the 48dp guideline, the strip stays compact).
  static const double _tapHeight = 24;

  /// Ring thickness on today's dash.
  static const double ringWidth = 1.5;

  bool _isTappable(int index) {
    if (onTapIndex == null) return false;
    final allowed = tappable;
    return allowed == null || (index < allowed.length && allowed[index]);
  }

  Color _colorFor(OrbitColors colors, DashState state) {
    switch (state) {
      case DashState.done:
        return colors.done;
      case DashState.partial:
        return colors.donePartial;
      case DashState.empty:
        return colors.line;
      case DashState.muted:
        return colors.line.withValues(alpha: 0.4);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final radius = context.orbitRadius;
    final space = context.orbitSpace;
    final anyTappable = onTapIndex != null;

    return Row(
      children: [
        for (var i = 0; i < states.length; i++)
          Expanded(
            child: _Dash(
              key: Key('dash-cell-$i'),
              index: i,
              color: _colorFor(colors, states[i]),
              ring: i == todayIndex,
              ringColor: colors.ink,
              ringRadius: radius.chip,
              gap: space.space1,
              height: anyTappable ? _tapHeight : _restingHeight,
              onTap: _isTappable(i) ? () => onTapIndex!(i) : null,
            ),
          ),
      ],
    );
  }
}

class _Dash extends StatelessWidget {
  const _Dash({
    required this.index,
    required this.color,
    required this.ring,
    required this.ringColor,
    required this.ringRadius,
    required this.gap,
    required this.height,
    required this.onTap,
    super.key,
  });

  final int index;
  final Color color;
  final bool ring;
  final Color ringColor;
  final double ringRadius;
  final double gap;
  final double height;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bar = Container(
      key: Key('dash-$index'),
      height: DashStrip.barHeight,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(DashStrip.barHeight / 2),
      ),
    );

    final body = ring
        ? Container(
            key: Key('dash-ring-$index'),
            padding: const EdgeInsets.all(2),
            decoration: ShapeDecoration(
              shape: orbitShape(
                ringRadius,
                side: BorderSide(color: ringColor, width: DashStrip.ringWidth),
              ),
            ),
            child: bar,
          )
        : bar;

    final cell = Padding(
      padding: EdgeInsets.symmetric(horizontal: gap / 2),
      child: body,
    );

    if (onTap == null) {
      return SizedBox(
        height: height,
        child: Center(child: cell),
      );
    }

    return Semantics(
      button: true,
      label: 'Day ${index + 1}',
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: height,
            child: Center(child: cell),
          ),
        ),
      ),
    );
  }
}
