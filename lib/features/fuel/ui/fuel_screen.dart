import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/db/app_database.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/kathmandu_day.dart';
import '../../../core/theme/orbit_colors.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/utils/grouped_int.dart';
import '../../../core/widgets/add_fab.dart';
import '../../../core/widgets/appear_on_mount.dart';
import '../../../core/widgets/animated_number.dart';
import '../../../core/widgets/animated_progress_bar.dart';
import '../../../core/widgets/orbit_card.dart';
import '../../../features/shell/empty_tab_scaffold.dart';
import '../data/fuel_repository.dart';
import '../providers/fuel_providers.dart';
import '../engine/fuel_engine.dart';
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
                  TextButton(
                    key: const Key('day-today'),
                    onPressed: onToday,
                    child: const Text('Today'),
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

            // ---- entries ----
            if (day.entries.isEmpty)
              Padding(
                padding: EdgeInsets.symmetric(vertical: space.space6),
                child: Center(
                  child: Text(
                    'No food logged for this day.',
                    style: text.body.copyWith(color: colors.muted),
                  ),
                ),
              )
            else ...[
              for (final e in day.entries) ...[
                // Keyed by id: a row that is new to the list fades in once;
                // edits and rebuilds keep the same State and stay still.
                AppearOnMount(
                  key: ValueKey('food-${e.id}'),
                  child: _FoodRow(entry: e, day: selectedDay),
                ),
                SizedBox(height: space.space2),
              ],
            ],
            SizedBox(height: space.space4),

            // ---- weight card ----
            _WeightCard(
              selectedDay: selectedDay,
              today: today,
              dayWeightGrams: day.weight?.weightGrams,
              dashboard: weightAsync.value,
            ),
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
    final proteinTarget = day.proteinTargetG;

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
                          Padding(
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
          if (target == null) ...[
            SizedBox(height: space.space2),
            Text(
              'Set a daily calorie target to see what is left.',
              style: text.caption.copyWith(color: colors.muted),
            ),
            TextButton(
              onPressed: () => KcalTargetSheet.show(context),
              child: Text(
                'Set target',
                style: text.caption.copyWith(color: colors.ink),
              ),
            ),
          ] else
            TextButton(
              onPressed: () => KcalTargetSheet.show(context),
              child: Text(
                'Edit target',
                style: text.caption.copyWith(color: colors.text2),
              ),
            ),
          if (target != null && proteinTarget != null) ...[
            SizedBox(height: space.space2),
            _LabelRow(
              label: 'Protein',
              value: '${fuelGramsLabel(proteinG)} / $proteinTarget g',
            ),
            SizedBox(height: space.space1),
            AnimatedProgressBar(
              value: proteinG / proteinTarget,
              color: colors.ink,
              trackColor: colors.line,
            ),
          ] else ...[
            SizedBox(height: space.space2),
            _LabelRow(label: 'Protein', value: '${fuelGramsLabel(proteinG)} g'),
          ],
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
        shape: orbitShape(radius + 2, side: BorderSide(color: ringColor, width: 1.5)),
      ),
      child: Padding(padding: const EdgeInsets.all(2), child: bar),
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
    final radius = context.orbitRadius;

    final macros = <String>[
      if (entry.proteinG != null) 'P ${_trim(entry.proteinG!)}g',
      if (entry.carbsG != null) 'C ${_trim(entry.carbsG!)}g',
      if (entry.fatG != null) 'F ${_trim(entry.fatG!)}g',
    ];

    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(radius.radiusMd),
      child: InkWell(
        onTap: () => FoodEntrySheet.show(context, day: day, existing: entry),
        borderRadius: BorderRadius.circular(radius.radiusMd),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: space.space4,
            vertical: space.space3,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.name,
                      style: text.rowTitle.copyWith(color: colors.ink),
                    ),
                    SizedBox(height: 2),
                    Text(
                      [
                        entry.meal[0].toUpperCase() + entry.meal.substring(1),
                        if (macros.isNotEmpty) macros.join(' · '),
                      ].join(' · '),
                      style: text.caption.copyWith(color: colors.muted),
                    ),
                  ],
                ),
              ),
              Text(
                '${entry.kcal} kcal',
                style: text.body.copyWith(color: colors.food),
              ),
              IconButton(
                icon: Icon(LucideIcons.trash2, color: colors.alert, size: 18),
                onPressed: () => _delete(context, ref),
              ),
            ],
          ),
        ),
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
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Deleted ${snapshot.name}'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => repo.addFoodEntry(
            day: day,
            meal: snapshot.meal,
            name: snapshot.name,
            kcal: snapshot.kcal,
            proteinG: snapshot.proteinG,
            carbsG: snapshot.carbsG,
            fatG: snapshot.fatG,
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Weight card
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
    final isToday = selectedDay == today;
    final dash = dashboard;

    return OrbitCard(
      onTap: () => context.push('/fuel/weight'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Weight',
                  style: text.caption.copyWith(color: colors.muted),
                ),
              ),
              Icon(
                LucideIcons.chevronRight,
                color: colors.muted,
                size: 18,
              ),
            ],
          ),
          SizedBox(height: space.space2),
          if (isToday) ...[
            if (dash?.latest == null)
              TextButton(
                onPressed: () =>
                    WeightSheet.show(context, day: selectedDay),
                child: Text(
                  'Log weight',
                  style: text.body.copyWith(color: colors.food),
                ),
              )
            else ...[
              Text(
                '${formatWeightKg(dash!.latest!.weightGrams)} kg',
                style: text.heroNumber.copyWith(color: colors.ink),
              ),
              SizedBox(height: space.space1),
              Text(
                _changeCaption(dash),
                style: text.caption.copyWith(color: colors.muted),
              ),
            ],
            if (dash != null && dash.series30d.isNotEmpty) ...[
              SizedBox(height: space.space3),
              WeightChart(
                points: dash.series30d,
                movingAverage: movingAverageGrams(dash.series30d),
                height: 64,
              ),
            ],
          ] else ...[
            if (dayWeightGrams == null)
              Text(
                'No weigh-in this day.',
                style: text.body.copyWith(color: colors.muted),
              )
            else
              Text(
                '${formatWeightKg(dayWeightGrams!)} kg',
                style: text.heroNumber.copyWith(color: colors.ink),
              ),
            SizedBox(height: space.space2),
            TextButton(
              onPressed: () => WeightSheet.show(
                context,
                day: selectedDay,
                existingGrams: dayWeightGrams,
              ),
              child: Text(
                dayWeightGrams == null ? 'Log weight' : 'Edit weight',
                style: text.body.copyWith(color: colors.food),
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _changeCaption(WeightDashboard d) {
    final parts = <String>[
      if (d.change7dGrams != null)
        '${_sign(d.change7dGrams!)} vs 7d ago',
      if (d.change30dGrams != null)
        '${_sign(d.change30dGrams!)} vs 30d ago',
    ];
    if (parts.isEmpty) return 'Weigh in daily for a trend.';
    return parts.join(' · ');
  }

  static String _sign(int grams) {
    final kg = grams / 1000;
    final sign = kg > 0 ? '+' : '';
    return '$sign${kg.toStringAsFixed(1)} kg';
  }
}
