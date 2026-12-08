import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/db/app_database.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/kathmandu_day.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/add_fab.dart';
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
            // ---- day header ----
            Row(
              children: [
                Expanded(
                  child: Text('Fuel', style: text.screenTitle.copyWith(color: colors.ink)),
                ),
              ],
            ),
            SizedBox(height: space.space2),
            Row(
              children: [
                IconButton(
                  key: const Key('day-prev'),
                  icon: Icon(LucideIcons.chevronLeft, color: colors.ink),
                  onPressed: onPrev,
                ),
                Expanded(
                  child: Center(
                    child: Text(
                      fuelDayLabel(selectedDay, today),
                      style: text.rowTitle.copyWith(color: colors.ink),
                    ),
                  ),
                ),
                IconButton(
                  key: const Key('day-next'),
                  icon: Icon(
                    LucideIcons.chevronRight,
                    color: onNext == null ? colors.hairline : colors.ink,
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

            // ---- kcal card ----
            _KcalCard(
              day: day,
              weekStats: weekAsync.value,
              selectedDay: selectedDay,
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
                _FoodRow(entry: e, day: selectedDay),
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
// Kcal card
// ---------------------------------------------------------------------------

class _KcalCard extends StatelessWidget {
  const _KcalCard({
    required this.day,
    required this.weekStats,
    required this.selectedDay,
  });

  final FuelDay day;
  final FuelWeekStats? weekStats;
  final String selectedDay;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final target = day.kcalTarget;

    return OrbitCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Calories',
                  style: text.caption.copyWith(color: colors.muted),
                ),
              ),
              TextButton(
                onPressed: () => KcalTargetSheet.show(context),
                child: Text(
                  target == null ? 'Set target' : 'Edit target',
                  style: text.caption.copyWith(color: colors.food),
                ),
              ),
            ],
          ),
          if (target == null) ...[
            SizedBox(height: space.space2),
            Text(
              '${day.eatenKcal} kcal eaten',
              style: text.body.copyWith(color: colors.ink),
            ),
            SizedBox(height: space.space1),
            Text(
              'Set a daily calorie target to see what is left.',
              style: text.caption.copyWith(color: colors.muted),
            ),
          ] else ...[
            SizedBox(height: space.space1),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  _fmt(day.eatenKcal),
                  style: text.heroNumber.copyWith(color: colors.food),
                ),
                Padding(
                  padding: EdgeInsets.only(bottom: 6),
                  child: Text(
                    ' / ${_fmt(target)} kcal',
                    style: text.body.copyWith(color: colors.muted),
                  ),
                ),
              ],
            ),
            SizedBox(height: space.space1),
            Builder(
              builder: (context) {
                final remaining = target - day.eatenKcal;
                final over = remaining < 0;
                return Text(
                  over
                      ? '${_fmt(-remaining)} over'
                      : '${_fmt(remaining)} left',
                  style: text.body.copyWith(
                    color: over ? colors.alert : colors.muted,
                  ),
                );
              },
            ),
            SizedBox(height: space.space3),
            ClipRRect(
              borderRadius: BorderRadius.circular(radius.radiusRound),
              child: SizedBox(
                height: 6,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final frac = (day.eatenKcal / target).clamp(0.0, 1.0);
                    final over = day.eatenKcal > target;
                    return Stack(
                      children: [
                        Container(color: colors.hairline),
                        FractionallySizedBox(
                          widthFactor: frac,
                          child: Container(
                            color: over ? colors.alert : colors.food,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
            if (weekStats != null) ...[
              SizedBox(height: space.space2),
              Text(
                _weekCaption(weekStats!),
                style: text.caption.copyWith(color: colors.muted),
              ),
            ],
          ],
        ],
      ),
    );
  }

  String _weekCaption(FuelWeekStats s) {
    final parts = <String>[
      if (s.averageKcal7d != null)
        '7-day avg ${s.averageKcal7d!.round()} kcal',
      'on target ${s.onTargetDays7d}/7 days',
      '30d ${s.onTargetDays30d}/30',
    ];
    return parts.join(' · ');
  }

  static String _fmt(int n) => n.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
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
