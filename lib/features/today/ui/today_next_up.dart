import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/theme/orbit_theme.dart';
import '../../plan/providers/plan_providers.dart';

/// "Next up" on Today: the next Plan block that has not started yet.
///
/// Hidden when nothing else is planned today. Tap switches to the Plan tab.
/// It re-reads [nextUpProvider] and [planNowMinuteProvider], so the "in n
/// min" line stays honest while the app stays open.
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
    final next = ref.watch(nextUpProvider).value;
    if (next == null) return const SizedBox.shrink();

    final nowMinute = ref.watch(planNowMinuteProvider);
    final minutesUntil = next.startMinute - nowMinute;
    final right = minutesUntil <= 0 ? 'now' : 'in $minutesUntil min';

    return Padding(
      padding: EdgeInsets.only(top: space.space3),
      child: Material(
        key: const Key('today-next-up'),
        color: colors.train,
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
                    color: colors.blockTrack,
                    borderRadius: BorderRadius.circular(radius.radiusSm),
                  ),
                  child: Icon(
                    LucideIcons.calendarDays,
                    size: 20,
                    color: colors.onBlock,
                  ),
                ),
                SizedBox(width: space.space3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Next up · ${formatMinutes(next.startMinute)}',
                        style: text.caption.copyWith(
                          color: colors.onBlock,
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      SizedBox(height: space.space1),
                      Text(
                        next.name,
                        style: text.rowTitle.copyWith(color: colors.onBlock),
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
                    color: colors.onBlock,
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
