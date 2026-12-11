import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/theme/orbit_theme.dart';
import '../../plan/providers/plan_providers.dart';

/// "Next up" on Today: the Plan block running now, or the next one.
///
/// A started block stays on the card as "Now · until HH:MM" until it ends, so
/// the card never blanks out mid-block. Hidden when nothing is left today.
/// Tap switches to the Plan tab. It re-reads [planNowUpProvider] and
/// [planNowMinuteProvider], so the line stays honest while the app stays open.
class TodayNextUpCard extends ConsumerWidget {
  const TodayNextUpCard({super.key});

  /// Gap above the card (the card hides itself, so the gap lives here).
  static const double topGap = 10;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final up = ref.watch(planNowUpProvider).value;
    if (up == null) return const SizedBox.shrink();
    final next = up.occurrence;

    final nowMinute = ref.watch(planNowMinuteProvider);
    final minutesUntil = next.startMinute - nowMinute;
    final left = next.endMinute - nowMinute;
    final label = up.isRunning
        ? 'Now · until ${formatMinutes(next.endMinute)}'
        : 'Next up · ${formatMinutes(next.startMinute)}';
    final right = up.isRunning
        ? (left <= 1 ? '1 min left' : '$left min left')
        : (minutesUntil <= 0 ? 'now' : 'in $minutesUntil min');

    return Padding(
      padding: EdgeInsets.only(top: space.space3),
      child: Material(
        key: const Key('today-next-up'),
        color: colors.blockFill(colors.train),
        borderRadius: BorderRadius.circular(radius.radiusMd),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.go('/plan'),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: space.space4,
              vertical: space.space3 + space.space1,
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: colors
                        .onBlockFill(colors.train)
                        .withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(radius.radiusSm),
                  ),
                  child: Icon(
                    LucideIcons.calendarDays,
                    size: 20,
                    color: colors.onBlockFill(colors.train),
                  ),
                ),
                SizedBox(width: space.space3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        style: text.caption.copyWith(
                          color: colors.onBlockFill(colors.train),
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      SizedBox(height: space.space1),
                      Text(
                        next.name,
                        style: text.rowTitle.copyWith(
                          color: colors.onBlockFill(colors.train),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                SizedBox(width: space.space2),
                Text(
                  right,
                  style: text.caption.copyWith(
                    color: colors.onBlockFill(colors.train),
                    fontWeight: FontWeight.w700,
                  ),
                  maxLines: 1,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
