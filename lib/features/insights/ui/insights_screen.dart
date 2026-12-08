import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/money/paisa.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/orbit_card.dart';
import '../../../core/widgets/segmented_selector.dart';
import '../../../features/shell/empty_tab_scaffold.dart';
import '../providers/insights_providers.dart';
import 'insight_card.dart';

/// Insights — one card per life area for the selected period, in that area's
/// Blocks colour (lilac habits, yellow food, green money, blue plan; coral
/// only when the month is over budget). Lilac `habit` is the owner colour.
class InsightsScreen extends ConsumerWidget {
  const InsightsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final period = ref.watch(insightsPeriodProvider);
    final snapshotAsync = ref.watch(insightsProvider);

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: space.space5,
          right: space.space5,
          top: space.space4,
          bottom: EmptyTabScaffold.navBarReserve,
        ),
        child: ListView(
          children: [
            Text(
              'Insights',
              style: text.screenTitle.copyWith(color: colors.ink),
            ),
            SizedBox(height: space.space3),
            SegmentedSelector(
              key: const Key('insights-period'),
              segments: const [
                OrbitSegment(label: 'Week'),
                OrbitSegment(label: '30 days'),
              ],
              selectedIndex: period.index,
              accentColor: colors.habit,
              onSelected: (index) =>
                  ref.read(insightsPeriodProvider.notifier).state =
                      InsightsPeriod.values[index],
            ),
            SizedBox(height: space.space4),
            snapshotAsync.when(
              loading: () => Padding(
                padding: EdgeInsets.symmetric(vertical: space.space6),
                child: const Center(child: CircularProgressIndicator()),
              ),
              error: (error, _) => Text(
                '$error',
                style: text.body.copyWith(color: colors.alert),
              ),
              data: (snapshot) => Column(
                children: [
                  _HabitsCard(snapshot: snapshot),
                  SizedBox(height: space.space3),
                  _FuelCard(snapshot: snapshot),
                  SizedBox(height: space.space3),
                  _MoneyCard(snapshot: snapshot),
                  SizedBox(height: space.space3),
                  _PlanCard(snapshot: snapshot),
                ],
              ),
            ),
            SizedBox(height: space.space4),
            OutlinedButton.icon(
              key: const Key('insights-coach-context'),
              onPressed: () => context.push('/insights/coach-context'),
              icon: const Icon(LucideIcons.eye, size: 18),
              label: const Text('What Coach sees'),
            ),
            SizedBox(height: space.space3),
            const _CoachRow(),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Cards
// ---------------------------------------------------------------------------

class _HabitsCard extends StatelessWidget {
  const _HabitsCard({required this.snapshot});

  final InsightsSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final h = snapshot.habits;
    final empty = h.activeHabits == 0;

    final caption = empty
        ? 'No habits yet. Tap to add your first.'
        : <String>[
            '${h.doneDays} of ${h.scheduledDays} scheduled days'
                '${h.averageStrength == null ? '' : ' · avg strength ${h.averageStrength}'}',
            if (h.bestHabitName != null && h.weakestHabitName != null)
              'Best ${h.bestHabitName} ${h.bestHabitStrength} · weakest '
                  '${h.weakestHabitName} ${h.weakestHabitStrength}',
          ].join('\n');

    return InsightCard(
      key: const Key('insights-card-habits'),
      color: colors.habit,
      label: 'Habits',
      icon: LucideIcons.checkCircle2,
      number: h.completionPct == null ? '—' : '${h.completionPct}%',
      caption: caption,
      progress: h.completionPct == null ? null : h.completionPct! / 100,
      onTap: () => context.go('/today'),
    );
  }
}

class _FuelCard extends StatelessWidget {
  const _FuelCard({required this.snapshot});

  final InsightsSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final f = snapshot.fuel;
    final empty =
        f.averageKcal == null &&
        f.onTargetDays == null &&
        f.weightChangeGrams == null;

    final line2 = <String>[
      if (f.onTargetDays != null)
        '${f.onTargetDays} of ${f.loggedDays} on target',
      if (f.weightChangeGrams != null) '${_kg(f.weightChangeGrams!)} kg',
    ];

    return InsightCard(
      key: const Key('insights-card-fuel'),
      color: colors.food,
      label: 'Fuel',
      icon: LucideIcons.flame,
      number: f.averageKcal == null ? '—' : '${f.averageKcal} kcal',
      caption: empty
          ? 'Nothing logged yet. Tap to add food.'
          : 'on ${f.loggedDays} logged days'
                '${line2.isEmpty ? '' : '\n${line2.join(' · ')}'}',
      onTap: () => context.go('/fuel'),
    );
  }
}

class _MoneyCard extends StatelessWidget {
  const _MoneyCard({required this.snapshot});

  final InsightsSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final w = snapshot.wallet;
    final over = w.monthUsage.state == BudgetState.over;
    final empty =
        w.spentPaisa == 0 &&
        w.previousSpentPaisa == null &&
        w.topCategoryName == null &&
        w.monthUsage.state == BudgetState.none;

    final lines = <String>[
      if (w.previousSpentPaisa != null)
        _spendComparison(
          snapshot.range.period,
          w.spentPaisa,
          w.previousSpentPaisa!,
        ),
      if (w.topCategoryName != null)
        'Top ${w.topCategoryName} ${formatPaisa(w.topCategoryPaisa ?? 0)}',
      switch (w.monthUsage.state) {
        BudgetState.none => 'No budget set this month',
        BudgetState.over =>
          'Over budget by ${formatPaisa(-w.monthUsage.remaining)}',
        _ => '${(w.monthUsage.ratio * 100).round()}% of budget used',
      },
    ];

    return InsightCard(
      key: const Key('insights-card-money'),
      color: over ? colors.alert : colors.money,
      label: 'Money',
      icon: LucideIcons.wallet,
      number: empty ? '—' : formatPaisa(w.spentPaisa),
      caption: empty ? 'No transactions yet.' : lines.join('\n'),
      progress: w.monthUsage.state == BudgetState.none
          ? null
          : w.monthUsage.ratio.clamp(0.0, 1.0),
      onTap: () => context.go('/wallet'),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.snapshot});

  final InsightsSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final p = snapshot.plan;
    final empty =
        p.classCount + p.trainingCount + p.examCount == 0 &&
        p.nextExamName == null;

    return InsightCard(
      key: const Key('insights-card-plan'),
      color: colors.train,
      label: 'Plan',
      icon: LucideIcons.calendarDays,
      number: '${p.classCount} class${p.classCount == 1 ? '' : 'es'}',
      caption: empty
          ? 'Nothing planned yet. Tap to add a class.'
          : '${p.trainingCount} training · ${p.examCount} exam'
                '\n'
                '${p.nextExamName == null ? 'No upcoming exam' : 'Next ${p.nextExamName} in ${p.nextExamDaysAhead} days'}',
      onTap: () => context.go('/plan'),
    );
  }
}

/// Coach entry — opens the Phase 6b chat.
class _CoachRow extends StatelessWidget {
  const _CoachRow();

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;

    return Semantics(
      button: true,
      label: 'Coach',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => context.push('/insights/coach'),
        child: OrbitCard(
          key: const Key('insights-coach'),
          child: Row(
            children: [
              Icon(LucideIcons.sparkles, size: 20, color: colors.habit),
              SizedBox(width: space.space3),
              Expanded(
                child: Text(
                  'Coach',
                  style: text.rowTitle.copyWith(color: colors.ink),
                ),
              ),
              Icon(
                LucideIcons.chevronRight,
                color: colors.muted,
                size: 18,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Format helpers
// ---------------------------------------------------------------------------

String _kg(int grams) {
  final kg = (grams.abs() / 1000).toStringAsFixed(1);
  return grams < 0 ? '-$kg' : '+$kg';
}

String _spendComparison(InsightsPeriod period, int spent, int previous) {
  final delta = spent - previous;
  if (delta == 0) return 'Same as last period';
  final word = delta > 0 ? 'more' : 'less';
  final against = period == InsightsPeriod.week ? 'last week' : 'before';
  return '${formatPaisa(delta.abs())} $word than $against';
}
