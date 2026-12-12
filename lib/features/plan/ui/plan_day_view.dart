import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/orbit_glyph.dart';
import '../providers/plan_providers.dart';
import 'plan_exam_card.dart';
import 'plan_format.dart';
import 'plan_next_up.dart';

const double _timeColumnWidth = 52;
const double _pastOpacity = 0.45;
const double _liveBorder = 1.5;
const double _conflictIcon = 16;
const double _nowDot = 8;
const double _nowRule = 1.5;
const double _nowRuleAlpha = 0.6;

/// Day view (the default Plan segment): the Next up hero for today, then the
/// selected day as a timeline with a NOW line, and the upcoming-exams strip.
class PlanDayView extends ConsumerWidget {
  const PlanDayView({
    required this.day,
    required this.today,
    required this.onEdit,
    super.key,
  });

  final String day;
  final String today;
  final ValueChanged<PlanOccurrence> onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final dayAsync = ref.watch(dayPlanProvider(day));
    final examsAsync = ref.watch(upcomingExamsProvider);
    final exams = examsAsync.value ?? const <UpcomingExam>[];
    final nowMinute = ref.watch(planNowMinuteProvider);
    final isToday = day == today;

    return dayAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Text('$e', style: text.body.copyWith(color: colors.muted)),
      ),
      data: (plan) {
        final occurrences = plan.occurrences;
        // Full-day blocks (00:00-24:00) render as compact strips above
        // the timeline, never as 24-hour blocks.
        final allDay = [
          for (final o in occurrences)
            if (isPlanAllDay(o)) o,
        ];
        final timed = [
          for (final o in occurrences)
            if (!isPlanAllDay(o)) o,
        ];
        // The NOW line sits before the first block that starts after now (or
        // at the end when every block has started). Today only.
        final nowSlot = isToday ? planNowSlot(timed, nowMinute) : -1;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (isToday) ...[
              const PlanNextUpHero(),
              SizedBox(height: space.space3),
            ],
            Expanded(
              child: ListView(
                key: const Key('plan-day-list'),
                padding: EdgeInsets.only(bottom: space.space4),
                children: [
                  _DayHeading(
                    day: day,
                    today: today,
                    count: occurrences.length,
                  ),
                  if (occurrences.isEmpty)
                    Padding(
                      padding: EdgeInsets.only(top: space.space3),
                      child: const _EmptyDay(),
                    )
                  else ...[
                    if (allDay.isNotEmpty) ...[
                      SizedBox(height: space.space3),
                      for (final o in allDay) ...[
                        _AllDayStrip(
                          occurrence: o,
                          onTap: () => onEdit(o),
                        ),
                        SizedBox(height: space.space2),
                      ],
                    ],
                    if (timed.isNotEmpty) ...[
                      SizedBox(height: space.space3),
                      for (var i = 0; i < timed.length; i++) ...[
                        if (i == nowSlot) ...[
                          _NowLine(time: formatMinutes(nowMinute)),
                          SizedBox(height: space.space3),
                        ],
                        _TimelineRow(
                          occurrence: timed[i],
                          state: planItemState(
                            timed[i],
                            today: today,
                            nowMinute: nowMinute,
                          ),
                          conflicted: plan.conflictsOf(timed[i]),
                          onTap: () => onEdit(timed[i]),
                        ),
                        SizedBox(height: space.space3),
                      ],
                      if (isToday && nowSlot == timed.length) ...[
                        _NowLine(time: formatMinutes(nowMinute)),
                        SizedBox(height: space.space3),
                      ],
                    ],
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
                            PlanExamCard(exam: exam),
                            SizedBox(width: space.space2),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// "Today" or "Mon 7", with the item count on the right.
class _DayHeading extends StatelessWidget {
  const _DayHeading({
    required this.day,
    required this.today,
    required this.count,
  });

  final String day;
  final String today;
  final int count;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;

    return Row(
      children: [
        Expanded(
          child: Text(
            planDayHeading(day, today),
            style: text.section.copyWith(color: colors.ink),
          ),
        ),
        SizedBox(width: space.space2),
        Text(
          planItemCount(count),
          key: const Key('plan-day-count'),
          style: text.caption.copyWith(color: colors.muted),
        ),
      ],
    );
  }
}

class _EmptyDay extends StatelessWidget {
  const _EmptyDay();

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Container(
      key: const Key('plan-empty-day'),
      padding: EdgeInsets.symmetric(
        horizontal: space.space4,
        vertical: space.space6,
      ),
      decoration: ShapeDecoration(
        color: colors.surface,
        shape: orbitShape(radius.card),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Nothing scheduled',
            style: text.rowTitle.copyWith(color: colors.ink),
            textAlign: TextAlign.center,
          ),
          SizedBox(height: space.space1),
          Text(
            'Tap + to add a class or session',
            style: text.caption.copyWith(color: colors.muted),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

/// The NOW line: a time label, a dot and a hairline rule across the row.
class _NowLine extends StatelessWidget {
  const _NowLine({required this.time});

  final String time;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;

    return Row(
      key: const Key('plan-now-line'),
      children: [
        SizedBox(
          width: _timeColumnWidth,
          child: Text(
            time,
            style: text.small.copyWith(
              color: colors.ink,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        SizedBox(width: space.space2),
        Container(
          width: _nowDot,
          height: _nowDot,
          decoration: BoxDecoration(color: colors.ink, shape: BoxShape.circle),
        ),
        SizedBox(width: space.space2),
        Expanded(
          child: Container(
            height: _nowRule,
            color: colors.ink.withValues(alpha: _nowRuleAlpha),
          ),
        ),
      ],
    );
  }
}

/// One block on the timeline: start and end times in a rail, then the card.
/// Ended blocks are faded; a running block gets the ink border and NOW pill.
class _TimelineRow extends StatelessWidget {
  const _TimelineRow({
    required this.occurrence,
    required this.state,
    required this.conflicted,
    required this.onTap,
  });

  final PlanOccurrence occurrence;
  final PlanItemState state;
  final bool conflicted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;

    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: _timeColumnWidth,
          child: Padding(
            padding: EdgeInsets.only(top: space.space3 + space.space1),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  formatMinutes(occurrence.startMinute),
                  style: text.label.copyWith(
                    color: colors.ink,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(height: space.space1 / 2),
                Text(
                  formatMinutes(occurrence.endMinute),
                  style: text.small.copyWith(color: colors.muted),
                ),
              ],
            ),
          ),
        ),
        SizedBox(width: space.space2),
        Expanded(
          child: _ItemCard(
            occurrence: occurrence,
            live: state == PlanItemState.live,
            conflicted: conflicted,
            onTap: onTap,
          ),
        ),
      ],
    );

    return state == PlanItemState.past
        ? Opacity(opacity: _pastOpacity, child: row)
        : row;
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({
    required this.occurrence,
    required this.live,
    required this.conflicted,
    required this.onTap,
  });

  final PlanOccurrence occurrence;
  final bool live;
  final bool conflicted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final place = occurrence.location;
    final shape = orbitShape(
      radius.card,
      side: live ? BorderSide(color: colors.ink, width: _liveBorder) : null,
    );

    return Material(
      key: Key(
        'plan-occ-${occurrence.source.name}-${occurrence.sourceId}-'
        '${occurrence.day}',
      ),
      color: colors.surface,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        customBorder: shape,
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.all(space.space3 + space.space1),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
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
                        size: _conflictIcon,
                        color: colors.alert,
                      ),
                    ),
                  if (live) ...[
                    SizedBox(width: space.space2),
                    const _NowPill(),
                  ],
                ],
              ),
              SizedBox(height: space.space2),
              Row(
                children: [
                  _KindChip(kind: occurrence.kind),
                  if (place != null && place.isNotEmpty) ...[
                    SizedBox(width: space.space2),
                    Expanded(
                      child: Text(
                        place,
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
      ),
    );
  }
}

/// A compact strip for a full-day block (00:00-24:00): "All day: name"
/// on one line at the top of the day, tappable like a timeline row.
class _AllDayStrip extends StatelessWidget {
  const _AllDayStrip({required this.occurrence, required this.onTap});

  final PlanOccurrence occurrence;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final place = occurrence.location;

    return Material(
      key: Key(
        'plan-allday-${occurrence.source.name}-${occurrence.sourceId}-'
        '${occurrence.day}',
      ),
      color: colors.surface,
      shape: orbitShape(radius.card),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        customBorder: orbitShape(radius.card),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: space.space3,
            vertical: space.space2 + space.space1,
          ),
          child: Row(
            children: [
              Text(
                'All day: ',
                style: text.label.copyWith(color: colors.muted),
              ),
              Expanded(
                child: Text(
                  occurrence.name,
                  style: text.label.copyWith(
                    color: colors.ink,
                    fontWeight: FontWeight.w700,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (place != null && place.isNotEmpty) ...[
                SizedBox(width: space.space2),
                Flexible(
                  child: Text(
                    place,
                    style: text.caption.copyWith(color: colors.muted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _NowPill extends StatelessWidget {
  const _NowPill();

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Container(
      key: const Key('plan-now-pill'),
      padding: EdgeInsets.symmetric(
        horizontal: space.space2,
        vertical: space.space1 / 2,
      ),
      decoration: BoxDecoration(
        color: colors.ink,
        borderRadius: BorderRadius.circular(radius.segment),
      ),
      child: Text(
        'NOW',
        style: text.small.copyWith(
          color: colors.onAccent,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.3,
        ),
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
        color: colors.line,
        borderRadius: BorderRadius.circular(radius.segment),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _KindEmoji(kind: kind),
          Text(
            planKindLabel(kind),
            style: text.small.copyWith(color: colors.ink),
          ),
        ],
      ),
    );
  }
}

/// The kind's optional emoji, drawn before its label. Renders nothing when
/// the kind has no emoji set (the label alone is the fallback).
class _KindEmoji extends ConsumerWidget {
  const _KindEmoji({required this.kind});

  final PlanKind kind;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final emoji = ref.watch(planKindEmojiForProvider(planKindKeyOf(kind)));
    if (emoji == null) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(right: context.orbitSpace.space1),
      child: OrbitGlyph(icon: emoji, fallback: LucideIcons.square, size: 11),
    );
  }
}
