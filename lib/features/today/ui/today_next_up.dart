import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/orbit_glyph.dart';
import '../../plan/providers/plan_providers.dart';
import '../../plan/ui/plan_format.dart' show planWeekdayName;

/// "Next up" on Today: the Plan block running now, or the next one.
///
/// Mono card: surface fill, card radius, no area colour and no border. A
/// started block stays on the card as "Now · until HH:MM" until it ends, so
/// the card never blanks out mid-block. Hidden entirely when nothing is left
/// today and in the coming 7 days. Tap switches to the Plan tab. It re-reads
/// [planNextAheadProvider] and [planNowMinuteProvider], so the line stays
/// honest while the app stays open.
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
    final lookahead = ref.watch(planNextAheadProvider).value;
    if (lookahead == null) return const SizedBox.shrink();
    final next = lookahead.occurrence;

    final nowMinute = ref.watch(planNowMinuteProvider);
    final daysAhead = lookahead.daysAhead;
    final kindEmoji = ref.watch(
      planKindEmojiForProvider(planKindKeyOf(next.kind)),
    );

    final String label;
    final String right;

    if (daysAhead == 0) {
      final left = next.endMinute - nowMinute;
      final minutesUntil = next.startMinute - nowMinute;
      label = lookahead.isRunning
          ? 'Now · until ${formatMinutes(next.endMinute)}'
          : 'Next up · ${formatMinutes(next.startMinute)}';
      right = lookahead.isRunning
          ? (left <= 1 ? '1 min left' : '$left min left')
          : (minutesUntil <= 0 ? 'now' : 'in $minutesUntil min');
    } else if (daysAhead == 1) {
      label = 'Tomorrow · ${formatMinutes(next.startMinute)}';
      right = '';
    } else if (daysAhead >= 2 && daysAhead <= 6) {
      final weekday = planWeekdayName(weekdayOf(next.day));
      label = '$weekday · ${formatMinutes(next.startMinute)}';
      right = '';
    } else {
      final weekday = planWeekdayName(weekdayOf(next.day));
      label = 'Next $weekday · ${formatMinutes(next.startMinute)}';
      right = '';
    }

    return Padding(
      padding: EdgeInsets.only(top: space.space3),
      child: Material(
        key: const Key('today-next-up'),
        color: colors.surface,
        shape: orbitShape(radius.card),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          customBorder: orbitShape(radius.card),
          onTap: () => context.go('/plan'),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: space.space4,
              vertical: space.space3 + space.space1,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        style: text.caption.copyWith(
                          color: colors.muted,
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      SizedBox(height: space.space1),
                      Row(
                        children: [
                          if (kindEmoji != null) ...[
                            OrbitGlyph(
                              icon: kindEmoji,
                              fallback: LucideIcons.square,
                              size: 14,
                            ),
                            SizedBox(width: space.space1),
                          ],
                          Expanded(
                            child: Text(
                              next.name,
                              style: text.rowTitle.copyWith(color: colors.ink),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (right.isNotEmpty) ...[
                  SizedBox(width: space.space2),
                  Text(
                    right,
                    style: text.caption.copyWith(
                      color: colors.ink,
                      fontWeight: FontWeight.w700,
                    ),
                    maxLines: 1,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
