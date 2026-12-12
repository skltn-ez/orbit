import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../../core/db/app_database.dart';
import '../../../../core/theme/orbit_sizes.dart';
import '../../../../core/theme/orbit_theme.dart';
import '../../../../core/time/day_key.dart';
import '../../../../core/widgets/orbit_card.dart';
import '../../../../core/widgets/orbit_glyph.dart';
import '../../../../core/widgets/segmented_selector.dart';
import '../../../habits/providers/habit_providers.dart';
import '../../../habits/providers/habit_steps_providers.dart';
import '../../domain/habit_whatif.dart';

/// The `habit_whatif` Coach card: "what if I only did N days a week?"
///
/// Every number is recomputed on the phone by [computeHabitWhatIf] — the
/// days / weeks / schedule controls only re-run the local engine, never a
/// Coach call (docs/redesign/REDESIGN-SPEC.md section 5). A habit name that
/// matches no live habit drops the card entirely.
class HabitWhatIfCard extends ConsumerStatefulWidget {
  const HabitWhatIfCard({
    required this.habitName,
    this.days = 3,
    this.weeks = 8,
    this.changeSchedule = true,
    super.key,
  });

  /// The habit name from the tag, matched case-insensitively.
  final String habitName;

  /// Intended days per week (2–7, registry-validated).
  final int days;

  /// Projection horizon in weeks (4–12, registry-validated).
  final int weeks;

  /// `schedule=change` (move to N days) vs `schedule=keep` (keep schedule,
  /// only N days done).
  final bool changeSchedule;

  @override
  ConsumerState<HabitWhatIfCard> createState() => _HabitWhatIfCardState();
}

class _HabitWhatIfCardState extends ConsumerState<HabitWhatIfCard> {
  late int _days = widget.days;
  late int _weeks = widget.weeks;
  late bool _changeSchedule = widget.changeSchedule;

  static const _dayChoices = [2, 3, 4, 5, 6, 7];

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;

    final habits = ref.watch(allHabitsProvider).value;
    if (habits == null) {
      return Text(
        'Reading your habits…',
        style: text.caption.copyWith(color: colors.muted),
      );
    }
    Habit? habit;
    for (final candidate in habits) {
      if (candidate.archivedAt == null &&
          candidate.name.toLowerCase() == widget.habitName.toLowerCase()) {
        habit = candidate;
        break;
      }
    }
    // Unknown or archived habit: the card is dropped, never an error.
    if (habit == null) return const SizedBox.shrink();

    final habitId = habit.id;
    final steps = ref.watch(habitStepsProvider(habitId)).value;
    final logs = ref.watch(habitLogsProvider(habitId)).value;
    if (steps == null || logs == null) {
      return Text(
        'Reading your habit…',
        style: text.caption.copyWith(color: colors.muted),
      );
    }

    final today = ref.watch(dayKeyProvider);
    final result = computeHabitWhatIf(
      habit: HabitInfo(
        id: habit.id,
        kind: habit.kind,
        target: habit.target,
        scheduleMask: habit.scheduleMask,
        createdAtMs: habit.createdAt,
        archivedAtMs: habit.archivedAt,
        hasSteps: steps.isNotEmpty,
        pausedFrom: habit.pausedFrom,
        pausedUntil: habit.pausedUntil,
      ),
      logsByDay: {for (final log in logs) log.day: log.value},
      todayDay: today,
      daysPerWeek: _days,
      weeks: _weeks,
    );
    if (result == null) {
      return Text(
        'Not enough history for a what-if yet.',
        style: text.caption.copyWith(color: colors.muted),
      );
    }

    final scenario = _changeSchedule ? result.change : result.keep;
    final completionPct = scenario.completion == null
        ? null
        : (scenario.completion! * 100).round();

    return OrbitCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${habit.name} · what if',
                  style: text.label.copyWith(color: colors.ink),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              SizedBox(width: space.space2),
              Text(
                'next $_weeks wk',
                style: text.small.copyWith(color: colors.text3),
              ),
            ],
          ),
          SizedBox(height: space.space3),
          _DaysStepper(
            days: _days,
            choices: _dayChoices,
            onChanged: (days) => setState(() => _days = days),
          ),
          SizedBox(height: space.space2),
          _WeeksStepper(
            weeks: _weeks,
            onChanged: (weeks) => setState(() => _weeks = weeks),
          ),
          SizedBox(height: space.space2),
          Semantics(
            label: 'Schedule',
            child: SegmentedSelector(
              segments: [
                OrbitSegment(label: 'Schedule $_days days'),
                const OrbitSegment(label: 'Keep it daily'),
              ],
              selectedIndex: _changeSchedule ? 0 : 1,
              accentColor: colors.accent,
              onSelected: (index) =>
                  setState(() => _changeSchedule = index == 0),
            ),
          ),
          SizedBox(height: space.space3),
          Row(
            children: [
              OrbitGlyph(
                icon: habit.icon,
                fallback: LucideIcons.target,
                size: OrbitSizes.iconSmall,
                color: colors.text2,
              ),
              SizedBox(width: space.space1),
              Expanded(
                child: Text(
                  habit.name,
                  style: text.label.copyWith(color: colors.text2),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          SizedBox(height: space.space2),
          _WhatIfChart(
            past: result.past,
            change: result.change.series,
            keep: result.keep.series,
            selectedIsChange: _changeSchedule,
          ),
          SizedBox(height: space.space1),
          _WhatIfLegend(days: _days, changeSchedule: _changeSchedule),
          SizedBox(height: space.space3),
          Row(
            children: [
              for (final (i, stat) in [
                (
                  'Strength in $_weeks wk',
                  scenario.endStrength?.toString() ?? '–',
                ),
                (
                  'Completion',
                  completionPct == null ? '–' : '$completionPct%',
                ),
                ('Streak', scenario.streakHolds ? 'Holds' : 'Breaks'),
              ].indexed) ...[
                if (i > 0) SizedBox(width: space.space2),
                Expanded(child: _WhatIfStat(label: stat.$1, value: stat.$2)),
              ],
            ],
          ),
          SizedBox(height: space.space2),
          Text(
            "Worked out on this phone with Orbit's habit rules. "
            'Coach only picked the card.',
            style: text.caption.copyWith(color: colors.text3, height: 1.4),
          ),
        ],
      ),
    );
  }
}

/// Six equal day buttons: 2d…6d and Daily (=7).
class _DaysStepper extends StatelessWidget {
  const _DaysStepper({
    required this.days,
    required this.choices,
    required this.onChanged,
  });

  final int days;
  final List<int> choices;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final radius = context.orbitRadius;
    final space = context.orbitSpace;

    return Row(
      children: [
        for (final choice in choices)
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(
                right: choice == choices.last ? 0 : space.space1,
              ),
              child: GestureDetector(
                key: Key('whatif-day-$choice'),
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(choice),
                child: Container(
                  height: OrbitSizes.segmentHeight,
                  alignment: Alignment.center,
                  decoration: ShapeDecoration(
                    color: days == choice ? colors.accent : colors.surface2,
                    shape: orbitShape(radius.chip),
                  ),
                  child: Text(
                    choice == 7 ? 'Daily' : '${choice}d',
                    style: text.label.copyWith(
                      color: days == choice ? colors.onAccent : colors.text2,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Weeks horizon stepper: `− 8 wk +`.
class _WeeksStepper extends StatelessWidget {
  const _WeeksStepper({required this.weeks, required this.onChanged});

  final int weeks;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final radius = context.orbitRadius;
    final space = context.orbitSpace;

    Widget button({
      required Key key,
      required IconData icon,
      required VoidCallback? onTap,
    }) {
      return GestureDetector(
        key: key,
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: OrbitSizes.controlSmall,
          height: OrbitSizes.controlSmall,
          decoration: ShapeDecoration(
            color: colors.surface2,
            shape: orbitShape(radius.chip),
          ),
          child: Icon(icon, size: OrbitSizes.iconSmall, color: colors.text2),
        ),
      );
    }

    return Row(
      children: [
        Text('Weeks', style: text.caption.copyWith(color: colors.text2)),
        const Spacer(),
        button(
          key: const Key('whatif-weeks-minus'),
          icon: LucideIcons.minus,
          onTap: weeks > 4 ? () => onChanged(weeks - 1) : null,
        ),
        SizedBox(width: space.space2),
        SizedBox(
          width: OrbitSizes.stepperValueWidth * 2,
          child: Text(
            '$weeks wk',
            textAlign: TextAlign.center,
            style: text.label.copyWith(color: colors.ink),
          ),
        ),
        SizedBox(width: space.space2),
        button(
          key: const Key('whatif-weeks-plus'),
          icon: LucideIcons.plus,
          onTap: weeks < 12 ? () => onChanged(weeks + 1) : null,
        ),
      ],
    );
  }
}

/// The strength chart: the solid past line, the selected scenario solid,
/// and the other schedule dashed — every series from the local engine.
class _WhatIfChart extends StatelessWidget {
  const _WhatIfChart({
    required this.past,
    required this.change,
    required this.keep,
    required this.selectedIsChange,
  });

  /// Daily strength over the trailing window, ending today.
  final List<double?> past;

  /// Simulated "move to N days a week" series, starting at today.
  final List<double?> change;

  /// Simulated "keep schedule, do N days" series, starting at today.
  final List<double?> keep;

  /// Which future is drawn solid; the other stays dashed.
  final bool selectedIsChange;

  static const double _height = 140;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    return SizedBox(
      height: _height,
      width: double.infinity,
      child: CustomPaint(
        painter: _WhatIfChartPainter(
          past: past,
          change: change,
          keep: keep,
          selectedIsChange: selectedIsChange,
          ink: colors.ink,
          dashed: colors.disabled,
          grid: colors.line,
          marker: colors.text3,
        ),
      ),
    );
  }
}

class _WhatIfChartPainter extends CustomPainter {
  _WhatIfChartPainter({
    required this.past,
    required this.change,
    required this.keep,
    required this.selectedIsChange,
    required this.ink,
    required this.dashed,
    required this.grid,
    required this.marker,
  });

  final List<double?> past;
  final List<double?> change;
  final List<double?> keep;
  final bool selectedIsChange;
  final Color ink;
  final Color dashed;
  final Color grid;
  final Color marker;

  /// Past days + future days minus the shared "today" point.
  int get _totalPoints => past.length + change.length - 1;

  /// Index of today inside the combined series (last past point).
  int get _todayIndex => past.length - 1;

  List<double?> get _selected => selectedIsChange ? change : keep;
  List<double?> get _other => selectedIsChange ? keep : change;

  @override
  void paint(Canvas canvas, Size size) {
    Offset pointFor(int index, double? value) => Offset(
      _totalPoints <= 1 ? 0 : index / (_totalPoints - 1) * size.width,
      size.height - 8 - ((value ?? 0).clamp(0.0, 100.0) / 100) * (size.height - 16),
    );

    // Gridlines at 0 / 50 / 100.
    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (final v in [0.0, 50.0, 100.0]) {
      final y = size.height - 8 - (v / 100) * (size.height - 16);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
    // Today marker.
    final todayX = _totalPoints <= 1
        ? 0.0
        : _todayIndex / (_totalPoints - 1) * size.width;
    canvas.drawLine(
      Offset(todayX, 0),
      Offset(todayX, size.height),
      Paint()
        ..color = marker
        ..strokeWidth = 1,
    );

    void drawSeries(
      List<double?> series,
      int startIndex,
      Paint paint, {
      bool dashedLine = false,
    }) {
      Offset? previous;
      for (var i = 0; i < series.length; i++) {
        final value = series[i];
        if (value == null) {
          previous = null;
          continue;
        }
        final point = pointFor(startIndex + i, value);
        if (previous != null) {
          if (dashedLine) {
            _drawDashed(canvas, previous, point, paint);
          } else {
            canvas.drawLine(previous, point, paint);
          }
        }
        previous = point;
      }
    }

    final solidPaint = Paint()
      ..color = ink
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;

    drawSeries(past, 0, solidPaint);
    drawSeries(_other, _todayIndex, Paint()
      ..color = dashed
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke, dashedLine: true);
    drawSeries(_selected, _todayIndex, solidPaint);

    // End dot on the selected series.
    final lastValue = _selected.lastWhere((v) => v != null, orElse: () => null);
    if (lastValue != null) {
      canvas.drawCircle(
        pointFor(_todayIndex + _selected.length - 1, lastValue),
        4,
        Paint()..color = ink,
      );
    }
  }

  void _drawDashed(Canvas canvas, Offset a, Offset b, Paint paint) {
    const dash = 4.0;
    const gap = 4.0;
    final total = (b - a).distance;
    if (total == 0) return;
    final dir = (b - a) / total;
    var travelled = 0.0;
    while (travelled < total) {
      final end = (travelled + dash).clamp(0.0, total);
      canvas.drawLine(a + dir * travelled, a + dir * end, paint);
      travelled = end + gap;
    }
  }

  @override
  bool shouldRepaint(_WhatIfChartPainter old) =>
      old.past != past ||
      old.change != change ||
      old.keep != keep ||
      old.selectedIsChange != selectedIsChange ||
      old.ink != ink ||
      old.dashed != dashed;
}

/// Two-line legend under the chart: the selected schedule solid, the
/// other one dashed.
class _WhatIfLegend extends StatelessWidget {
  const _WhatIfLegend({required this.days, required this.changeSchedule});

  final int days;
  final bool changeSchedule;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;

    Widget swatch({bool dashed = false}) {
      return CustomPaint(
        size: const Size(14, 3),
        painter: _SwatchPainter(
          color: dashed ? colors.disabled : colors.ink,
          dashed: dashed,
        ),
      );
    }

    final dayLabel = days == 7 ? '7 days a week' : '$days days a week';
    final selectedLabel = changeSchedule
        ? '$dayLabel, schedule $days days'
        : '$dayLabel, schedule daily';
    final otherLabel = changeSchedule ? 'Keep going daily' : 'Schedule $days days';

    return Row(
      children: [
        swatch(),
        SizedBox(width: space.space1),
        Flexible(
          child: Text(
            selectedLabel,
            style: text.small.copyWith(color: colors.text2),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        SizedBox(width: space.space3),
        swatch(dashed: true),
        SizedBox(width: space.space1),
        Flexible(
          child: Text(
            otherLabel,
            style: text.small.copyWith(color: colors.text2),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

class _SwatchPainter extends CustomPainter {
  _SwatchPainter({required this.color, required this.dashed});

  final Color color;
  final bool dashed;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;
    final y = size.height / 2;
    if (!dashed) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
      return;
    }
    var x = 0.0;
    while (x < size.width) {
      final end = (x + 4).clamp(0.0, size.width);
      canvas.drawLine(Offset(x, y), Offset(end, y), paint);
      x = end + 4;
    }
  }

  @override
  bool shouldRepaint(_SwatchPainter old) =>
      old.color != color || old.dashed != dashed;
}

/// One stat tile: surface2 rounded box, value over label.
class _WhatIfStat extends StatelessWidget {
  const _WhatIfStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final radius = context.orbitRadius;
    final space = context.orbitSpace;

    return Container(
      padding: EdgeInsets.all(space.space2),
      decoration: ShapeDecoration(
        color: colors.surface2,
        shape: orbitShape(radius.chip),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: text.cardTitle.copyWith(color: colors.ink),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            label,
            style: text.small.copyWith(color: colors.text2),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
