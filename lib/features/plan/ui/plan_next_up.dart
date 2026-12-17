import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/theme/orbit_sizes.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/orbit_card.dart';
import '../providers/plan_providers.dart';
import 'plan_format.dart';

/// "Next up" — the block running right now, or the next one that has not
/// started yet.
///
/// Reads [planNowUpProvider] directly so the Plan tab, the Today card and a
/// Coach card can never disagree about what is next — a running block shows
/// "Now · … until HH:MM" instead of falling through to "Nothing left today".
class PlanNextUpCard extends ConsumerWidget {
  const PlanNextUpCard({this.cardKey, super.key});

  final Key? cardKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final upAsync = ref.watch(planNowUpProvider);

    final up = upAsync.value;
    final label = !upAsync.hasValue
        ? 'Next up · …'
        : up == null
        ? 'Nothing left today'
        : up.isRunning
        ? 'Now · ${up.occurrence.name} until '
              '${formatMinutes(up.occurrence.endMinute)}'
        : 'Next up · ${up.occurrence.name} '
              '${formatMinutes(up.occurrence.startMinute)}';

    return OrbitCard(
      key: cardKey ?? const Key('plan-next-up'),
      child: Row(
        children: [
          Icon(LucideIcons.clock, size: OrbitSizes.iconMedium, color: colors.train),
          SizedBox(width: space.space2),
          Expanded(
            child: Text(label, style: text.body.copyWith(color: colors.ink)),
          ),
        ],
      ),
    );
  }
}

/// Minutes before a block starts over which the countdown ring fills: 60 or
/// more minutes away is a full ring, and the arc drains to empty at the start.
const int planCountdownWindow = 60;

const double _ringSize = 76;
const double _ringStroke = 7;

/// Share of the countdown ring to fill, 0..1.
///
/// Running block: elapsed share of the block. Upcoming block: minutes left
/// over [planCountdownWindow], capped at 1, so 30 minutes away is half.
double planCountdownFraction({
  required bool running,
  required int startMinute,
  required int endMinute,
  required int nowMinute,
}) {
  final double share;
  if (running) {
    final length = math.max(1, endMinute - startMinute);
    share = (nowMinute - startMinute) / length;
  } else {
    share = (startMinute - nowMinute) / planCountdownWindow;
  }
  return share.clamp(0.0, 1.0).toDouble();
}

/// The Plan tab's "Next up" hero: name, time and place of the running or next
/// block, with a countdown ring on the right. Shown on the Day view for today.
class PlanNextUpHero extends ConsumerWidget {
  const PlanNextUpHero({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final upAsync = ref.watch(planNowUpProvider);
    if (!upAsync.hasValue) return const SizedBox.shrink();

    final up = upAsync.value;
    final muted = text.label.copyWith(color: colors.muted);

    if (up == null) {
      return OrbitCard(
        key: const Key('plan-next-up'),
        borderRadius: radius.hero,
        padding: EdgeInsets.symmetric(
          horizontal: space.space5,
          vertical: space.space4,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Next up', style: muted),
            SizedBox(height: space.space1),
            Text(
              'Nothing left today',
              style: text.cardTitle.copyWith(color: colors.ink),
            ),
          ],
        ),
      );
    }

    final occurrence = up.occurrence;
    final nowMinute = ref.watch(planNowMinuteProvider);
    final running = up.isRunning;
    final remaining = running
        ? occurrence.endMinute - nowMinute
        : occurrence.startMinute - nowMinute;
    final place = occurrence.location;
    final detail = planTimeRange(occurrence.startMinute, occurrence.endMinute);

    return OrbitCard(
      key: const Key('plan-next-up'),
      borderRadius: radius.hero,
      padding: EdgeInsets.symmetric(
        horizontal: space.space5,
        vertical: space.space4,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(running ? 'Now' : 'Next up', style: muted),
                SizedBox(height: space.space1),
                Text(
                  occurrence.name,
                  style: text.pageTitle.copyWith(color: colors.ink),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                SizedBox(height: space.space1),
                Text(
                  place == null || place.isEmpty ? detail : '$detail · $place',
                  style: muted.copyWith(fontWeight: FontWeight.w600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          SizedBox(width: space.space3),
          PlanCountdownRing(
            fraction: planCountdownFraction(
              running: running,
              startMinute: occurrence.startMinute,
              endMinute: occurrence.endMinute,
              nowMinute: nowMinute,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  running ? 'left' : 'in',
                  style: text.small.copyWith(color: colors.muted),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    planRemaining(remaining),
                    style: text.rowTitle.copyWith(color: colors.ink),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A 76 px ring: a `line` track with a `done` arc filled to [fraction].
/// [child] sits in the centre.
class PlanCountdownRing extends StatelessWidget {
  const PlanCountdownRing({
    required this.fraction,
    required this.child,
    super.key,
  });

  final double fraction;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;

    return SizedBox(
      width: _ringSize,
      height: _ringSize,
      child: CustomPaint(
        painter: _RingPainter(
          fraction: fraction,
          track: colors.line,
          arc: colors.done,
        ),
        child: Padding(
          padding: const EdgeInsets.all(_ringStroke),
          child: Center(child: child),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.fraction,
    required this.track,
    required this.arc,
  });

  final double fraction;
  final Color track;
  final Color arc;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(_ringStroke / 2);
    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _ringStroke
      ..color = track;
    canvas.drawArc(rect, 0, 2 * math.pi, false, trackPaint);
    if (fraction <= 0) return;
    final arcPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _ringStroke
      ..color = arc;
    canvas.drawArc(rect, -math.pi / 2, 2 * math.pi * fraction, false, arcPaint);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.fraction != fraction || old.track != track || old.arc != arc;
}
