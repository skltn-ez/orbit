import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/orbit_theme.dart';
import '../providers/plan_providers.dart';
import 'plan_format.dart';

/// Week view: Monday→Sunday sections for the week containing [monday], each
/// listing that day's occurrences. Tapping a section opens it in Day view.
class PlanWeekView extends ConsumerWidget {
  const PlanWeekView({
    required this.monday,
    required this.today,
    required this.onSelectDay,
    required this.onEdit,
    super.key,
  });

  /// Monday of the shown week.
  final String monday;
  final String today;
  final ValueChanged<String> onSelectDay;
  final ValueChanged<PlanOccurrence> onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final weekAsync = ref.watch(weekPlanProvider(monday));

    return weekAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Text('$e', style: text.body.copyWith(color: colors.muted)),
      ),
      data: (occurrences) {
        final byDay = <String, List<PlanOccurrence>>{};
        for (final day in weekDayKeys(monday)) {
          byDay[day] = [];
        }
        for (final occurrence in occurrences) {
          byDay[occurrence.day]?.add(occurrence);
        }
        final days = weekDayKeys(monday);

        return ListView(
          padding: EdgeInsets.only(bottom: space.space4),
          children: [
            for (final day in days) ...[
              _WeekDaySection(
                day: day,
                today: today,
                occurrences: byDay[day] ?? const [],
                onSelectDay: onSelectDay,
                onEdit: onEdit,
              ),
              SizedBox(height: space.space2),
            ],
          ],
        );
      },
    );
  }
}

class _WeekDaySection extends StatelessWidget {
  const _WeekDaySection({
    required this.day,
    required this.today,
    required this.occurrences,
    required this.onSelectDay,
    required this.onEdit,
  });

  final String day;
  final String today;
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

    return Material(
      key: Key('plan-week-day-$day'),
      color: colors.surface,
      borderRadius: BorderRadius.circular(radius.radiusMd),
      child: InkWell(
        onTap: () => onSelectDay(day),
        borderRadius: BorderRadius.circular(radius.radiusMd),
        child: Padding(
          padding: EdgeInsets.all(space.space3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    '${planWeekdayName(weekdayOf(day))} '
                    '${day.substring(8)}',
                    style: text.label.copyWith(
                      color: isToday ? colors.train : colors.ink,
                    ),
                  ),
                  if (isToday) ...[
                    SizedBox(width: space.space2),
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: space.space2,
                        vertical: space.space1 / 2,
                      ),
                      decoration: BoxDecoration(
                        color: colors.blockFill(colors.train),
                        borderRadius: BorderRadius.circular(radius.radiusSm),
                      ),
                      child: Text(
                        'Today',
                        style: text.caption.copyWith(
                          color: colors.onBlockFill(colors.train),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              if (occurrences.isEmpty) ...[
                SizedBox(height: space.space1),
                Text(
                  'Nothing planned',
                  style: text.body.copyWith(color: colors.muted),
                ),
              ] else
                for (final occurrence in occurrences)
                  InkWell(
                    onTap: () => onEdit(occurrence),
                    child: Padding(
                      padding: EdgeInsets.only(top: space.space1),
                      child: Row(
                        children: [
                          Container(
                            width: 3,
                            height: 16,
                            decoration: BoxDecoration(
                              color: colors.train,
                              borderRadius: BorderRadius.circular(
                                radius.radiusSm,
                              ),
                            ),
                          ),
                          SizedBox(width: space.space2),
                          SizedBox(
                            width: 48,
                            child: Text(
                              formatMinutes(occurrence.startMinute),
                              style: text.caption.copyWith(color: colors.muted),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              occurrence.name,
                              style: text.body.copyWith(color: colors.ink),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}
