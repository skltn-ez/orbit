import 'package:flutter/material.dart';

import '../../../core/theme/orbit_theme.dart';
import '../engine/fuel_engine.dart';

/// Weight history chart: a thin daily line in `text3` and the 7-day average
/// in `ink` (values file: 1.5 and 2.5 strokes), over three gridlines in
/// `surface2`. Pure CustomPainter, no chart package.
class WeightChart extends StatelessWidget {
  const WeightChart({
    required this.points,
    required this.movingAverage,
    this.height = 170,
    super.key,
  });

  /// Daily weigh-ins, ascending by day.
  final List<WeightPoint> points;

  /// 7-day average aligned to [points] (may contain nulls).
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
          averageColor: colors.ink,
          dailyColor: colors.text3,
          gridColor: colors.surface2,
        ),
      ),
    );
  }
}

class _WeightChartPainter extends CustomPainter {
  _WeightChartPainter({
    required this.points,
    required this.movingAverage,
    required this.averageColor,
    required this.dailyColor,
    required this.gridColor,
  });

  final List<WeightPoint> points;
  final List<double?> movingAverage;
  final Color averageColor;
  final Color dailyColor;
  final Color gridColor;

  /// Gridline positions on the 170 px reference chart (values file).
  static const _gridY = [10.0, 85.0, 160.0];
  static const _referenceHeight = 170.0;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;

    // Y range from the data with a little padding; a single point or a flat
    // series gets a small synthetic range so it isn't glued to an edge.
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

    double xFor(int i) => points.length == 1
        ? padX + innerW / 2
        : padX + i / (points.length - 1) * innerW;
    double yFor(num grams) =>
        padY + innerH - (grams - minG) / (maxG - minG) * innerH;

    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (final gy in _gridY) {
      final y = gy / _referenceHeight * size.height;
      canvas.drawLine(Offset(padX, y), Offset(size.width - padX, y), grid);
    }

    // Daily weigh-ins as a thin line; a lone point is a dot.
    final daily = Paint()
      ..color = dailyColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeJoin = StrokeJoin.round;
    if (points.length == 1) {
      canvas.drawCircle(
        Offset(xFor(0), yFor(points.first.weightGrams)),
        2.5,
        Paint()..color = dailyColor,
      );
    } else {
      final dailyPath = Path();
      for (var i = 0; i < points.length; i++) {
        final p = Offset(xFor(i), yFor(points[i].weightGrams));
        if (i == 0) {
          dailyPath.moveTo(p.dx, p.dy);
        } else {
          dailyPath.lineTo(p.dx, p.dy);
        }
      }
      canvas.drawPath(dailyPath, daily);
    }

    // 7-day average (skip leading nulls).
    final line = Paint()
      ..color = averageColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path();
    var started = false;
    for (var i = 0; i < movingAverage.length && i < points.length; i++) {
      final v = movingAverage[i];
      if (v == null) continue;
      final p = Offset(xFor(i), yFor(v));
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
      old.averageColor != averageColor ||
      old.dailyColor != dailyColor ||
      old.gridColor != gridColor;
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
