import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/db/app_database.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/kathmandu_day.dart';
import '../../../core/theme/orbit_colors.dart';
import '../../../core/theme/orbit_sizes.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/utils/grouped_int.dart';
import '../../../core/widgets/add_fab.dart';
import '../../../core/widgets/appear_on_mount.dart';
import '../../../core/widgets/animated_number.dart';
import '../../../core/widgets/orbit_button.dart';
import '../../../core/widgets/orbit_card.dart';
import '../../../core/widgets/orbit_snackbar.dart';
import '../../../features/shell/empty_tab_scaffold.dart';
import '../data/fuel_repository.dart';
import '../providers/fuel_providers.dart';
import 'food_entry_sheet.dart';
import 'fuel_format.dart';
import 'kcal_target_sheet.dart';
import 'weight_chart.dart';
import 'weight_sheet.dart';

/// Fuel — food calories and weight (Phase 3). Yellow `food` is the area
/// colour; `alert` coral only for the over-target state.
class FuelScreen extends ConsumerStatefulWidget {
  const FuelScreen({super.key});

  @override
  ConsumerState<FuelScreen> createState() => _FuelScreenState();
}

class _FuelScreenState extends ConsumerState<FuelScreen> {
  /// Selected day key; null = today.
  String? _day;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final space = context.orbitSpace;
    final today = KathmanduDay.dayKey(ref.watch(clockProvider)());
    final selected = _day ?? today;

    return Stack(
      children: [
        SafeArea(
          child: Padding(
            padding: EdgeInsets.only(
              left: space.space5,
              right: space.space5,
              top: space.space4,
              bottom: EmptyTabScaffold.navBarReserve,
            ),
            child: _FuelBody(
              selectedDay: selected,
              today: today,
              onPrev: () => setState(() => _day = addDays(selected, -1)),
              onNext: selected == today
                  ? null
                  : () => setState(() => _day = addDays(selected, 1)),
              onToday: () => setState(() => _day = null),
            ),
          ),
        ),
        Positioned(
          right: space.space5,
          bottom: EmptyTabScaffold.navBarReserve -
              OrbitNavBarReserve.inset +
              OrbitNavBarReserve.gap,
          child: AddFab(
            color: colors.food,
            label: 'Log food',
            onPressed: () =>
                FoodEntrySheet.show(context, day: selected),
          ),
        ),
      ],
    );
  }
}

class _FuelBody extends ConsumerWidget {
  const _FuelBody({
    required this.selectedDay,
    required this.today,
    required this.onPrev,
    required this.onNext,
    required this.onToday,
  });

  final String selectedDay;
  final String today;
  final VoidCallback onPrev;
  final VoidCallback? onNext;
  final VoidCallback onToday;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final dayAsync = ref.watch(fuelDayProvider(selectedDay));
    final weekAsync = ref.watch(fuelWeekStatsProvider);
    final weightAsync = ref.watch(weightDashboardProvider);
    final isToday = selectedDay == today;

    return dayAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('$e')),
      data: (day) {
        return ListView(
          children: [
            // ---- header: date over title, day arrows trailing ----
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        fuelLongDateLabel(selectedDay),
                        style: text.body.copyWith(color: colors.text2),
                      ),
                      Text(
                        'Fuel',
                        style: text.tabTitle.copyWith(color: colors.ink),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  key: const Key('day-prev'),
                  icon: Icon(LucideIcons.chevronLeft, color: colors.ink),
                  onPressed: onPrev,
                ),
                IconButton(
                  key: const Key('day-next'),
                  icon: Icon(
                    LucideIcons.chevronRight,
                    color: onNext == null ? colors.line : colors.ink,
                  ),
                  onPressed: onNext,
                ),
                if (!isToday)
                  OrbitButton(
                    key: const Key('day-today'),
                    label: 'Today',
                    variant: OrbitButtonVariant.text,
                    size: OrbitButtonSize.compact,
                    onPressed: onToday,
                  ),
              ],
            ),
            SizedBox(height: space.space3),

            // ---- kcal hero ----
            _KcalCard(
              day: day,
              weekStats: weekAsync.value,
              isToday: isToday,
            ),
            SizedBox(height: space.space4),

            // ---- weight card ----
            _WeightCard(
              selectedDay: selectedDay,
              today: today,
              dayWeightGrams: day.weight?.weightGrams,
              dashboard: weightAsync.value,
            ),
            SizedBox(height: space.space2),
            // ---- meals ----
            Text('Meals', style: text.section.copyWith(color: colors.ink)),
            SizedBox(height: space.space2),
            for (final meal in _meals) ...[
              _MealCard(
                meal: meal,
                entries: [
                  for (final e in day.entries)
                    if (e.meal == meal) e,
                ],
                day: selectedDay,
              ),
              SizedBox(height: space.space2),
            ],
            SizedBox(height: space.space2),

          ],
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Kcal hero: eaten figure, ring, protein bar, macro tiles, 7-day caption
// ---------------------------------------------------------------------------

/// Ring geometry (values file: 76 box, stroke 7). No token exists for it.
const _ringSize = 76.0;
const _ringStroke = 7.0;
const _ringRadius = 31.0;

class _KcalCard extends StatelessWidget {
  const _KcalCard({
    required this.day,
    required this.weekStats,
    required this.isToday,
  });

  final FuelDay day;
  final FuelWeekStats? weekStats;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final target = day.kcalTarget;
    final eaten = day.eatenKcal;

    final proteinG = _sumG(day.entries, (e) => e.proteinG);
    final carbsG = _sumG(day.entries, (e) => e.carbsG);
    final fatG = _sumG(day.entries, (e) => e.fatG);

    return OrbitCard(
      borderRadius: radius.hero,
      padding: EdgeInsets.all(space.space5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isToday ? 'Eaten today' : 'Eaten',
                      style: text.label.copyWith(color: colors.text2),
                    ),
                    SizedBox(height: space.space1),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        AnimatedNumber(
                          value: eaten,
                          format: (v) => _fmt(v.round()),
                          style: text.heroNumber.copyWith(color: colors.ink),
                        ),
                        if (target != null)
                          Flexible(
                            child: Padding(
                              padding: EdgeInsets.only(
                                bottom: space.space1,
                                left: space.space1,
                              ),
                              child: Text(
                                '/ ${_fmt(target)} kcal',
                                style: text.bodyStrong.copyWith(
                                  color: colors.text2,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (target != null) ...[
                      SizedBox(height: space.space1),
                      _StatusLine(eaten: eaten, target: target),
                    ],
                  ],
                ),
              ),
              if (target != null)
                _Ring(
                  fraction: eaten / target,
                  over: eaten > target,
                  percent: (eaten * 100 / target).round(),
                ),
            ],
          ),
          if (day.entries.isEmpty) ...[
            SizedBox(height: space.space2),
            Text(
              'No food logged for this day.',
              style: text.body.copyWith(color: colors.muted),
            ),
          ],
          if (target == null) ...[
            SizedBox(height: space.space2),
            Text(
              'Set a daily calorie target to see what is left.',
              style: text.caption.copyWith(color: colors.muted),
            ),
            OrbitButton(
              key: const Key('kcal-set-target'),
              label: 'Set target',
              variant: OrbitButtonVariant.text,
              size: OrbitButtonSize.compact,
              onPressed: () => KcalTargetSheet.show(context),
            ),
          ] else
            OrbitButton(
              key: const Key('kcal-edit-target'),
              label: 'Edit target',
              variant: OrbitButtonVariant.text,
              size: OrbitButtonSize.compact,
              onPressed: () => KcalTargetSheet.show(context),
            ),
          // Protein shows grams eaten only — a stored protein target never
          // becomes a "/ N g" goal or a progress bar (QUESTIONS #16).
          SizedBox(height: space.space2),
          _LabelRow(label: 'Protein', value: '${fuelGramsLabel(proteinG)} g'),
          SizedBox(height: space.space3),
          Row(
            children: [
              Expanded(
                child: _MacroTile(
                  label: 'Carbs',
                  value: '${fuelGramsLabel(carbsG)} g',
                ),
              ),
              SizedBox(width: space.space2),
              Expanded(
                child: _MacroTile(
                  label: 'Fat',
                  value: '${fuelGramsLabel(fatG)} g',
                ),
              ),
              SizedBox(width: space.space2),
              Expanded(
                child: _MacroTile(
                  label: 'On target',
                  value: target == null || weekStats == null
                      ? '-'
                      : '${weekStats!.onTargetDays7d} of 7',
                ),
              ),
            ],
          ),
          if (weekStats != null) ...[
            SizedBox(height: space.space3),
            _WeekStrip(days: weekStats!.strip7d),
          ],
          if (weekStats != null && weekStats!.averageKcal7d != null) ...[
            SizedBox(height: space.space2),
            Text(
              '7-day avg ${weekStats!.averageKcal7d!.round()} kcal',
              style: text.caption.copyWith(color: colors.text2),
            ),
          ],
        ],
      ),
    );
  }

  static double _sumG(List<FoodEntry> entries, double? Function(FoodEntry) pick) {
    var total = 0.0;
    for (final e in entries) {
      total += pick(e) ?? 0;
    }
    return total;
  }

  static String _fmt(int n) => formatGroupedInt(n);
}

/// Strip cell height and gap (values file: 6 and 6). No token exists.
const _stripCellHeight = 6.0;
const _stripGap = 6.0;

/// Last 7 days, one cell each, oldest left. Done when on target, surface2
/// when logged but off target, donePartial when logged with no target set,
/// line when nothing was logged. Today is ringed.
class _WeekStrip extends StatelessWidget {
  const _WeekStrip({required this.days});

  final List<FuelStripDay> days;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final radius = context.orbitRadius;
    return Semantics(
      container: true,
      label: 'Last 7 days on target',
      child: Row(
        children: [
          for (var i = 0; i < days.length; i++) ...[
            if (i > 0) const SizedBox(width: _stripGap),
            Expanded(
              child: _StripCell(
                key: Key('strip-cell-$i'),
                color: _cellColor(colors, days[i]),
                ringed: i == days.length - 1,
                ringColor: colors.text2,
                radius: radius.chip / 2,
              ),
            ),
          ],
        ],
      ),
    );
  }

  static Color _cellColor(OrbitColors colors, FuelStripDay d) {
    if (d.onTarget == true) return colors.done;
    if (d.onTarget == false) return colors.surface2;
    if (d.hasEntries) return colors.donePartial;
    return colors.line;
  }
}

class _StripCell extends StatelessWidget {
  const _StripCell({
    required this.color,
    required this.ringed,
    required this.ringColor,
    required this.radius,
    super.key,
  });

  final Color color;
  final bool ringed;
  final Color ringColor;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final space = context.orbitSpace;
    final bar = DecoratedBox(
      decoration: ShapeDecoration(
        color: color,
        shape: orbitShape(radius),
      ),
      child: const SizedBox(height: _stripCellHeight, width: double.infinity),
    );
    if (!ringed) return bar;
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: orbitShape(
          radius + 2,
          side: BorderSide(color: ringColor, width: OrbitSizes.fieldBorder),
        ),
      ),
      child: Padding(
        padding: EdgeInsets.all(space.space1 / 2),
        child: bar,
      ),
    );
  }
}

/// Left-of-ring status: "N kcal over", "On target" inside the ±10% window
/// (DECISIONS #22), otherwise "N kcal left".
class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.eaten, required this.target});

  final int eaten;
  final int target;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final remaining = target - eaten;
    final onTarget = (eaten - target).abs() <= target * 0.1;

    final String label;
    final Color color;
    if (remaining < 0) {
      label = '${formatGroupedInt(-remaining)} kcal over';
      color = colors.alert;
    } else if (onTarget) {
      label = 'On target';
      color = colors.done;
    } else {
      label = '${formatGroupedInt(remaining)} kcal left';
      color = colors.ink;
    }
    return Text(label, style: text.label.copyWith(color: color));
  }
}

/// Ring: track in `line`, arc in `done` (alert when over), percent centred.
class _Ring extends StatelessWidget {
  const _Ring({
    required this.fraction,
    required this.over,
    required this.percent,
  });

  final double fraction;
  final bool over;
  final int percent;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    return SizedBox(
      width: _ringSize,
      height: _ringSize,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: const Size.square(_ringSize),
            painter: _RingPainter(
              fraction: fraction.clamp(0.0, 1.0),
              track: colors.line,
              arc: over ? colors.alert : colors.done,
            ),
          ),
          Text(
            '$percent%',
            style: text.cardTitle.copyWith(color: colors.ink),
          ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.fraction, required this.track, required this.arc});

  final double fraction;
  final Color track;
  final Color arc;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: _ringRadius,
    );
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _ringStroke
      ..color = track;
    canvas.drawArc(rect, 0, 6.283185307179586, false, base);
    final done = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _ringStroke
      ..strokeCap = StrokeCap.round
      ..color = arc;
    // Start at 12 o'clock (rotate -90 degrees, as in the values file).
    canvas.drawArc(rect, -1.5707963267948966, 6.283185307179586 * fraction,
        false, done);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.fraction != fraction || old.track != track || old.arc != arc;
}

class _LabelRow extends StatelessWidget {
  const _LabelRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: text.labelS.copyWith(color: colors.ink)),
        Text(value, style: text.labelS.copyWith(color: colors.text2)),
      ],
    );
  }
}

class _MacroTile extends StatelessWidget {
  const _MacroTile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: colors.surface2,
        shape: orbitShape(radius.chip),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          vertical: space.space3,
          horizontal: space.space3,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: text.small.copyWith(color: colors.text2)),
            SizedBox(height: space.space1 / 2),
            Text(value, style: text.bodyStrong.copyWith(color: colors.ink)),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Meal cards: one card per meal, its food rows, and a dashed Add row
// ---------------------------------------------------------------------------

const _meals = ['breakfast', 'lunch', 'snack', 'dinner'];

/// Dash and gap lengths for the Add row border (no token exists).
const _dashLength = 4.0;
const _dashGap = 3.0;

class _MealCard extends StatelessWidget {
  const _MealCard({
    required this.meal,
    required this.entries,
    required this.day,
  });

  final String meal;
  final List<FoodEntry> entries;
  final String day;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final total = entries.fold<int>(0, (sum, e) => sum + e.kcal);
    final label = meal[0].toUpperCase() + meal.substring(1);

    return OrbitCard(
      borderRadius: radius.card,
      padding: EdgeInsets.symmetric(
        horizontal: space.space4,
        vertical: space.space4,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: text.bodyM.copyWith(
                    color: colors.ink,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (entries.isNotEmpty)
                Text(
                  '${formatGroupedInt(total)} kcal',
                  style: text.labelS.copyWith(color: colors.text2),
                ),
            ],
          ),
          for (final e in entries)
            AppearOnMount(
              key: ValueKey('food-${e.id}'),
              child: _FoodRow(entry: e, day: day),
            ),
          SizedBox(height: space.space2),
          _AddMealRow(
            label: 'Add $meal',
            onTap: () => FoodEntrySheet.show(context, day: day, meal: meal),
          ),
        ],
      ),
    );
  }
}

/// Dashed "Add" row at the foot of each meal card. 48 px hit area, the
/// dashed outline drawn inside it.
class _AddMealRow extends StatelessWidget {
  const _AddMealRow({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    return Semantics(
      container: true,
      button: true,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius.chip),
        child: SizedBox(
          height: OrbitSizes.controlHeight,
          child: CustomPaint(
            painter: _DashedBorderPainter(
              color: colors.line,
              radius: radius.chip,
            ),
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    LucideIcons.plus,
                    size: OrbitSizes.iconXSmall,
                    color: colors.text2,
                  ),
                  SizedBox(width: space.space2),
                  Text(
                    label,
                    style: text.label.copyWith(color: colors.text2),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  _DashedBorderPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(0.5, 0.5, size.width - 1, size.height - 1);
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        final end = (d + _dashLength).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(d, end), paint);
        d += _dashLength + _dashGap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter old) =>
      old.color != color || old.radius != radius;
}

// ---------------------------------------------------------------------------
// Food entry row
// ---------------------------------------------------------------------------

class _FoodRow extends ConsumerWidget {
  const _FoodRow({required this.entry, required this.day});

  final FoodEntry entry;
  final String day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;

    final macros = <String>[
      if (entry.proteinG != null) 'P ${_trim(entry.proteinG!)}g',
      if (entry.carbsG != null) 'C ${_trim(entry.carbsG!)}g',
      if (entry.fatG != null) 'F ${_trim(entry.fatG!)}g',
    ];

    return Container(
      margin: EdgeInsets.only(top: space.space3),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.surface2)),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: () => FoodEntrySheet.show(context, day: day, existing: entry),
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: space.space1),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.name,
                      style: text.body.copyWith(
                        color: colors.ink,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (macros.isNotEmpty)
                      Text(
                        macros.join(' · '),
                        style: text.small.copyWith(
                          color: colors.text2,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          Text(
            '${entry.kcal}',
            style: text.bodyM.copyWith(
              color: colors.ink,
              fontWeight: FontWeight.w800,
            ),
          ),
          IconButton(
            icon: Icon(
              LucideIcons.trash2,
              color: colors.alert,
              size: OrbitSizes.iconMedium,
            ),
            onPressed: () => _delete(context, ref),
          ),
        ],
      ),
    );
  }

  static String _trim(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final repo = ref.read(fuelRepositoryProvider);
    final snapshot = entry;
    await repo.deleteFoodEntry(snapshot.id);
    if (!context.mounted) return;
    showOrbitSnackBar(
      context,
      'Deleted ${snapshot.name}',
      actionLabel: 'Undo',
      onAction: () => repo.addFoodEntry(
            day: day,
            meal: snapshot.meal,
            name: snapshot.name,
            kcal: snapshot.kcal,
            proteinG: snapshot.proteinG,
            carbsG: snapshot.carbsG,
            fatG: snapshot.fatG,
          ),
    );
  }
}

// ---------------------------------------------------------------------------
// Weight card: latest weight, weekly delta, sparkline; tap opens history
// ---------------------------------------------------------------------------

class _WeightCard extends ConsumerWidget {
  const _WeightCard({
    required this.selectedDay,
    required this.today,
    required this.dayWeightGrams,
    required this.dashboard,
  });

  final String selectedDay;
  final String today;
  final int? dayWeightGrams;
  final WeightDashboard? dashboard;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final isToday = selectedDay == today;
    final dash = dashboard;

    return OrbitCard(
      borderRadius: radius.card,
      padding: EdgeInsets.symmetric(
        horizontal: space.space4,
        vertical: space.space4,
      ),
      onTap: () => context.push('/fuel/weight'),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Weight', style: text.label.copyWith(color: colors.text2)),
                SizedBox(height: space.space1 / 2),
                if (isToday && dash?.latest != null) ...[
                  Text(
                    '${formatWeightKg(dash!.latest!.weightGrams)} kg',
                    style: text.section.copyWith(color: colors.ink),
                  ),
                  SizedBox(height: space.space1 / 2),
                  Text(
                    dash.change7dGrams == null
                        ? 'Weigh in daily for a trend.'
                        : '${fuelSignedKgLabel(dash.change7dGrams!)} this week',
                    style: text.caption.copyWith(color: colors.text2),
                  ),
                ] else if (isToday)
                  OrbitButton(
                    key: const Key('weight-log'),
                    label: 'Log weight',
                    variant: OrbitButtonVariant.text,
                    size: OrbitButtonSize.compact,
                    onPressed: () => WeightSheet.show(context, day: selectedDay),
                  )
                else ...[
                  Text(
                    dayWeightGrams == null
                        ? 'No weigh-in this day.'
                        : '${formatWeightKg(dayWeightGrams!)} kg',
                    style: text.section.copyWith(color: colors.ink),
                  ),
                  OrbitButton(
                    key: const Key('weight-edit'),
                    label: dayWeightGrams == null ? 'Log weight' : 'Edit weight',
                    variant: OrbitButtonVariant.text,
                    size: OrbitButtonSize.compact,
                    onPressed: () => WeightSheet.show(
                      context,
                      day: selectedDay,
                      existingGrams: dayWeightGrams,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (isToday && dash != null && dash.series30d.length > 1) ...[
            SizedBox(width: space.space3),
            Expanded(
              child: WeightSparkline(points: dash.series30d),
            ),
          ],
          SizedBox(width: space.space2),
          Icon(
            LucideIcons.chevronRight,
            color: colors.text2,
            size: OrbitSizes.iconSmall,
          ),
        ],
      ),
    );
  }
}
