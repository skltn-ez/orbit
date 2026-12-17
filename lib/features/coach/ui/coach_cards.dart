import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/db/app_database.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/theme/orbit_sizes.dart';
import '../../../core/time/clock.dart';
import '../../../core/widgets/orbit_card.dart';
import '../../insights/providers/insights_providers.dart';
import '../../insights/ui/insight_cards.dart';
import '../../plan/providers/plan_providers.dart';
import '../../plan/ui/plan_exam_card.dart';
import '../../plan/ui/plan_next_up.dart';
import '../../wallet/providers/wallet_providers.dart';
import '../../wallet/ui/wallet_budget_card.dart';
import '../../wallet/ui/wallet_format.dart';
import '../../wallet/ui/wallet_summary_card.dart';
import '../domain/coach_card_tags.dart';
import '../providers/coach_providers.dart';
import 'cards/budget_projection_card.dart';
import 'cards/coach_weight_trend_card.dart';
import 'cards/focus_vs_goal_card.dart';
import 'cards/habit_whatif_card.dart';

/// One card a Coach reply asked for, drawn from the phone's own data.
///
/// Every id maps to the widget its tab already uses — a card can never
/// disagree with the tab, and nothing here goes near the network.
class CoachCardTile extends ConsumerWidget {
  const CoachCardTile({required this.card, super.key});

  /// The card the reply asked for: id plus validated parameters.
  final CoachCardRequest card;

  /// Where a tap on this card lands.
  static String routeOf(CoachCardRequest card) => switch (card.id) {
    CoachCardId.habitsWeek => '/today',
    CoachCardId.fuelToday => '/fuel',
    CoachCardId.weightTrend => '/fuel/weight',
    CoachCardId.walletMonth => '/wallet',
    CoachCardId.budgetStatus => '/wallet',
    CoachCardId.planToday => '/plan',
    CoachCardId.nextExam => '/plan',
    CoachCardId.habitWhatif => '/today',
    CoachCardId.budgetProjection => '/wallet',
    CoachCardId.focusVsGoal => '/focus/stats',
  };

  /// Tab routes switch branches with `go`; '/fuel/weight' is a pushed
  /// route — `push` keeps the chat underneath so Back returns to it
  /// instead of exiting the app.
  void _open(BuildContext context) {
    final route = routeOf(card);
    if (route == '/fuel/weight' || route == '/focus/stats') {
      context.push(route);
    } else {
      context.go(route);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tile = switch (card.id) {
      CoachCardId.habitsWeek => _insights(ref, (snapshot) {
        return HabitsInsightCard(
          snapshot: snapshot,
          compact: true,
          cardKey: Key('coach-card-${card.id.tag}'),
          onTap: () => _open(context),
        );
      }),
      CoachCardId.fuelToday => _insights(ref, (snapshot) {
        return FuelInsightCard(
          snapshot: snapshot,
          compact: true,
          cardKey: Key('coach-card-${card.id.tag}'),
          onTap: () => _open(context),
        );
      }),
      CoachCardId.weightTrend => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _open(context),
        child: CoachWeightTrendCard(
          initialDays: card.params['days'] as int? ?? 30,
          cardKey: Key('coach-card-${card.id.tag}'),
        ),
      ),
      CoachCardId.walletMonth => _walletMonth(
        ref,
        context,
        (month, _) => month.transactions.isEmpty
            ? const _CoachCardNote('Nothing spent this month yet.')
            : WalletSummaryCard(
                month: month,
                monthKey: ref.read(currentMonthProvider),
                isCurrent: true,
                todayDayKey: walletDayKeyOf(ref.read(clockProvider)()),
                compact: true,
                cardKey: Key('coach-card-${card.id.tag}'),
              ),
      ),
      CoachCardId.budgetStatus => _walletMonth(
        ref,
        context,
        (month, catById) => WalletBudgetCard(
          month: month,
          catById: catById,
          compact: true,
          cardKey: Key('coach-card-${card.id.tag}'),
        ),
      ),
      CoachCardId.planToday => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _open(context),
        child: PlanNextUpCard(cardKey: Key('coach-card-${card.id.tag}')),
      ),
      CoachCardId.nextExam => _nextExam(ref, card.id, context),
      CoachCardId.habitWhatif => _habitWhatif(card),
      CoachCardId.budgetProjection => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _open(context),
        child: BudgetProjectionCard(cardKey: Key('coach-card-${card.id.tag}')),
      ),
      CoachCardId.focusVsGoal => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _open(context),
        child: FocusVsGoalCard(
          days: card.params['days'] as int? ?? 30,
          cardKey: Key('coach-card-${card.id.tag}'),
        ),
      ),
    };

    return Semantics(
      button: true,
      label: 'Open ${_label(card.id)}',
      child: Padding(
        padding: EdgeInsets.only(
          top: context.orbitSpace.space2,
          bottom: context.orbitSpace.space1,
        ),
        child: tile,
      ),
    );
  }

  /// The habits / fuel cards need the chat's own period snapshot.
  Widget _insights(
    WidgetRef ref,
    Widget Function(InsightsSnapshot snapshot) build,
  ) {
    final snapshot = ref
        .watch(
          insightsSnapshotForPeriodProvider(ref.watch(coachPeriodProvider)),
        )
        .value;
    if (snapshot == null) {
      return const _CoachCardNote('Reading your data…');
    }
    return build(snapshot);
  }

  Widget _walletMonth(
    WidgetRef ref,
    BuildContext context,
    Widget Function(WalletMonth month, Map<int, MoneyCategory> catById) build,
  ) {
    final monthKey = ref.watch(currentMonthProvider);
    final month = ref.watch(walletMonthProvider(monthKey)).value;
    if (month == null) {
      return const _CoachCardNote('Reading your wallet…');
    }
    final cats = ref.watch(allWalletCategoriesProvider).value;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _open(context),
      child: build(month, {
        for (final category in cats ?? const <MoneyCategory>[])
          category.id: category,
      }),
    );
  }

  /// The what-if card needs its habit name; a hand-built request without
  /// params degrades to an honest note instead of a crash.
  Widget _habitWhatif(CoachCardRequest card) {
    final habit = card.params['habit'];
    if (habit is! String || habit.isEmpty) {
      return const _CoachCardNote('Missing habit for the what-if.');
    }
    return HabitWhatIfCard(
      habitName: habit,
      days: card.params['days'] as int? ?? 3,
      weeks: card.params['weeks'] as int? ?? 8,
      changeSchedule: card.params['schedule'] != 'keep',
    );
  }

  Widget _nextExam(WidgetRef ref, CoachCardId card, BuildContext context) {
    final exams = ref.watch(upcomingExamsProvider).value ?? const [];
    if (exams.isEmpty) {
      return const _CoachCardNote('No exam in the next 30 days.');
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _open(context),
      child: Align(
        alignment: Alignment.centerLeft,
        child: PlanExamCard(
          exam: exams.first,
          cardKey: Key('coach-card-${card.tag}'),
        ),
      ),
    );
  }

  static String _label(CoachCardId card) => switch (card) {
    CoachCardId.habitsWeek => 'Habits',
    CoachCardId.fuelToday => 'Fuel',
    CoachCardId.weightTrend => 'Weight',
    CoachCardId.walletMonth => 'Wallet',
    CoachCardId.budgetStatus => 'Budget',
    CoachCardId.planToday => 'Plan',
    CoachCardId.nextExam => 'Exam',
    CoachCardId.habitWhatif => 'What if',
    CoachCardId.budgetProjection => 'Budget projection',
    CoachCardId.focusVsGoal => 'Focus',
  };
}

/// Honest one-liner for a card with nothing to show yet.
class _CoachCardNote extends StatelessWidget {
  const _CoachCardNote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text_ = context.orbitText;
    final space = context.orbitSpace;
    return OrbitCard(
      child: Row(
        children: [
          Icon(
            LucideIcons.info,
            size: OrbitSizes.iconSmall,
            color: colors.muted,
          ),
          SizedBox(width: space.space2),
          Expanded(
            child: Text(
              text,
              style: text_.caption.copyWith(color: colors.muted),
            ),
          ),
        ],
      ),
    );
  }
}
