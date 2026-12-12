import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/prefs/prefs_providers.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/orbit_glyph.dart';
import '../providers/plan_providers.dart';
import 'plan_format.dart';

const double _pastOpacity = 0.45;
const double _todayBorder = 1.5;
const double _timeColumnWidth = 42;

/// Week view: seven day cards in Week starts order for the week containing
/// [weekAnchor], each listing that day's blocks. Tapping a card opens that
/// day in Day view.
class PlanWeekView extends ConsumerWidget {
  const PlanWeekView({
    required this.weekAnchor,
    required this.today,
    required this.onSelectDay,
    required this.onEdit,
    super.key,
  });

  /// Any day key of the shown week.
  final String weekAnchor;
  final String today;
  final ValueChanged<String> onSelectDay;
  final ValueChanged<PlanOccurrence> onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final firstWeekday = ref.watch(weekStartWeekdayProvider);
    final weekAsync = ref.watch(weekPlanProvider(weekAnchor));
    final nowMinute = ref.watch(planNowMinuteProvider);
    final days = weekDayKeys(weekAnchor, firstWeekday: firstWeekday);

    return weekAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Text('$e', style: text.body.copyWith(color: colors.muted)),
      ),
      data: (occurrences) {
        final byDay = <String, List<PlanOccurrence>>{};
        for (final day in days) {
          byDay[day] = [];
        }
        for (final occurrence in occurrences) {
          byDay[occurrence.day]?.add(occurrence);
        }

        return ListView(
          padding: EdgeInsets.only(bottom: space.space4),
          children: [
            for (final day in days) ...[
              _WeekDayCard(
                day: day,
                today: today,
                nowMinute: nowMinute,
                occurrences: byDay[day] ?? const [],
                onSelectDay: onSelectDay,
                onEdit: onEdit,
              ),
              SizedBox(height: space.space3),
            ],
          ],
        );
      },
    );
  }
}

class _WeekDayCard extends StatelessWidget {
  const _WeekDayCard({
    required this.day,
    required this.today,
    required this.nowMinute,
    required this.occurrences,
    required this.onSelectDay,
    required this.onEdit,
  });

  final String day;
  final String today;
  final int nowMinute;
  final List<PlanOccurrence> occurrences;
  final ValueChanged<String> onSelectDay;
  final ValueChanged<PlanOccurrence> onEdit;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final isToday = day == today;
    final shape = orbitShape(
      radius.card,
      side: isToday
          ? BorderSide(color: colors.line, width: _todayBorder)
          : null,
    );

    return Material(
      key: Key('plan-week-day-$day'),
      color: colors.surface,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        customBorder: shape,
        onTap: () => onSelectDay(day),
        child: Padding(
          padding: EdgeInsets.all(space.space3 + space.space1),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      planShortDay(day),
                      style: text.rowTitle.copyWith(
                        color: colors.ink,
                        fontWeight: FontWeight.w800,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (isToday) ...[
                    SizedBox(width: space.space2),
                    const _TodayPill(),
                  ],
                  const Spacer(),
                  Flexible(
                    child: Text(
                      planItemCount(occurrences.length),
                      style: text.caption.copyWith(color: colors.muted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              if (occurrences.isEmpty)
                Padding(
                  padding: EdgeInsets.only(top: space.space1),
                  child: Text(
                    'Free',
                    style: text.body.copyWith(color: colors.muted),
                  ),
                )
              else
                for (final occurrence in occurrences)
                  _WeekItemLine(
                    occurrence: occurrence,
                    state: planItemState(
                      occurrence,
                      today: today,
                      nowMinute: nowMinute,
                    ),
                    onTap: () => onEdit(occurrence),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TodayPill extends StatelessWidget {
  const _TodayPill();

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: space.space2,
        vertical: space.space1 / 2,
      ),
      decoration: BoxDecoration(
        color: colors.ink,
        borderRadius: BorderRadius.circular(radius.segment),
      ),
      child: Text(
        'TODAY',
        style: text.small.copyWith(
          color: colors.onAccent,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

/// One block inside a week card: start time, then the name. Ended blocks
/// (and every block on an earlier day) are faded.
class _WeekItemLine extends ConsumerWidget {
  const _WeekItemLine({
    required this.occurrence,
    required this.state,
    required this.onTap,
  });

  final PlanOccurrence occurrence;
  final PlanItemState state;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final emoji = ref.watch(
      planKindEmojiForProvider(planKindKeyOf(occurrence.kind)),
    );

    final line = InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.only(top: space.space1 + space.space1 / 2),
        child: Row(
          children: [
            SizedBox(
              width: _timeColumnWidth,
              child: Text(
                isPlanAllDay(occurrence)
                    ? 'All day'
                    : formatMinutes(occurrence.startMinute),
                style: text.label.copyWith(color: colors.muted),
              ),
            ),
            SizedBox(width: space.space2),
            if (emoji != null) ...[
              OrbitGlyph(
                icon: emoji,
                fallback: LucideIcons.square,
                size: 12,
              ),
              SizedBox(width: space.space1),
            ],
            Expanded(
              child: Text(
                occurrence.name,
                style: text.label.copyWith(
                  color: colors.ink,
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );

    return state == PlanItemState.past
        ? Opacity(opacity: _pastOpacity, child: line)
        : line;
  }
}
