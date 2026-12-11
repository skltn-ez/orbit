import 'package:flutter/material.dart';

import '../../../core/theme/orbit_theme.dart';
import '../engine/fuel_engine.dart';

/// Line chart for weigh-ins: faint dots for daily weights, a bold
/// [lineColor] line for the moving average. Pure CustomPainter — no chart
/// package (Phase 3 rule).
class WeightChart extends StatelessWidget {
  const WeightChart({
    required this.points,
    required this.movingAverage,
    this.height = 96,
    super.key,
  });

  /// Daily weigh-ins, ascending by day.
  final List<WeightPoint> points;

  /// Trailing moving average aligned to [points] (may contain nulls).
  final List<double?> movingAverage;

  final double height;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _WeightChartPainter(
          points: points,
          movingAverage: movingAverage,
          lineColor: colors.food,
          dotColor: colors.muted,
          gridColor: colors.hairline,
        ),
      ),
    );
  }
}

class _WeightChartPainter extends CustomPainter {
  _WeightChartPainter({
    required this.points,
    required this.movingAverage,
    required this.lineColor,
    required this.dotColor,
    required this.gridColor,
  });

  final List<WeightPoint> points;
  final List<double?> movingAverage;
  final Color lineColor;
  final Color dotColor;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;

    // Y range from the data with a little padding; single point gets a
    // small synthetic range so the dot isn't glued to an edge.
    var minG = points.first.weightGrams;
    var maxG = points.first.weightGrams;
    for (final p in points) {
      if (p.weightGrams < minG) minG = p.weightGrams;
      if (p.weightGrams > maxG) maxG = p.weightGrams;
    }
    if (minG == maxG) {
      minG -= 500;
      maxG += 500;
    } else {
      final pad = ((maxG - minG) * 0.15).round();
      minG -= pad;
      maxG += pad;
    }

    const padX = 6.0;
    const padY = 8.0;
    final innerW = size.width - padX * 2;
    final innerH = size.height - padY * 2;

    double xFor(int i) =>
        padX + (points.length == 1 ? innerW / 2 : i / (points.length - 1) * innerW);
    double yFor(int grams) =>
        padY + innerH - (grams - minG) / (maxG - minG) * innerH;

    // Faint horizontal gridlines at min/mid/max.
    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (final g in [minG, (minG + maxG) ~/ 2, maxG]) {
      final y = yFor(g);
      canvas.drawLine(Offset(padX, y), Offset(size.width - padX, y), grid);
    }

    // Daily weigh-in dots.
    final dot = Paint()..color = dotColor;
    for (var i = 0; i < points.length; i++) {
      canvas.drawCircle(Offset(xFor(i), yFor(points[i].weightGrams)), 2.5, dot);
    }

    // Moving-average line (skip leading nulls).
    final line = Paint()
      ..color = lineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path();
    var started = false;
    for (var i = 0; i < movingAverage.length && i < points.length; i++) {
      final v = i < movingAverage.length ? movingAverage[i] : null;
      if (v == null) continue;
      final grams = v.round();
      final p = Offset(xFor(i), yFor(grams));
      if (!started) {
        path.moveTo(p.dx, p.dy);
        started = true;
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    if (started) canvas.drawPath(path, line);
  }

  @override
  bool shouldRepaint(_WeightChartPainter old) =>
      old.points != points ||
      old.movingAverage != movingAverage ||
      old.lineColor != lineColor;
}

/// Tiny trend line for the Fuel weight card: one stroke in `accent`, no
/// axes. Points are spread evenly across the width, ascending by day.
class WeightSparkline extends StatelessWidget {
  const WeightSparkline({required this.points, this.height = 44, super.key});

  final List<WeightPoint> points;
  final double height;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _SparklinePainter(points: points, color: colors.accent),
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  _SparklinePainter({required this.points, required this.color});

  final List<WeightPoint> points;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    var minG = points.first.weightGrams;
    var maxG = points.first.weightGrams;
    for (final p in points) {
      if (p.weightGrams < minG) minG = p.weightGrams;
      if (p.weightGrams > maxG) maxG = p.weightGrams;
    }
    // Flat series sits mid-height instead of dividing by zero.
    final range = maxG == minG ? 1 : maxG - minG;

    const inset = 2.0; // keeps round caps inside the box
    final innerW = size.width - inset * 2;
    final innerH = size.height - inset * 2;
    final path = Path();
    for (var i = 0; i < points.length; i++) {
      final x = inset + i / (points.length - 1) * innerW;
      final y = maxG == minG
          ? size.height / 2
          : inset + innerH - (points[i].weightGrams - minG) / range * innerH;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_SparklinePainter old) =>
      old.points != points || old.color != color;
}
