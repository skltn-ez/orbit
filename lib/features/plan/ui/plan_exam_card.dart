import 'package:flutter/material.dart';

import '../../../core/theme/orbit_theme.dart';
import '../providers/plan_providers.dart';
import 'plan_format.dart';

/// One upcoming exam chip: its name, a countdown and the start time.
///
/// Shared by the Plan day/week views and the Coach `next_exam` card.
class PlanExamCard extends StatelessWidget {
  const PlanExamCard({required this.exam, this.cardKey, super.key});

  final UpcomingExam exam;
  final Key? cardKey;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Container(
      key:
          cardKey ??
          Key('plan-exam-${exam.occurrence.source.name}-${exam.daysAhead}'),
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
