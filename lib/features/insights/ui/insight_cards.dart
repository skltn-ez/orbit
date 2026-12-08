import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/money/paisa.dart';
import '../../../core/theme/orbit_theme.dart';
import '../engine/insights_engine.dart';
import 'insight_card.dart';

/// The four Insights area cards, extracted so the Coach chat can show the
/// exact same card (only [compact]) instead of a second copy of the maths.
///
/// Colour is always the area colour passed in from the theme — the cards
/// never look it up themselves.
class HabitsInsightCard extends StatelessWidget {
  const HabitsInsightCard({
    required this.snapshot,
    this.compact = false,
    this.onTap,
    this.cardKey,
    super.key,
  });

  final InsightsSnapshot snapshot;
  final bool compact;
  final VoidCallback? onTap;
  final Key? cardKey;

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
      key: cardKey ?? const Key('insights-card-habits'),
      color: colors.habit,
      label: 'Habits',
      icon: LucideIcons.checkCircle2,
      number: h.completionPct == null ? '—' : '${h.completionPct}%',
      numberValue: h.completionPct,
      numberFormat: (v) => '${v.round()}%',
      caption: caption,
      progress: h.completionPct == null ? null : h.completionPct! / 100,
      compact: compact,
      onTap: onTap ?? () => context.go('/today'),
    );
  }
}

class FuelInsightCard extends StatelessWidget {
  const FuelInsightCard({
    required this.snapshot,
    this.compact = false,
    this.onTap,
    this.cardKey,
    super.key,
  });

  final InsightsSnapshot snapshot;
  final bool compact;
  final VoidCallback? onTap;
  final Key? cardKey;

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
      if (f.weightChangeGrams != null) '${kgSigned(f.weightChangeGrams!)} kg',
    ];

    return InsightCard(
      key: cardKey ?? const Key('insights-card-fuel'),
      color: colors.food,
      label: 'Fuel',
      icon: LucideIcons.flame,
      number: f.averageKcal == null ? '—' : '${f.averageKcal} kcal',
      numberValue: f.averageKcal,
      numberFormat: (v) => '${v.round()} kcal',
      caption: empty
          ? 'Nothing logged yet. Tap to add food.'
          : 'on ${f.loggedDays} logged days'
                '${line2.isEmpty ? '' : '\n${line2.join(' · ')}'}',
      compact: compact,
      onTap: onTap ?? () => context.go('/fuel'),
    );
  }
}

class MoneyInsightCard extends StatelessWidget {
  const MoneyInsightCard({
    required this.snapshot,
    this.compact = false,
    this.onTap,
    this.cardKey,
    super.key,
  });

  final InsightsSnapshot snapshot;
  final bool compact;
  final VoidCallback? onTap;
  final Key? cardKey;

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
        spendComparison(snapshot.range.period, w.spentPaisa, w.previousSpentPaisa!),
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
      key: cardKey ?? const Key('insights-card-money'),
      color: over ? colors.alert : colors.money,
      label: 'Money',
      icon: LucideIcons.wallet,
      number: empty ? '—' : formatPaisa(w.spentPaisa),
      numberValue: empty ? null : w.spentPaisa,
      numberFormat: (v) => formatPaisa(v.round()),
      caption: empty ? 'No transactions yet.' : lines.join('\n'),
      progress: w.monthUsage.state == BudgetState.none
          ? null
          : w.monthUsage.ratio.clamp(0.0, 1.0),
      compact: compact,
      onTap: onTap ?? () => context.go('/wallet'),
    );
  }
}

class PlanInsightCard extends StatelessWidget {
  const PlanInsightCard({
    required this.snapshot,
    this.compact = false,
    this.onTap,
    this.cardKey,
    super.key,
  });

  final InsightsSnapshot snapshot;
  final bool compact;
  final VoidCallback? onTap;
  final Key? cardKey;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final p = snapshot.plan;
    final empty =
        p.classCount + p.trainingCount + p.examCount == 0 &&
        p.nextExamName == null;

    return InsightCard(
      key: cardKey ?? const Key('insights-card-plan'),
      color: colors.train,
      label: 'Plan',
      icon: LucideIcons.calendarDays,
      number: '${p.classCount} class${p.classCount == 1 ? '' : 'es'}',
      numberValue: p.classCount,
      numberFormat: (v) => '${v.round()} class${v.round() == 1 ? '' : 'es'}',
      caption: empty
          ? 'Nothing planned yet. Tap to add a class.'
          : '${p.trainingCount} training · ${p.examCount} exam'
                '\n'
                '${p.nextExamName == null ? 'No upcoming exam' : 'Next ${p.nextExamName} in ${p.nextExamDaysAhead} days'}',
      compact: compact,
      onTap: onTap ?? () => context.go('/plan'),
    );
  }
}

// ---------------------------------------------------------------------------
// Format helpers shared by the cards (moved here with them)
// ---------------------------------------------------------------------------

/// Grams as a signed kilogram string with one decimal: -300 -> "-0.3".
String kgSigned(int grams) {
  final kg = (grams.abs() / 1000).toStringAsFixed(1);
  return grams < 0 ? '-$kg' : '+$kg';
}

/// "Rs 140 more than last week" for the period the card shows.
String spendComparison(InsightsPeriod period, int spent, int previous) {
  final delta = spent - previous;
  if (delta == 0) return 'Same as last period';
  final word = delta > 0 ? 'more' : 'less';
  final against = period == InsightsPeriod.week ? 'last week' : 'before';
  return '${formatPaisa(delta.abs())} $word than $against';
}
