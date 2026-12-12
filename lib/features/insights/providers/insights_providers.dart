import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart';
import '../../../core/prefs/prefs_providers.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/kathmandu_day.dart';
import '../../../core/time/week_start.dart'
    show startOfWeekKey, weekRowOf;
import '../../fuel/data/fuel_repository.dart';
import '../../fuel/engine/fuel_engine.dart' show FoodEntryInfo, WeightEntryInfo;
import '../../focus/data/focus_repository.dart';
import '../../focus/domain/focus_info.dart' show FocusSessionInfo;
import '../../habits/data/habit_repository.dart';
import '../../habits/data/steps_repository.dart';
import '../../habits/engine/habit_engine.dart'
    show
        HabitInfo,
        addDays,
        computeHabitStats,
        habitCompletionCounts,
        habitHeatmap;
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
        FocusHabitMinutes,
        FocusInsight,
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

/// The habit the Insights filter chips show: an active habit's id, name and
/// stored icon (Lucide name or emoji; null when unset).
typedef InsightsHabitChoice = ({int id, String name, String? icon});

/// The active habits behind the filter chips, in the habit list's order.
final insightsHabitChoicesProvider = StreamProvider<List<InsightsHabitChoice>>(
  (ref) => ref
      .watch(habitRepositoryProvider)
      .watchHabits()
      .map(
        (rows) => [
          for (final habit in rows)
            (id: habit.id, name: habit.name, icon: habit.icon),
        ],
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
  final focus = ref.watch(focusRepositoryProvider);

  final today = ref.watch(insightsTodayProvider);
  final firstWeekday = ref.watch(weekStartWeekdayProvider);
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
      // Focus sessions feed the Coach context's Focus line; the engine
      // keeps only minutes and habit ids — never titles or notes.
      focus.watchFocusSessions(),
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
      final focusRows = values[11] as List<FocusSession>;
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
        focusSessions: [
          for (final session in focusRows)
            FocusSessionInfo(
              startedAtMs: session.startedAt,
              endedAtMs: session.endedAt,
              habitId: session.habitId,
            ),
        ],
      );

      return computeInsights(input, period, firstWeekday: firstWeekday);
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

// ---------------------------------------------------------------------------
// Habit window: the heatmap, the stats tiles and the weekday bars
// ---------------------------------------------------------------------------

/// Days the heatmap, stats and weekday bars look back over (today included).
const int insightsWindowDays = 90;

/// Week-aligned weeks [habitHeatmap] needs so its first week reaches back
/// past the first window day (90 days can start up to six days earlier).
const int _insightsHeatWeeks = 15;

/// Full intensity from [habitHeatmap] (done); partial days are 1..2.
const int _fullIntensity = 3;

/// Active habits and their logs for every chip. Filtering happens in memory.
typedef InsightsHabitRows = ({
  List<HabitInfo> habits,
  Map<int, String> names,
  Map<int, Map<String, int>> logsByHabit,
});

final insightsHabitRowsProvider = StreamProvider<InsightsHabitRows>((ref) {
  final habits = ref.watch(habitRepositoryProvider);
  return _combineAll(
    [
      habits.watchHabits(),
      habits.watchAllHabitLogs(),
      ref.watch(stepsRepositoryProvider).watchAllSteps(),
    ],
    (values) {
      final habitRows = values[0] as List<Habit>;
      final logRows = values[1] as List<HabitLog>;
      final stepRows = values[2] as List<HabitStep>;
      final habitIdsWithSteps = {for (final step in stepRows) step.habitId};
      final logsByHabit = <int, Map<String, int>>{};
      for (final log in logRows) {
        (logsByHabit[log.habitId] ??= <String, int>{})[log.day] = log.value;
      }
      return (
        habits: [
          for (final habit in habitRows)
            _habitInfo(habit, hasSteps: habitIdsWithSteps.contains(habit.id)),
        ],
        names: {for (final habit in habitRows) habit.id: habit.name},
        logsByHabit: logsByHabit,
      );
    },
  );
});

/// One heatmap day. [row] is the position inside a Week starts week
/// (0 = first weekday); [column] is the week-aligned column, 0 = the oldest.
/// [level] is null for a blank cell (outside the window, before the habit
/// started, or unscheduled), else 0 (scheduled, not done) to 3 (done).
typedef InsightsHeatCell = ({String day, int row, int column, int? level});

/// The 90-day summary for one habit filter (or All).
class InsightsWindow {
  const InsightsWindow({
    required this.name,
    required this.cells,
    required this.completions,
    required this.scheduled,
    required this.currentStreak,
    required this.bestStreak,
    required this.weekdayRates,
  });

  /// The habit name for one chip, or null for All.
  final String? name;

  /// Oldest week-start-aligned cell first; column-major (7 rows per week).
  final List<InsightsHeatCell> cells;

  final int completions;
  final int scheduled;

  /// Best current and best-ever streak across the filtered habits.
  final int currentStreak;
  final int bestStreak;

  /// Completion rate (0..1) per weekday in Week starts order. Null when
  /// nothing was scheduled on that weekday inside the window.
  final List<double?> weekdayRates;

  /// Completion percent over the window; null when nothing was scheduled.
  int? get completionPct =>
      scheduled == 0 ? null : (100 * completions / scheduled).round();
}

class _DayTally {
  int scheduled = 0;
  double credit = 0;
}

InsightsWindow _windowFor(
  InsightsHabitRows rows,
  int? filter,
  String today,
  int firstWeekday,
) {
  final from = addDays(today, -(insightsWindowDays - 1));
  final firstWeekStart = startOfWeekKey(from, firstWeekday);
  final selected = [
    for (final habit in rows.habits)
      if (filter == null || habit.id == filter) habit,
  ];

  final tallies = <String, _DayTally>{};
  var completions = 0;
  var scheduled = 0;
  var currentStreak = 0;
  var bestStreak = 0;

  for (final habit in selected) {
    final logs = rows.logsByHabit[habit.id] ?? const <String, int>{};
    final counts = habitCompletionCounts(habit, logs, from, today, today);
    completions += counts.done;
    scheduled += counts.scheduled;

    final stats = computeHabitStats(habit, logs, today);
    currentStreak = math.max(currentStreak, stats.currentStreak);
    bestStreak = math.max(bestStreak, stats.bestStreak);

    for (final cell in habitHeatmap(
      habit,
      logs,
      today,
      weeks: _insightsHeatWeeks,
      firstWeekday: firstWeekday,
    )) {
      final intensity = cell.intensity;
      if (intensity == null || cell.day.compareTo(from) < 0) continue;
      // A pending today is out of both the rates and the cell (DECISIONS #16),
      // as in the completion counts above.
      if (cell.day == today && intensity < _fullIntensity) continue;
      final tally = tallies.putIfAbsent(cell.day, _DayTally.new);
      tally.scheduled++;
      tally.credit += intensity / _fullIntensity;
    }
  }

  final weekdayScheduled = List<int>.filled(7, 0);
  final weekdayCredit = List<double>.filled(7, 0);
  final cells = <InsightsHeatCell>[];
  var index = 0;
  for (
    var day = firstWeekStart;
    day.compareTo(today) <= 0;
    day = addDays(day, 1), index++
  ) {
    final tally = tallies[day];
    final row = weekRowOf(day, firstWeekday);
    int? level;
    if (tally != null && tally.scheduled > 0) {
      final ratio = tally.credit / tally.scheduled;
      level = switch (ratio) {
        <= 0 => 0,
        < 0.5 => 1,
        < 1 => 2,
        _ => 3,
      };
      weekdayScheduled[row] += tally.scheduled;
      weekdayCredit[row] += tally.credit;
    }
    cells.add((day: day, row: row, column: index ~/ 7, level: level));
  }

  return InsightsWindow(
    name: filter == null ? null : rows.names[filter],
    cells: cells,
    completions: completions,
    scheduled: scheduled,
    currentStreak: currentStreak,
    bestStreak: bestStreak,
    weekdayRates: [
      for (var w = 0; w < 7; w++)
        weekdayScheduled[w] == 0
            ? null
            : weekdayCredit[w] / weekdayScheduled[w],
    ],
  );
}

/// The window summary for the chosen chip. A filter whose habit is gone
/// (archived) falls back to All, like the chip row does. Null while loading.
final insightsWindowProvider = Provider<InsightsWindow?>((ref) {
  final rows = ref.watch(insightsHabitRowsProvider).value;
  if (rows == null) return null;
  final chosen = ref.watch(insightsHabitFilterProvider);
  final filter = rows.habits.any((habit) => habit.id == chosen) ? chosen : null;
  return _windowFor(
    rows,
    filter,
    ref.watch(insightsTodayProvider),
    ref.watch(weekStartWeekdayProvider),
  );
});
