import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/theme/orbit_sizes.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/animated_number.dart';
import '../providers/today_providers.dart';

/// Today's hero card (Mono): the habit counts for today, the best current
/// streak and a progress ring. When every scheduled habit is done the card
/// flips to the `done` colour. With no habits it becomes the welcome card and
/// the dashed "Add your first habit" card.
///
/// The 7-day strip is not drawn any more (the spec drops it from the hero).
/// [TodayHero.days] is still computed by the provider.
class TodayHeroCard extends StatelessWidget {
  const TodayHeroCard({
    required this.hero,
    this.today,
    this.onAddHabit,
    super.key,
  });

  /// The hero data. When [TodayHero.scheduled] is 0 the block shows the
  /// empty state instead of numbers.
  final TodayHero hero;

  /// Today's 'YYYY-MM-DD'. Kept for the call site; the hero no longer draws
  /// the strip that used it.
  final String? today;

  /// Opens the new-habit form (empty state only).
  final VoidCallback? onAddHabit;

  /// Progress ring geometry (mockup: 58 px box, 24 px radius, 6 px stroke).
  static const double ringSize = OrbitSizes.heroRing;
  static const double ringRadius = 24;
  static const double ringStroke = 6;

  /// Ring fill animation length. Snaps when the platform disables animations.
  static const Duration ringDuration = Duration(milliseconds: 400);

  /// Check disc size on the all-done card (mockup: 64 px).
  static const double checkDisc = 64;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    if (hero.scheduled == 0) {
      return Column(
        key: const Key('today-hero'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const _WelcomeCard(),
          SizedBox(height: space.space3),
          _AddFirstHabitCard(onTap: onAddHabit),
        ],
      );
    }

    final allDone = hero.done >= hero.scheduled;
    final streakText = hero.bestStreak > 0
        ? '${hero.bestStreak} day streak'
        : null;

    if (allDone) {
      return Container(
        key: const Key('today-hero'),
        width: double.infinity,
        padding: EdgeInsets.symmetric(
          horizontal: OrbitSizes.heroPadH,
          vertical: OrbitSizes.heroPadV,
        ),
        decoration: ShapeDecoration(
          color: colors.done,
          shape: orbitShape(radius.hero),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Habits today',
                    style: text.label.copyWith(
                      color: colors.onAccent.withValues(alpha: 0.7),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'All done',
                      style: text.screenTitle.copyWith(color: colors.onAccent),
                      maxLines: 1,
                    ),
                  ),
                  Text(
                    '${hero.done} of ${hero.scheduled}',
                    style: text.label.copyWith(color: colors.onAccent),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (hero.bestStreak > 0)
                    Text(
                      'streak now ${hero.bestStreak} days',
                      style: text.label.copyWith(color: colors.onAccent),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            SizedBox(width: space.space4),
            Container(
              width: checkDisc,
              height: checkDisc,
              decoration: BoxDecoration(
                color: colors.onAccent,
                shape: BoxShape.circle,
              ),
              child: Icon(LucideIcons.check, size: 30, color: colors.done),
            ),
          ],
        ),
      );
    }

    return Container(
      key: const Key('today-hero'),
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: OrbitSizes.heroPadH,
        vertical: OrbitSizes.heroPadV,
      ),
      decoration: ShapeDecoration(
        color: colors.surface,
        shape: orbitShape(radius.hero),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Habits today',
                  style: text.label.copyWith(color: colors.text2),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                SizedBox(height: space.space1),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: AnimatedNumber(
                          value: hero.done,
                          format: (v) => '${v.round()} of ${hero.scheduled}',
                          style: text.heroNumber.copyWith(
                            color: colors.ink,
                            fontSize: OrbitSizes.heroCount,
                          ),
                          maxLines: 1,
                        ),
                      ),
                    ),
                    SizedBox(width: space.space2),
                    Flexible(
                      child: Padding(
                        padding: EdgeInsets.only(bottom: space.space1),
                        child: Text(
                          hero.caption,
                          style: text.caption.copyWith(color: colors.text2),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                ),
                if (streakText != null) ...[
                  SizedBox(height: space.space2),
                  Row(
                    children: [
                      Icon(LucideIcons.flame, size: 15, color: colors.done),
                      SizedBox(width: space.space1),
                      Flexible(
                        child: Text(
                          streakText,
                          style: text.label.copyWith(color: colors.ink),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          SizedBox(width: space.space4),
          _ProgressRing(
            fraction: hero.done / hero.scheduled,
            fill: colors.done,
            track: colors.line,
            labelStyle: text.cardTitle.copyWith(color: colors.ink),
          ),
        ],
      ),
    );
  }
}

/// Circular progress: a `line` track, a `done` arc and the percentage.
class _ProgressRing extends StatelessWidget {
  const _ProgressRing({
    required this.fraction,
    required this.fill,
    required this.track,
    required this.labelStyle,
  });

  final double fraction;
  final Color fill;
  final Color track;
  final TextStyle labelStyle;

  @override
  Widget build(BuildContext context) {
    final target = fraction.clamp(0.0, 1.0);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return SizedBox(
      width: TodayHeroCard.ringSize,
      height: TodayHeroCard.ringSize,
      child: Stack(
        alignment: Alignment.center,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: target),
            duration: reduceMotion ? Duration.zero : TodayHeroCard.ringDuration,
            curve: Curves.easeOut,
            builder: (context, value, _) => CustomPaint(
              size: const Size.square(TodayHeroCard.ringSize),
              painter: _RingPainter(fraction: value, fill: fill, track: track),
            ),
          ),
          Text('${(target * 100).round()}%', style: labelStyle),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.fraction,
    required this.fill,
    required this.track,
  });

  final double fraction;
  final Color fill;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    const radius = TodayHeroCard.ringRadius;

    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = TodayHeroCard.ringStroke
      ..color = track;
    canvas.drawCircle(center, radius, trackPaint);

    if (fraction <= 0) return;
    final arcPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = TodayHeroCard.ringStroke
      ..strokeCap = StrokeCap.round
      ..color = fill;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * fraction,
      false,
      arcPaint,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.fraction != fraction || old.fill != fill || old.track != track;
}

/// The welcome card shown to a user with no habits yet.
class _WelcomeCard extends StatelessWidget {
  const _WelcomeCard();

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(space.space5),
      decoration: ShapeDecoration(
        color: colors.surface,
        shape: orbitShape(radius.hero),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Welcome to Orbit',
            style: text.label.copyWith(color: colors.text2),
          ),
          SizedBox(height: space.space1),
          Text(
            'Your day starts here',
            style: text.sheetTitle.copyWith(color: colors.ink),
          ),
          SizedBox(height: space.space1),
          Text(
            'Add a habit, log a meal or an expense, and Today fills in.',
            style: text.bodyStrong.copyWith(color: colors.text2),
          ),
        ],
      ),
    );
  }
}

/// The dashed "Add your first habit" card. Calls [onTap] when tapped.
class _AddFirstHabitCard extends StatelessWidget {
  const _AddFirstHabitCard({this.onTap});

  final VoidCallback? onTap;

  /// Card height from the mockup.
  static const double height = 120;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final shape = orbitShape(context.orbitRadius.card);

    return SizedBox(
      height: height,
      child: CustomPaint(
        painter: _DashedBorderPainter(color: colors.line, shape: shape),
        child: InkWell(
          key: const Key('today-add-first-habit'),
          customBorder: shape,
          onTap: onTap,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Add your first habit',
                  style: text.cardTitle.copyWith(color: colors.ink),
                ),
                SizedBox(height: space.space1),
                Text(
                  'Start with one you already almost do',
                  style: text.caption.copyWith(color: colors.text2),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Draws a dashed outline along [shape] (squircle-consistent, no package).
class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({required this.color, required this.shape});

  final Color color;
  final ShapeBorder shape;

  static const double strokeWidth = 1.5;
  static const double dash = 6;
  static const double gap = 5;

  @override
  void paint(Canvas canvas, Size size) {
    final inset = strokeWidth / 2;
    final bounds = Rect.fromLTWH(
      inset,
      inset,
      size.width - strokeWidth,
      size.height - strokeWidth,
    );
    final path = shape.getOuterPath(bounds);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..color = color;

    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final end = math.min(distance + dash, metric.length);
        canvas.drawPath(metric.extractPath(distance, end), paint);
        distance += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter old) =>
      old.color != color || old.shape != shape;
}
