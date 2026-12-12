import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/haptics.dart';
import '../../../core/motion/orbit_motion.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/theme/orbit_sizes.dart';
import '../providers/plan_providers.dart';
import 'plan_format.dart';

/// Horizontal distance between neighbouring chip centres: chip width plus
/// the gap the Row inserts between chips.
const double _chipPitch =
    OrbitSizes.planStripChipWidth + OrbitSizes.planStripGap;
const double _todayBorder = 1.5;

/// Scroll physics that snaps the strip so a chip's centre lands on the
/// viewport's centre — the Flutter equivalent of the mockup's
/// `scroll-snap-align: center`. Modeled on [PageScrollPhysics]: a release
/// with real velocity steps a whole chip in the fling direction, a slow
/// release settles on the nearest chip.
class _CentreSnapPhysics extends ScrollPhysics {
  const _CentreSnapPhysics({
    required this.pitch,
    required this.itemWidth,
    super.parent,
  });

  /// Distance between chip centres.
  final double pitch;

  /// Chip width; its centre sits half a width into each pitch slot.
  final double itemWidth;

  @override
  _CentreSnapPhysics applyTo(ScrollPhysics? ancestor) {
    return _CentreSnapPhysics(
      pitch: pitch,
      itemWidth: itemWidth,
      parent: buildParent(ancestor),
    );
  }

  /// Scroll offset that centres chip [index], clamped to the scroll range
  /// (edge chips rest against the viewport edge instead of over-scrolling).
  double snapOffsetFor(ScrollMetrics position, int index) {
    final raw =
        index * pitch + itemWidth / 2 - position.viewportDimension / 2;
    return raw.clamp(position.minScrollExtent, position.maxScrollExtent);
  }

  /// Fractional chip index under the viewport centre at [position].
  double _pageAt(ScrollMetrics position) =>
      (position.pixels - itemWidth / 2 + position.viewportDimension / 2) /
      pitch;

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    if (position.outOfRange) {
      return super.createBallisticSimulation(position, velocity);
    }
    final tolerance = toleranceFor(position);
    var page = _pageAt(position);
    if (velocity < -tolerance.velocity) {
      page -= 0.5;
    } else if (velocity > tolerance.velocity) {
      page += 0.5;
    }
    final target = snapOffsetFor(position, page.round());
    if ((target - position.pixels).abs() > tolerance.distance) {
      return ScrollSpringSimulation(
        spring,
        position.pixels,
        target,
        velocity,
        tolerance: tolerance,
      );
    }
    return null;
  }
}

/// The Plan Day-view day strip: about six weeks of 46px chips around the
/// anchor day, snapping to centre. [days] is the visible window (the screen
/// recentres it when the selection lands outside); [selected] is scrolled
/// into the centre on open and whenever it changes.
class PlanDayStrip extends ConsumerStatefulWidget {
  const PlanDayStrip({
    required this.days,
    required this.selected,
    required this.today,
    required this.onSelect,
    super.key,
  });

  /// Day keys to render, in order (the screen's +/-21-day window).
  final List<String> days;

  /// Currently selected day key — always inside [days].
  final String selected;

  /// Today's day key (today gets the ink ring when not selected).
  final String today;

  /// Chip tap. The screen decides whether a second tap on [selected]
  /// opens the month calendar.
  final ValueChanged<String> onSelect;

  @override
  ConsumerState<PlanDayStrip> createState() => _PlanDayStripState();
}

class _PlanDayStripState extends ConsumerState<PlanDayStrip> {
  final ScrollController _controller = ScrollController();
  final _CentreSnapPhysics _physics = const _CentreSnapPhysics(
    pitch: _chipPitch,
    itemWidth: OrbitSizes.planStripChipWidth,
    parent: ClampingScrollPhysics(),
  );

  @override
  void initState() {
    super.initState();
    // First layout: jump straight to the selected chip (no animation on
    // open, matching the mockup).
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _scrollToSelected(animate: false),
    );
  }

  @override
  void didUpdateWidget(PlanDayStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected != widget.selected ||
        oldWidget.days != widget.days) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _scrollToSelected(animate: true),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _scrollToSelected({required bool animate}) {
    if (!_controller.hasClients) return;
    final index = widget.days.indexOf(widget.selected);
    if (index < 0) return;
    final target = _physics.snapOffsetFor(_controller.position, index);
    if (animate && OrbitMotion.enabled(context)) {
      _controller.animateTo(
        target,
        duration: OrbitMotion.normal,
        curve: OrbitMotion.curve,
      );
    } else {
      _controller.jumpTo(target);
    }
  }

  void _selectDay(String day) {
    unawaited(orbitHaptic(ref, HapticFeedback.selectionClick));
    widget.onSelect(day);
  }

  @override
  Widget build(BuildContext context) {
    final rangeKey = '${widget.days.first}|${widget.days.last}';
    final busyAsync = ref.watch(planRangeProvider(rangeKey));
    final range = busyAsync.value;
    final busy = <String>{
      if (range != null)
        for (final entry in range.entries)
          if (entry.value.isNotEmpty) entry.key,
    };

    return SizedBox(
      height: OrbitSizes.planStripChipHeight,
      child: SingleChildScrollView(
        key: const Key('plan-strip-scroll'),
        controller: _controller,
        scrollDirection: Axis.horizontal,
        physics: _physics,
        child: Row(
          children: [
            for (var i = 0; i < widget.days.length; i++) ...[
              if (i > 0) const SizedBox(width: OrbitSizes.planStripGap),
              _StripChip(
                day: widget.days[i],
                selected: widget.days[i] == widget.selected,
                isToday: widget.days[i] == widget.today,
                hasItems: busy.contains(widget.days[i]),
                onTap: () => _selectDay(widget.days[i]),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// One 46x64 chip: weekday letters, day number, busy dot. Selected = accent
/// fill; today (when not selected) = ink outline.
class _StripChip extends StatelessWidget {
  const _StripChip({
    required this.day,
    required this.selected,
    required this.isToday,
    required this.hasItems,
    required this.onTap,
  });

  final String day;
  final bool selected;
  final bool isToday;
  final bool hasItems;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    final foreground = selected ? colors.onAccent : colors.ink;
    final shape = orbitShape(
      radius.card,
      side: isToday && !selected
          ? BorderSide(color: colors.ink, width: _todayBorder)
          : null,
    );

    return Semantics(
      button: true,
      selected: selected,
      label: '${planShortDay(day)}${selected ? ', selected' : ''}',
      child: Material(
        key: Key('plan-strip-$day'),
        color: selected ? colors.accent : colors.surface,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: SizedBox(
            width: OrbitSizes.planStripChipWidth,
            height: OrbitSizes.planStripChipHeight,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  planWeekdayLetters[weekdayOf(day) - 1],
                  style: text.small.copyWith(
                    color: selected ? colors.onAccent : colors.muted,
                  ),
                ),
                SizedBox(height: space.space1),
                Text(
                  planDayNumber(day),
                  style: text.cardTitle.copyWith(
                    fontWeight: FontWeight.w800,
                    color: foreground,
                  ),
                ),
                SizedBox(height: space.space1),
                Container(
                  key: Key('plan-strip-dot-$day'),
                  width: OrbitSizes.planDotSize,
                  height: OrbitSizes.planDotSize,
                  decoration: BoxDecoration(
                    color: hasItems
                        ? (selected ? colors.onAccent : colors.muted)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(
                      OrbitSizes.planDotSize / 2,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
