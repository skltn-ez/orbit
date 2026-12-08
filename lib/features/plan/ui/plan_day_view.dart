import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/orbit_card.dart';
import '../providers/plan_providers.dart';
import 'plan_format.dart';

/// Day view (the default Plan segment): the selected day's occurrences in
/// time order, overlap markers, and the upcoming-exams strip.
class PlanDayView extends ConsumerWidget {
  const PlanDayView({
    required this.day,
    required this.today,
    required this.onAdd,
    required this.onEdit,
    super.key,
  });

  final String day;
  final String today;
  final VoidCallback onAdd;
  final ValueChanged<PlanOccurrence> onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final dayAsync = ref.watch(dayPlanProvider(day));
    final examsAsync = ref.watch(upcomingExamsProvider);
    final exams = examsAsync.value ?? const <UpcomingExam>[];

    return dayAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Text('$e', style: text.body.copyWith(color: colors.muted)),
      ),
      data: (plan) => ListView(
        padding: EdgeInsets.only(bottom: space.space4),
        children: [
          if (plan.occurrences.isEmpty)
            _EmptyDay(onAdd: onAdd)
          else
            for (final occurrence in plan.occurrences) ...[
              _OccurrenceRow(
                occurrence: occurrence,
                conflicted: plan.conflictsOf(occurrence),
                onTap: () => onEdit(occurrence),
              ),
              SizedBox(height: space.space2),
            ],
          if (exams.isNotEmpty) ...[
            SizedBox(height: space.space3),
            Text(
              'Upcoming exams',
              style: text.caption.copyWith(color: colors.muted),
            ),
            SizedBox(height: space.space2),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final exam in exams) ...[
                    _ExamCard(exam: exam),
                    SizedBox(width: space.space2),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _EmptyDay extends StatelessWidget {
  const _EmptyDay({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;

    return OrbitCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'No classes or sessions yet.',
            style: text.rowTitle.copyWith(color: colors.ink),
          ),
          SizedBox(height: space.space1),
          Text(
            'Add your classes, training sessions and one-off events here.',
            style: text.body.copyWith(color: colors.muted),
          ),
          SizedBox(height: space.space3),
          TextButton(
            key: const Key('plan-empty-add'),
            onPressed: onAdd,
            child: const Text('Add your first class'),
          ),
        ],
      ),
    );
  }
}

class _OccurrenceRow extends StatelessWidget {
  const _OccurrenceRow({
    required this.occurrence,
    required this.conflicted,
    required this.onTap,
  });

  final PlanOccurrence occurrence;
  final bool conflicted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return OrbitCard(
      key: Key(
        'plan-occ-${occurrence.source.name}-${occurrence.sourceId}-'
        '${occurrence.day}',
      ),
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Blue owner bar — every kind uses `train` (owner decision 2).
          Container(
            width: 4,
            height: 40,
            decoration: BoxDecoration(
              color: colors.train,
              borderRadius: BorderRadius.circular(radius.radiusSm),
            ),
          ),
          SizedBox(width: space.space3),
          SizedBox(
            width: 84,
            child: Text(
              planTimeRange(occurrence.startMinute, occurrence.endMinute),
              style: text.caption.copyWith(color: colors.muted),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        occurrence.name,
                        style: text.rowTitle.copyWith(color: colors.ink),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (conflicted)
                      Padding(
                        padding: EdgeInsets.only(left: space.space1),
                        child: Icon(
                          LucideIcons.alertTriangle,
                          key: const Key('plan-conflict-marker'),
                          size: 16,
                          color: colors.alert,
                        ),
                      ),
                  ],
                ),
                SizedBox(height: space.space1),
                Row(
                  children: [
                    _KindChip(kind: occurrence.kind),
                    if (occurrence.location != null &&
                        occurrence.location!.isNotEmpty) ...[
                      SizedBox(width: space.space2),
                      Expanded(
                        child: Text(
                          occurrence.location!,
                          style: text.caption.copyWith(color: colors.muted),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _KindChip extends StatelessWidget {
  const _KindChip({required this.kind});

  final PlanKind kind;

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
        color: colors.ground,
        borderRadius: BorderRadius.circular(radius.radiusSm),
      ),
      child: Text(
        planKindLabel(kind),
        style: text.caption.copyWith(color: colors.train),
      ),
    );
  }
}

class _ExamCard extends StatelessWidget {
  const _ExamCard({required this.exam});

  final UpcomingExam exam;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Container(
      key: Key('plan-exam-${exam.occurrence.source.name}-${exam.daysAhead}'),
      constraints: const BoxConstraints(maxWidth: 220),
      padding: EdgeInsets.all(space.space3),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(radius.radiusMd),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            exam.occurrence.name,
            style: text.label.copyWith(color: colors.ink),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          SizedBox(height: space.space1),
          Text(
            '${planCountdown(exam.daysAhead)} · '
            '${formatMinutes(exam.occurrence.startMinute)}',
            style: text.caption.copyWith(color: colors.train),
          ),
        ],
      ),
    );
  }
}
