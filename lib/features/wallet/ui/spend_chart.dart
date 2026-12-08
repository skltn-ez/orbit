import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/orbit_theme.dart';
import '../providers/wallet_providers.dart';

/// Daily expense spend for one month as bars — pure CustomPainter,
/// no chart package (Phase 4 rule). Grows up from 0 over 250 ms `easeOut`
/// on first build; settles immediately when animations are disabled.
class SpendChart extends StatefulWidget {
  const SpendChart({
    required this.days,
    this.height = 72,
    this.barColor,
    this.highlightIndex,
    this.highlightColor,
    this.gridColor,
    super.key,
  });

  /// One value per day of the month, ascending.
  final List<DailySpend> days;

  final double height;

  /// Defaults to `context.orbitColors.money`.
  final Color? barColor;

  /// Optional 0-based index of the day to highlight (e.g. today).
  final int? highlightIndex;

  /// Colour of the highlighted bar; defaults to [barColor] at full opacity.
  final Color? highlightColor;

  /// Baseline colour; defaults to `context.orbitColors.hairline`.
  final Color? gridColor;

  @override
  State<SpendChart> createState() => _SpendChartState();
}

class _SpendChartState extends State<SpendChart>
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
      if (disableAnimations) {
        _controller.duration = Duration.zero;
        _controller.value = 1.0;
      } else {
        _controller.duration = _animDuration;
        _controller.forward(from: 0);
      }
    } else if (disableAnimations && _controller.value < 1.0) {
      _controller.duration = Duration.zero;
      _controller.value = 1.0;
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
    final barColor = widget.barColor ?? colors.money;
    final highlightColor = widget.highlightColor ?? barColor.withValues(alpha: 1);
    final gridColor = widget.gridColor ?? colors.hairline;

    return SizedBox(
      height: widget.height,
      width: double.infinity,
      child: AnimatedBuilder(
        animation: _progress,
        builder: (context, _) {
          return CustomPaint(
            painter: _SpendChartPainter(
              days: widget.days,
              barColor: barColor,
              highlightIndex: widget.highlightIndex,
              highlightColor: highlightColor,
              gridColor: gridColor,
              progress: _progress.value,
            ),
          );
        },
      ),
    );
  }
}

class _SpendChartPainter extends CustomPainter {
  _SpendChartPainter({
    required this.days,
    required this.barColor,
    required this.highlightIndex,
    required this.highlightColor,
    required this.gridColor,
    required this.progress,
  });

  final List<DailySpend> days;
  final Color barColor;
  final int? highlightIndex;
  final Color highlightColor;
  final Color gridColor;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (days.isEmpty) return;
    var maxSpend = 0;
    for (final d in days) {
      if (d.amountPaisa > maxSpend) maxSpend = d.amountPaisa;
    }
    final baselineY = size.height - 1;
    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, baselineY), Offset(size.width, baselineY), grid);
    if (maxSpend == 0 || progress <= 0) return;

    final slot = size.width / days.length;
    final barWidth = slot * 0.6;
    final regularPaint = Paint()..color = barColor;
    final highlightPaint = Paint()..color = highlightColor;

    for (var i = 0; i < days.length; i++) {
      final h = days[i].amountPaisa / maxSpend * (size.height - 4) * progress;
      if (h <= 0) continue;
      final left = i * slot + (slot - barWidth) / 2;
      final isHighlighted = highlightIndex != null && i == highlightIndex;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left, size.height - 1 - h, barWidth, h),
          const Radius.circular(2),
        ),
        isHighlighted ? highlightPaint : regularPaint,
      );
    }
  }

  @override
  bool shouldRepaint(_SpendChartPainter old) =>
      !listEquals(old.days, days) ||
      old.barColor != barColor ||
      old.highlightIndex != highlightIndex ||
      old.highlightColor != highlightColor ||
      old.gridColor != gridColor ||
      old.progress != progress;
}
