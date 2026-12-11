import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/orbit_theme.dart';
import '../providers/wallet_providers.dart';

/// Daily expense spend for one month as bars — pure CustomPainter,
/// no chart package (Phase 4 rule). Grows up from 0 over 250 ms `easeOut`
/// on first build; settles immediately when animations are disabled.
///
/// Days up to [pastThroughIndex] with no spend draw a 2 px stub on the
/// baseline; later days draw nothing (spec section 3: Wallet daily bars).
class SpendChart extends StatefulWidget {
  const SpendChart({
    required this.days,
    this.height = 72,
    this.barColor,
    this.pastThroughIndex,
    this.gridColor,
    super.key,
  });

  /// One value per day of the month, ascending.
  final List<DailySpend> days;

  final double height;

  /// Defaults to `context.orbitColors.ink`.
  final Color? barColor;

  /// 0-based index of the last day that has already happened (today in the
  /// current month). Null means every day has happened (a past month).
  final int? pastThroughIndex;

  /// Baseline and zero-day stub colour; defaults to `context.orbitColors.line`.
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
    final barColor = widget.barColor ?? colors.ink;
    final gridColor = widget.gridColor ?? colors.line;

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
              pastThroughIndex: widget.pastThroughIndex,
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
    required this.pastThroughIndex,
    required this.gridColor,
    required this.progress,
  });

  final List<DailySpend> days;
  final Color barColor;
  final int? pastThroughIndex;
  final Color gridColor;
  final double progress;

  /// Height of the zero-spend stub on a day that has already happened.
  static const double _stubHeight = 2;

  /// Corner radius on the top of each bar (bars sit on the baseline).
  static const Radius _barTop = Radius.circular(2);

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
    if (progress <= 0) return;

    final pastLimit = pastThroughIndex ?? days.length - 1;
    final slot = size.width / days.length;
    final barWidth = slot * 0.6;
    final barPaint = Paint()..color = barColor;
    final stubPaint = Paint()..color = gridColor;
    // Scale: the tallest bar reaches size.height - 8 (84 px on a 92 px chart).
    final maxBar = size.height - 8;

    for (var i = 0; i < days.length; i++) {
      final left = i * slot + (slot - barWidth) / 2;
      final amount = days[i].amountPaisa;
      if (amount > 0 && maxSpend > 0) {
        final h = amount / maxSpend * maxBar * progress;
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            Rect.fromLTWH(left, size.height - 1 - h, barWidth, h),
            topLeft: _barTop,
            topRight: _barTop,
          ),
          barPaint,
        );
      } else if (i <= pastLimit) {
        canvas.drawRect(
          Rect.fromLTWH(
            left,
            size.height - 1 - _stubHeight,
            barWidth,
            _stubHeight,
          ),
          stubPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_SpendChartPainter old) =>
      !listEquals(old.days, days) ||
      old.barColor != barColor ||
      old.pastThroughIndex != pastThroughIndex ||
      old.gridColor != gridColor ||
      old.progress != progress;
}
