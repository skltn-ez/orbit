import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/kathmandu_day.dart';
import '../../fuel/data/fuel_repository.dart';
import '../../fuel/engine/fuel_engine.dart' show FoodEntryInfo, WeightEntryInfo;
import '../../habits/data/habit_repository.dart';
import '../../habits/data/steps_repository.dart';
import '../../habits/engine/habit_engine.dart' show HabitInfo;
import '../../plan/data/plan_repository.dart';
import '../../plan/providers/plan_providers.dart'
    show planEventInfoOf, planItemInfoOf;
import '../../profile/data/profile_repository.dart';
import '../../wallet/data/wallet_repository.dart';
import '../../wallet/engine/wallet_engine.dart' show TransactionInfo;
import '../engine/insights_engine.dart';

export '../engine/insights_engine.dart'
    show
        BudgetState,
        FuelInsight,
        HabitsInsight,
        InsightsInput,
        InsightsPeriod,
        InsightsRange,
        InsightsSnapshot,
        PlanInsight,
        WalletInsight,
        coachContext,
        coachContextMaxChars,
        computeInsights,
        insightsExamHorizonDays,
        insightsRange;

/// The period the cards summarise. The Insights segment selector owns it.
final insightsPeriodProvider = StateProvider<InsightsPeriod>(
  (ref) => InsightsPeriod.week,
);

/// The habit the Insights filter chips show: an active habit's id and name.
typedef InsightsHabitChoice = ({int id, String name});

/// The active habits behind the filter chips, in the habit list's order.
final insightsHabitChoicesProvider = StreamProvider<List<InsightsHabitChoice>>(
  (ref) => ref.watch(habitRepositoryProvider).watchHabits().map(
    (rows) => [for (final habit in rows) (id: habit.id, name: habit.name)],
  ),
);

/// The chip the heatmap and stats show. Null is "All" (the default); an id is
/// one habit. Filtering happens in memory, so it never touches the database.
final insightsHabitFilterProvider = StateProvider<int?>((ref) => null);

/// The instant the tab treats as "now": from [nowTickProvider], so the day
/// key rolls over at midnight while the app stays open (falling back to the
/// clock on the first frame, before the tick has emitted). Same pattern as
/// the Plan tab's `planNowProvider`.
final insightsNowProvider = Provider<DateTime>(
  (ref) => ref.watch(nowTickProvider).value ?? ref.watch(clockProvider)(),
);

/// Today's 'YYYY-MM-DD' Kathmandu day key for the Insights tab.
final insightsTodayProvider = Provider<String>(
  (ref) => KathmanduDay.dayKey(ref.watch(insightsNowProvider)),
);

/// Combines any number of watch streams "latest of each": emits [combine]
/// once every stream has produced a value, and again whenever any of them
/// updates.
///
/// Drift watch streams never complete, so `Stream.asyncExpand` would stall
/// forever waiting for an outer stream (DECISIONS #18). This generalises the
/// two-stream `_combineLatest` helpers used by the other features, because
/// the Insights tab needs ten live inputs at once.
Stream<R> _combineAll<R>(
  List<Stream<Object?>> streams,
  R Function(List<Object?> values) combine,
) {
  late StreamController<R> controller;
  final subs = <StreamSubscription<Object?>>[];
  final values = List<Object?>.filled(streams.length, null);
  final has = List<bool>.filled(streams.length, false);

  void tryEmit() {
    if (has.contains(false)) return;
    controller.add(combine(List<Object?>.of(values)));
  }

  controller = StreamController<R>(
    onListen: () {
      for (var i = 0; i < streams.length; i++) {
        final index = i;
        subs.add(
          streams[index].listen((value) {
            values[index] = value;
            has[index] = true;
            tryEmit();
          }),
        );
      }
    },
    onCancel: () async {
      for (final sub in subs) {
        await sub.cancel();
      }
    },
  );
  return controller.stream;
}

HabitInfo _habitInfo(Habit habit, {bool hasSteps = false}) => HabitInfo(
  id: habit.id,
  kind: habit.kind,
  target: habit.target,
  scheduleMask: habit.scheduleMask,
  createdAtMs: habit.createdAt,
  archivedAtMs: habit.archivedAt,
  hasSteps: hasSteps,
  pausedFrom: habit.pausedFrom,
  pausedUntil: habit.pausedUntil,
);

FoodEntryInfo _foodInfo(FoodEntry entry) => FoodEntryInfo(
  day: entry.day,
  meal: entry.meal,
  name: entry.name,
  kcal: entry.kcal,
  proteinG: entry.proteinG,
  carbsG: entry.carbsG,
  fatG: entry.fatG,
);

TransactionInfo _txnInfo(Transaction txn) => TransactionInfo(
  day: txn.day,
  amountPaisa: txn.amountPaisa,
  kind: txn.kind,
  categoryId: txn.categoryId,
  note: txn.note,
);

/// Builds the snapshot stream for one period. Shared by [insightsProvider]
/// (the Insights tab's selected period) and [insightsSnapshotForPeriodProvider]
/// (the Coach chat's independent period chip).
Stream<InsightsSnapshot> _snapshotStream(Ref ref, InsightsPeriod period) {
  final habits = ref.watch(habitRepositoryProvider);
  final fuel = ref.watch(fuelRepositoryProvider);
  final wallet = ref.watch(walletRepositoryProvider);
  final plan = ref.watch(planRepositoryProvider);
  final profile = ref.watch(profileRepositoryProvider);

  final today = ref.watch(insightsTodayProvider);
  final month = today.substring(0, 7);

  return _combineAll(
    [
      habits.watchHabits(includeArchived: true),
      habits.watchAllHabitLogs(),
      fuel.watchFoodEntries(),
      fuel.watchWeightEntries(),
      profile.watchProfile(),
      wallet.watchTransactions(),
      wallet.watchCategories(includeArchived: true),
      wallet.watchMonthlyBudget(month),
      plan.watchItems(includeArchived: true),
      plan.watchEvents(),
      // Active steps per habit: a steps habit scores partial days as credit
      // in the aggregates, same as on its detail screen (DECISIONS #33).
      ref.watch(stepsRepositoryProvider).watchAllSteps(),
    ],
    (values) {
      final habitRows = values[0] as List<Habit>;
      final logRows = values[1] as List<HabitLog>;
      final foodRows = values[2] as List<FoodEntry>;
      final weightRows = values[3] as List<WeightEntry>;
      final profileRow = values[4] as ProfileData?;
      final txnRows = values[5] as List<Transaction>;
      final categoryRows = values[6] as List<MoneyCategory>;
      final budgetRow = values[7] as MonthlyBudget?;
      final itemRows = values[8] as List<PlanItem>;
      final eventRows = values[9] as List<PlanEvent>;
      final stepRows = values[10] as List<HabitStep>;
      final habitIdsWithSteps = {for (final step in stepRows) step.habitId};

      final logsByHabit = <int, Map<String, int>>{};
      for (final log in logRows) {
        (logsByHabit[log.habitId] ??= <String, int>{})[log.day] = log.value;
      }

      final input = InsightsInput(
        today: today,
        habits: [
          for (final habit in habitRows)
            _habitInfo(habit, hasSteps: habitIdsWithSteps.contains(habit.id)),
        ],
        habitNames: {for (final habit in habitRows) habit.id: habit.name},
        logsByHabit: logsByHabit,
        foodEntries: [for (final entry in foodRows) _foodInfo(entry)],
        weightEntries: [
          for (final entry in weightRows)
            WeightEntryInfo(day: entry.day, weightGrams: entry.weightGrams),
        ],
        kcalTarget: profileRow?.kcalTarget,
        transactions: [for (final txn in txnRows) _txnInfo(txn)],
        categoryNames: {for (final cat in categoryRows) cat.id: cat.name},
        monthBudgetPaisa: budgetRow?.amountPaisa,
        planItems: [for (final item in itemRows) planItemInfoOf(item)],
        planEvents: [for (final event in eventRows) planEventInfoOf(event)],
      );

      return computeInsights(input, period);
    },
  );
}

/// The whole period summary for the selected [insightsPeriodProvider] and
/// today. Emits again on any data change (habit, log, food, weight, profile,
/// transaction, category, budget, plan row) or when the period/today change.
final insightsProvider = StreamProvider<InsightsSnapshot>(
  (ref) => _snapshotStream(ref, ref.watch(insightsPeriodProvider)),
);

/// The same snapshot for an arbitrary period — the Coach chat picks its own
/// period without disturbing the Insights tab selector.
final insightsSnapshotForPeriodProvider =
    StreamProvider.family<InsightsSnapshot, InsightsPeriod>(
      (ref, period) => _snapshotStream(ref, period),
    );

/// The exact plain-text block the Coach would receive, or null while the
/// snapshot is still loading.
final coachContextProvider = Provider<String?>((ref) {
  final snapshot = ref.watch(insightsProvider).value;
  return snapshot == null ? null : coachContext(snapshot);
});

/// [coachContextProvider] for an arbitrary period (the chat screen).
final coachContextForPeriodProvider = Provider.family<String?, InsightsPeriod>((
  ref,
  period,
) {
  final snapshot = ref.watch(insightsSnapshotForPeriodProvider(period)).value;
  return snapshot == null ? null : coachContext(snapshot);
});
