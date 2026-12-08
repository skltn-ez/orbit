import 'package:flutter/material.dart';

import '../../../core/theme/orbit_theme.dart';
import '../providers/wallet_providers.dart';

/// Daily expense spend for one month as green bars — pure CustomPainter,
/// no chart package (Phase 4 rule).
class SpendChart extends StatelessWidget {
  const SpendChart({required this.days, this.height = 72, super.key});

  /// One value per day of the month, ascending.
  final List<DailySpend> days;

  final double height;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _SpendChartPainter(
          days: days,
          barColor: colors.money,
          gridColor: colors.hairline,
        ),
      ),
    );
  }
}

class _SpendChartPainter extends CustomPainter {
  _SpendChartPainter({
    required this.days,
    required this.barColor,
    required this.gridColor,
  });

  final List<DailySpend> days;
  final Color barColor;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (days.isEmpty) return;
    var maxSpend = 0;
    for (final d in days) {
      if (d.amountPaisa > maxSpend) maxSpend = d.amountPaisa;
    }
    // Baseline + two faint gridlines even when everything is zero.
    final baselineY = size.height - 1;
    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, baselineY), Offset(size.width, baselineY), grid);
    if (maxSpend == 0) return;

    final slot = size.width / days.length;
    final barWidth = slot * 0.6;
    final bar = Paint()..color = barColor;
    for (var i = 0; i < days.length; i++) {
      final h = days[i].amountPaisa / maxSpend * (size.height - 4);
      if (h <= 0) continue;
      final left = i * slot + (slot - barWidth) / 2;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left, size.height - 1 - h, barWidth, h),
          const Radius.circular(1.5),
        ),
        bar,
      );
    }
  }

  @override
  bool shouldRepaint(_SpendChartPainter old) =>
      old.days != days || old.barColor != barColor;
}
