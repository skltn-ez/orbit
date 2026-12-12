import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/orbit_theme.dart';

/// The 260 px focus ring: track, optional progress arc, tick marks and the
/// centred phase / time / ends stack.
///
/// The arc is the REMAINING fraction of a timed block (the mockup's running
/// state shows more arc at the start and less as the block drains). Flowtime
/// hides the arc entirely.
class FocusRing extends StatelessWidget {
  const FocusRing({
    required this.progress,
    required this.phaseLabel,
    required this.timeText,
    this.endsText,
    this.showProgress = true,
    super.key,
  });

  /// 0..1 of the ring to paint bright.
  final double progress;

  /// Uppercase phase line above the time.
  final String phaseLabel;

  /// `MM:SS` or `M:00`.
  final String timeText;

  /// "Ends at …" or the Flowtime hint; null hides the line.
  final String? endsText;

  /// False for Flowtime, whose arc is hidden.
  final bool showProgress;

  static const double size = 260;
  static const double stroke = 12;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _FocusRingPainter(
                progress: progress.clamp(0, 1),
                showProgress: showProgress,
                trackColor: colors.surface,
                progressColor: colors.done,
                majorTickColor: colors.disabled,
                minorTickColor: colors.line,
                stroke: stroke,
              ),
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                phaseLabel.toUpperCase(),
                style: text.small.copyWith(
                  color: colors.text3,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              SizedBox(height: space.space1),
              SizedBox(
                width: size - 72,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    timeText,
                    style: text.heroNumber.copyWith(
                      color: colors.ink,
                      fontSize: 58,
                      height: 1,
                      letterSpacing: -2,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                    maxLines: 1,
                  ),
                ),
              ),
              if (endsText != null) ...[
                SizedBox(height: space.space2),
                SizedBox(
                  width: size - 72,
                  child: Text(
                    endsText!,
                    textAlign: TextAlign.center,
                    style: text.label.copyWith(
                      color: colors.text2,
                      fontWeight: FontWeight.w700,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _FocusRingPainter extends CustomPainter {
  _FocusRingPainter({
    required this.progress,
    required this.showProgress,
    required this.trackColor,
    required this.progressColor,
    required this.majorTickColor,
    required this.minorTickColor,
    required this.stroke,
  });

  final double progress;
  final bool showProgress;
  final Color trackColor;
  final Color progressColor;
  final Color majorTickColor;
  final Color minorTickColor;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = (size.shortestSide - stroke) / 2;

    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = trackColor;
    canvas.drawCircle(center, radius, track);

    if (showProgress && progress > 0) {
      final arc = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..color = progressColor;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * progress,
        false,
        arc,
      );
    }

    final major = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..color = majorTickColor;
    final minor = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = minorTickColor;
    final outer = radius - stroke / 2 - 3;
    for (var i = 0; i < 60; i++) {
      final angle = i * 2 * math.pi / 60 - math.pi / 2;
      final direction = Offset(math.cos(angle), math.sin(angle));
      final isMajor = i % 5 == 0;
      final inner = outer - (isMajor ? 7 : 4);
      canvas.drawLine(
        center + direction * inner,
        center + direction * outer,
        isMajor ? major : minor,
      );
    }
  }

  @override
  bool shouldRepaint(_FocusRingPainter old) =>
      old.progress != progress ||
      old.showProgress != showProgress ||
      old.trackColor != trackColor ||
      old.progressColor != progressColor ||
      old.majorTickColor != majorTickColor ||
      old.minorTickColor != minorTickColor ||
      old.stroke != stroke;
}
