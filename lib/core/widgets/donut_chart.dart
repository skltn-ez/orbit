import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../theme/orbit_colors.dart';
import '../theme/orbit_text.dart';
import '../theme/orbit_theme.dart';

/// One slice of a [DonutChart].
@immutable
class DonutSegment {
  const DonutSegment({required this.value, required this.color});

  final double value;
  final Color color;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DonutSegment && value == other.value && color == other.color;

  @override
  int get hashCode => Object.hash(value, color);
}

/// Pure `CustomPainter` ring chart with rounded segment caps and a centered
/// label. Sweeps in over 250 ms `easeOut` on first build and when [segments]
/// changes; settles immediately when [MediaQuery.disableAnimationsOf] is true.
class DonutChart extends StatefulWidget {
  const DonutChart({
    required this.segments,
    required this.centerLabel,
    this.size = 176,
    this.strokeWidth = 24,
    this.gap = 6,
    this.showPercentages = false,
    this.trackColor,
    this.centerCaption,
    super.key,
  });

  final List<DonutSegment> segments;
  final String centerLabel;
  final double size;
  final double strokeWidth;

  /// Desired visual gap in logical pixels between adjacent rounded caps.
  final double gap;

  /// When true, draws small surface percentage badges on segments >= 8%.
  final bool showPercentages;

  /// Colour of the full ring drawn behind the segments. Null keeps the
  /// default `hairline` track.
  final Color? trackColor;

  /// Optional small line drawn above [centerLabel] in the centre (e.g.
  /// "Total"). Null draws [centerLabel] alone.
  final String? centerCaption;

  @override
  State<DonutChart> createState() => _DonutChartState();
}

class _DonutChartState extends State<DonutChart>
    with SingleTickerProviderStateMixin {
  static const _animDuration = Duration(milliseconds: 250);

  late final AnimationController _controller;
  late final Animation<double> _progress;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: _animDuration);
    _progress = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    if (!_initialized) {
      _initialized = true;
      _syncAnimation(disableAnimations: disableAnimations, restart: true);
    } else if (disableAnimations && _controller.value < 1.0) {
      _controller.duration = Duration.zero;
      _controller.value = 1.0;
    }
  }

  @override
  void didUpdateWidget(DonutChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(oldWidget.segments, widget.segments)) {
      _syncAnimation(
        disableAnimations: MediaQuery.disableAnimationsOf(context),
        restart: true,
      );
    }
  }

  void _syncAnimation({
    required bool disableAnimations,
    required bool restart,
  }) {
    if (disableAnimations) {
      _controller.duration = Duration.zero;
      _controller.value = 1.0;
    } else {
      _controller.duration = _animDuration;
      if (restart) {
        _controller.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final positive = [
      for (final s in widget.segments)
        if (s.value > 0) s,
    ];
    final total = positive.fold<double>(0, (sum, s) => sum + s.value);
    final innerDiameter = math.max(
      0.0,
      widget.size - widget.strokeWidth * 2 - space.space3 * 2,
    );

    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _progress,
        builder: (context, child) {
          return Stack(
            alignment: Alignment.center,
            children: [
              CustomPaint(
                size: Size.square(widget.size),
                painter: _DonutPainter(
                  segments: positive,
                  total: total,
                  strokeWidth: widget.strokeWidth,
                  gap: widget.gap,
                  progress: _progress.value,
                  trackColor: widget.trackColor ?? colors.hairline,
                ),
              ),
              if (widget.showPercentages && total > 0 && _progress.value >= 1.0)
                ..._buildBadges(context, positive, total),
              child!,
            ],
          );
        },
        child: SizedBox(
          width: innerDiameter,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: _centerText(text, colors),
          ),
        ),
      ),
    );
  }

  Widget _centerText(OrbitText text, OrbitColors colors) {
    final value = Text(
      widget.centerLabel,
      style: text.blockNumber.copyWith(color: colors.ink),
      textAlign: TextAlign.center,
      maxLines: 1,
    );
    final caption = widget.centerCaption;
    if (caption == null) return value;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          caption,
          style: text.labelS.copyWith(color: colors.text2),
          textAlign: TextAlign.center,
          maxLines: 1,
        ),
        value,
      ],
    );
  }

  List<Widget> _buildBadges(
    BuildContext context,
    List<DonutSegment> positive,
    double total,
  ) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = (widget.size - widget.strokeWidth) / 2;
    if (radius <= 0) return const [];

    final layout = _computeArcs(
      segments: positive,
      total: total,
      radius: radius,
      strokeWidth: widget.strokeWidth,
      gap: widget.gap,
    );

    final badges = <Widget>[];
    final center = widget.size / 2;
    for (final arc in layout) {
      final share = arc.segment.value / total;
      if (share < 0.08) continue;
      final midAngle = arc.startAngle + arc.sweepAngle / 2;
      final cx = center + radius * math.cos(midAngle);
      final cy = center + radius * math.sin(midAngle);
      final pct = '${(share * 100).round()}%';

      // Position badge centered at (cx, cy).
      badges.add(
        Positioned(
          left: cx - 18,
          top: cy - 11,
          width: 36,
          height: 22,
          child: Center(
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: space.space1,
                vertical: 2,
              ),
              decoration: ShapeDecoration(
                color: colors.surface,
                shape: orbitShape(
                  context.orbitRadius.chip,
                  side: BorderSide(color: colors.line),
                ),
              ),
              child: Text(
                pct,
                style: text.navLabel.copyWith(color: colors.ink),
                maxLines: 1,
              ),
            ),
          ),
        ),
      );
    }
    return badges;
  }
}

class _ArcPlacement {
  const _ArcPlacement({
    required this.segment,
    required this.startAngle,
    required this.sweepAngle,
  });

  final DonutSegment segment;
  final double startAngle;
  final double sweepAngle;
}

List<_ArcPlacement> _computeArcs({
  required List<DonutSegment> segments,
  required double total,
  required double radius,
  required double strokeWidth,
  required double gap,
}) {
  if (segments.isEmpty || total <= 0 || radius <= 0) return const [];

  const fullCircle = math.pi * 2;
  if (segments.length == 1) {
    return [
      _ArcPlacement(
        segment: segments.first,
        startAngle: -math.pi / 2,
        sweepAngle: fullCircle,
      ),
    ];
  }

  // Round caps protrude strokeWidth / 2 on each end; reserve cap + gap so
  // adjacent caps remain separated by ~gap logical pixels.
  final desiredBoundary = (strokeWidth + gap) / radius;
  final maxTotalBoundary = fullCircle * 0.45;
  final boundary = math.min(
    desiredBoundary,
    maxTotalBoundary / segments.length,
  );
  final drawableCircle = fullCircle - boundary * segments.length;

  final placements = <_ArcPlacement>[];
  var cursor = -math.pi / 2 + boundary / 2;
  for (final seg in segments) {
    final sweep = math.max(0.001, (seg.value / total) * drawableCircle);
    placements.add(
      _ArcPlacement(segment: seg, startAngle: cursor, sweepAngle: sweep),
    );
    cursor += sweep + boundary;
  }
  return placements;
}

class _DonutPainter extends CustomPainter {
  _DonutPainter({
    required this.segments,
    required this.total,
    required this.strokeWidth,
    required this.gap,
    required this.progress,
    required this.trackColor,
  });

  final List<DonutSegment> segments;
  final double total;
  final double strokeWidth;
  final double gap;
  final double progress;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    if (radius <= 0) return;

    final center = Offset(size.width / 2, size.height / 2);
    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawCircle(center, radius, trackPaint);

    if (segments.isEmpty || total <= 0 || progress <= 0) return;

    final arcs = _computeArcs(
      segments: segments,
      total: total,
      radius: radius,
      strokeWidth: strokeWidth,
      gap: gap,
    );
    final rect = Rect.fromCircle(center: center, radius: radius);

    if (arcs.length == 1 && progress >= 1.0) {
      final paint = Paint()
        ..color = arcs.first.segment.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth;
      canvas.drawCircle(center, radius, paint);
      return;
    }

    final maxEndAngle = -math.pi / 2 + math.pi * 2 * progress.clamp(0.0, 1.0);
    for (final arc in arcs) {
      if (arc.startAngle >= maxEndAngle) break;
      final remainingSweep = maxEndAngle - arc.startAngle;
      final sweep = math.min(arc.sweepAngle, remainingSweep);
      if (sweep <= 0) continue;
      final paint = Paint()
        ..color = arc.segment.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(rect, arc.startAngle, sweep, false, paint);
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) =>
      !listEquals(old.segments, segments) ||
      old.total != total ||
      old.strokeWidth != strokeWidth ||
      old.gap != gap ||
      old.progress != progress ||
      old.trackColor != trackColor;
}
