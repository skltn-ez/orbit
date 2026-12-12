/// Pure-Dart Insights engine — one period summary per life area plus the
/// compact plain-text block a future Coach would receive.
///
/// No Flutter imports, no drift/DB imports, no `DateTime.now()`: "today" is
/// a 'YYYY-MM-DD' day key supplied by the caller. It never re-implements the
/// area math — habits, fuel, wallet and plan rules all come from their own
/// engines (see docs/phase6/INSIGHTS_SPEC.md).
library;

import '../../../core/money/paisa.dart';
import '../../../core/time/kathmandu_day.dart';
import '../../../core/time/week_start.dart' show startOfWeekKey;
import '../../focus/domain/focus_info.dart'
    show
        FocusSessionInfo,
        focusMinutesByHabitInRange,
        focusMinutesInRange;
import '../../fuel/engine/fuel_engine.dart'
    show
        FoodEntryInfo,
        WeightEntryInfo,
        averageKcal,
        onTargetDays,
        weightChangeGrams;
import '../../habits/engine/habit_engine.dart'
    show HabitInfo, addDays, habitCompletionCounts, habitStrength;
import '../../plan/engine/plan_engine.dart'
    show PlanEventInfo, PlanItemInfo, PlanKind, occurrencesForDay;
import '../../wallet/engine/wallet_engine.dart'
    show
        BudgetState,
        BudgetUsage,
        TransactionInfo,
        budgetUsage,
        monthLabel,
        monthTotals;

/// The snapshot carries wallet budget usage, so the wallet engine's budget
/// types travel with it — callers never re-import the wallet engine for them.
export '../../wallet/engine/wallet_engine.dart' show BudgetState, BudgetUsage;

/// Which window the cards summarise.
enum InsightsPeriod {
  /// This week: the Week starts day .. today (one day on that weekday).
  week,

  /// The last 30 days: today-29 .. today.
  thirtyDays,
}

/// An inclusive day range ending today.
class InsightsRange {
  const InsightsRange({
    required this.period,
    required this.fromDay,
    required this.toDay,
    required this.today,
    required this.dayCount,
  });

  final InsightsPeriod period;

  /// First day of the period ('YYYY-MM-DD').
  final String fromDay;

  /// Last day of the period — always today.
  final String toDay;

  /// Today's day key (the period never looks past it).
  final String today;

  /// Number of days in the period, today included (7 or less / 30).
  final int dayCount;

  /// 'week' | '30 days' — the word used in the coach context.
  String get periodWord => switch (period) {
    InsightsPeriod.week => 'week',
    InsightsPeriod.thirtyDays => '30 days',
  };
}

/// The period's range for [today].
///
/// A week starts on [firstWeekday] (`DateTime.weekday`, Mon=1 default — the
/// "Week starts" preference) and is cut at today, so on that weekday it is a
/// one-day period and on the last weekday the full seven days. 30 days is a
/// rolling window.
InsightsRange insightsRange(
  InsightsPeriod period,
  String today, {
  int firstWeekday = 1,
}) {
  final fromDay = switch (period) {
    InsightsPeriod.week => startOfWeekKey(today, firstWeekday),
    InsightsPeriod.thirtyDays => addDays(today, -29),
  };
  return InsightsRange(
    period: period,
    fromDay: fromDay,
    toDay: today,
    today: today,
    dayCount: _dayCount(fromDay, today),
  );
}

int _dayCount(String fromDay, String toDay) {
  final a = KathmanduDay.fromDayKey(fromDay)!;
  final b = KathmanduDay.fromDayKey(toDay)!;
  return DateTime.utc(
        b.year,
        b.month,
        b.day,
      ).difference(DateTime.utc(a.year, a.month, a.day)).inDays +
      1;
}

/// Everything the engine needs, already adapted from drift rows by the
/// provider layer. All lists may be empty (a brand-new app).
class InsightsInput {
  const InsightsInput({
    required this.today,
    this.habits = const [],
    this.habitNames = const {},
    this.logsByHabit = const {},
    this.foodEntries = const [],
    this.weightEntries = const [],
    this.kcalTarget,
    this.transactions = const [],
    this.categoryNames = const {},
    this.monthBudgetPaisa,
    this.planItems = const [],
    this.planEvents = const [],
    this.focusSessions = const [],
  });

  /// 'YYYY-MM-DD' Kathmandu day key.
  final String today;

  /// Habits including archived ones (aggregates skip the archived).
  final List<HabitInfo> habits;

  /// habitId -> habit name ([HabitInfo] carries no name).
  final Map<int, String> habitNames;

  /// habitId -> (day -> value).
  final Map<int, Map<String, int>> logsByHabit;

  final List<FoodEntryInfo> foodEntries;
  final List<WeightEntryInfo> weightEntries;

  /// Daily calorie target from the profile (null = unset).
  final int? kcalTarget;

  /// Wallet transactions of **all** months — the engine filters by range and
  /// by the current month for the budget state.
  final List<TransactionInfo> transactions;

  /// categoryId -> display name (top expense category).
  final Map<int, String> categoryNames;

  /// Current month's overall budget in paisa (null = unset).
  final int? monthBudgetPaisa;

  final List<PlanItemInfo> planItems;
  final List<PlanEventInfo> planEvents;

  /// Focus sessions of any age — the engine filters by the period range.
  /// Carries no titles or notes, so nothing private can leak through it.
  final List<FocusSessionInfo> focusSessions;
}

/// Habit numbers for the period. Aggregates cover active habits only.
class HabitsInsight {
  const HabitsInsight({
    required this.activeHabits,
    required this.completionPct,
    required this.scheduledDays,
    required this.doneDays,
    required this.averageStrength,
    this.bestHabitName,
    this.bestHabitStrength,
    this.weakestHabitName,
    this.weakestHabitStrength,
  });

  /// Unarchived habits.
  final int activeHabits;

  /// `done / scheduled` across active habits, 0..100; null when no day in
  /// the period counted (no habit scheduled, or everything pending today).
  final int? completionPct;

  final int scheduledDays;
  final int doneDays;

  /// Mean of the active habits' strengths, rounded; null when no habit has
  /// a strength yet.
  final int? averageStrength;

  final String? bestHabitName;
  final int? bestHabitStrength;
  final String? weakestHabitName;
  final int? weakestHabitStrength;
}

/// Fuel numbers for the period. Unlogged days are never zero.
class FuelInsight {
  const FuelInsight({
    required this.averageKcal,
    required this.loggedDays,
    required this.onTargetDays,
    required this.weightChangeGrams,
  });

  /// Mean kcal over days that had entries, rounded; null when nothing was
  /// logged in the period.
  final int? averageKcal;

  /// Days in the period with at least one food entry.
  final int loggedDays;

  /// Days within +-10% of the kcal target; null when no target is set.
  final int? onTargetDays;

  /// Latest weigh-in minus the weigh-in nearest the period start (+-3
  /// days). Null when it cannot be computed.
  final int? weightChangeGrams;
}

/// Wallet numbers: the period, the previous equal period, and the current
/// month's overall budget.
class WalletInsight {
  const WalletInsight({
    required this.spentPaisa,
    required this.previousSpentPaisa,
    required this.topCategoryName,
    required this.topCategoryPaisa,
    required this.monthBudgetPaisa,
    required this.monthUsage,
    required this.month,
  });

  /// Expense total inside the period.
  final int spentPaisa;

  /// Expense total of the same-length period right before it; null when
  /// that period had no expenses.
  final int? previousSpentPaisa;

  /// Biggest expense category in the period (null when no expenses).
  final String? topCategoryName;
  final int? topCategoryPaisa;

  /// Current month's overall budget in paisa (0 when unset).
  final int monthBudgetPaisa;

  /// Current month's overall budget usage (`state none` when unset).
  final BudgetUsage monthUsage;

  /// Current month key 'YYYY-MM'.
  final String month;

  /// spent - previous, null when there is no previous spend.
  int? get deltaPaisa =>
      previousSpentPaisa == null ? null : spentPaisa - previousSpentPaisa!;
}

/// Plan numbers for the period plus the next exam.
class PlanInsight {
  const PlanInsight({
    required this.classCount,
    required this.trainingCount,
    required this.examCount,
    this.nextExamName,
    this.nextExamDaysAhead,
  });

  final int classCount;
  final int trainingCount;
  final int examCount;

  /// Soonest exam-kind occurrence on or after today (null when there is
  /// none inside [insightsExamHorizonDays]).
  final String? nextExamName;

  /// 0 = today, 1 = tomorrow, …
  final int? nextExamDaysAhead;
}

/// Focus minutes for the period, split per habit (names resolved).
class FocusHabitMinutes {
  const FocusHabitMinutes({required this.name, required this.minutes});

  final String name;
  final int minutes;
}

class FocusInsight {
  const FocusInsight({required this.totalMinutes, required this.byHabit});

  /// All focused minutes in the period, free sessions included.
  final int totalMinutes;

  /// Minutes per habit, sorted by minutes desc then name; only habits with
  /// focus time in the period appear.
  final List<FocusHabitMinutes> byHabit;
}

/// One period summary: the range plus the five areas.
class InsightsSnapshot {
  const InsightsSnapshot({
    required this.range,
    required this.habits,
    required this.fuel,
    required this.wallet,
    required this.plan,
    required this.focus,
  });

  final InsightsRange range;
  final HabitsInsight habits;
  final FuelInsight fuel;
  final WalletInsight wallet;
  final PlanInsight plan;
  final FocusInsight focus;

  /// True when no area has anything to show yet (a brand-new app).
  bool get isEmpty =>
      habits.activeHabits == 0 &&
      fuel.averageKcal == null &&
      fuel.weightChangeGrams == null &&
      wallet.spentPaisa == 0 &&
      wallet.previousSpentPaisa == null &&
      plan.classCount == 0 &&
      plan.trainingCount == 0 &&
      plan.examCount == 0 &&
      plan.nextExamName == null &&
      focus.totalMinutes == 0;
}

/// How far ahead [computeInsights] looks for the next exam.
const int insightsExamHorizonDays = 90;

// ---------------------------------------------------------------------------
// Public API
// ---------------------------------------------------------------------------

/// Builds the period summary from [input] for [period]. [firstWeekday] is
/// the Week starts choice (Mon=1 default).
InsightsSnapshot computeInsights(
  InsightsInput input,
  InsightsPeriod period, {
  int firstWeekday = 1,
}) {
  final range = insightsRange(period, input.today, firstWeekday: firstWeekday);
  return InsightsSnapshot(
    range: range,
    habits: _habits(input, range),
    fuel: _fuel(input, range),
    wallet: _wallet(input, range),
    plan: _plan(input, range),
    focus: _focus(input, range),
  );
}

FocusInsight _focus(InsightsInput input, InsightsRange range) {
  final byHabitId = focusMinutesByHabitInRange(
    input.focusSessions,
    range.fromDay,
    range.toDay,
  );
  final byHabit = [
    for (final entry in byHabitId.entries)
      if (entry.value > 0 && input.habitNames[entry.key] != null)
        FocusHabitMinutes(
          name: input.habitNames[entry.key]!,
          minutes: entry.value,
        ),
  ]..sort((a, b) {
      final byMinutes = b.minutes.compareTo(a.minutes);
      return byMinutes != 0 ? byMinutes : a.name.compareTo(b.name);
    });
  return FocusInsight(
    totalMinutes: focusMinutesInRange(
      input.focusSessions,
      range.fromDay,
      range.toDay,
    ),
    byHabit: byHabit,
  );
}

HabitsInsight _habits(InsightsInput input, InsightsRange range) {
  final active = [
    for (final habit in input.habits)
      if (habit.archivedAtMs == null) habit,
  ];

  var scheduled = 0;
  var done = 0;
  var strengthSum = 0;
  var strengthCount = 0;
  final strengths = <({int id, String name, int strength})>[];

  for (final habit in active) {
    final logs = input.logsByHabit[habit.id] ?? const <String, int>{};
    final counts = habitCompletionCounts(
      habit,
      logs,
      range.fromDay,
      range.toDay,
      range.today,
    );
    scheduled += counts.scheduled;
    done += counts.done;
    final strength = habitStrength(habit, logs, range.today);
    if (strength != null) {
      strengthSum += strength;
      strengthCount++;
      strengths.add((
        id: habit.id,
        name: _habitName(habit, input),
        strength: strength,
      ));
    }
  }

  ({int id, String name, int strength})? best;
  ({int id, String name, int strength})? weakest;
  for (final entry in strengths) {
    if (best == null || _beats(entry, best, higher: true)) best = entry;
    if (weakest == null || _beats(entry, weakest, higher: false)) {
      weakest = entry;
    }
  }

  return HabitsInsight(
    activeHabits: active.length,
    completionPct: scheduled == 0 ? null : (100 * done / scheduled).round(),
    scheduledDays: scheduled,
    doneDays: done,
    averageStrength: strengthCount == 0
        ? null
        : (strengthSum / strengthCount).round(),
    bestHabitName: best?.name,
    bestHabitStrength: best?.strength,
    // A lone habit (or an all-equal field) picks the same habit as "best";
    // reporting it as "weakest" too would be noise.
    weakestHabitName: weakest != null && weakest.id != best?.id
        ? weakest.name
        : null,
    weakestHabitStrength: weakest != null && weakest.id != best?.id
        ? weakest.strength
        : null,
  );
}

/// Deterministic best/weakest order: score, then name, then id.
bool _beats(
  ({int id, String name, int strength}) a,
  ({int id, String name, int strength}) b, {
  required bool higher,
}) {
  if (a.strength != b.strength) {
    return higher ? a.strength > b.strength : a.strength < b.strength;
  }
  final byName = a.name.compareTo(b.name);
  if (byName != 0) return byName < 0;
  return a.id < b.id;
}

/// Habit names live on the drift row, not on [HabitInfo]; the input keeps
/// them in a side map by id (see [InsightsInput.habitNames]).
String _habitName(HabitInfo habit, InsightsInput input) =>
    input.habitNames[habit.id] ?? 'Habit ${habit.id}';

FuelInsight _fuel(InsightsInput input, InsightsRange range) {
  final entries = input.foodEntries;
  final loggedDays = <String>{
    for (final e in entries)
      if (e.day.compareTo(range.fromDay) >= 0 &&
          e.day.compareTo(range.toDay) <= 0 &&
          e.day.compareTo(range.today) <= 0)
        e.day,
  }.length;
  final target = input.kcalTarget;
  final avg = averageKcal(entries, range.fromDay, range.toDay, range.today);

  return FuelInsight(
    averageKcal: avg?.round(),
    loggedDays: loggedDays,
    onTargetDays: target == null
        ? null
        : onTargetDays(
            entries,
            target,
            range.fromDay,
            range.toDay,
            range.today,
          ),
    // Same day distance the period covers, so the reference weigh-in is the
    // one nearest the period start (fuel engine's +-3 day window). Null with
    // fewer than two weigh-ins: one entry cannot show a change.
    weightChangeGrams: input.weightEntries.length < 2
        ? null
        : weightChangeGrams(
            input.weightEntries,
            range.today,
            range.dayCount - 1,
          ),
  );
}

WalletInsight _wallet(InsightsInput input, InsightsRange range) {
  final previousTo = addDays(range.fromDay, -1);
  final previousFrom = addDays(
    previousTo,
    -(_previousPeriodDays(range.period) - 1),
  );

  var spent = 0;
  var previous = 0;
  var hasPrevious = false;
  final byCategory = <int, int>{};

  for (final t in input.transactions) {
    if (t.kind != 'expense') continue;
    if (t.day.compareTo(range.fromDay) >= 0 &&
        t.day.compareTo(range.toDay) <= 0) {
      spent += t.amountPaisa;
      byCategory[t.categoryId] =
          (byCategory[t.categoryId] ?? 0) + t.amountPaisa;
    } else if (t.day.compareTo(previousFrom) >= 0 &&
        t.day.compareTo(previousTo) <= 0) {
      previous += t.amountPaisa;
      hasPrevious = true;
    }
  }

  int? topCategoryId;
  var topAmount = 0;
  final ids = byCategory.keys.toList()..sort();
  for (final id in ids) {
    final amount = byCategory[id]!;
    // Sorted ids keep ties deterministic (lowest id wins).
    if (amount > topAmount) {
      topAmount = amount;
      topCategoryId = id;
    }
  }

  final month = range.today.substring(0, 7);
  final monthExpense = monthTotals(input.transactions, month).expense;

  return WalletInsight(
    spentPaisa: spent,
    previousSpentPaisa: hasPrevious ? previous : null,
    topCategoryName: topCategoryId == null
        ? null
        : input.categoryNames[topCategoryId],
    topCategoryPaisa: topCategoryId == null ? null : topAmount,
    monthBudgetPaisa: input.monthBudgetPaisa ?? 0,
    monthUsage: budgetUsage(monthExpense, input.monthBudgetPaisa),
    month: month,
  );
}

/// Length of the comparison window: the previous whole week / 30 days, not
/// the truncated part of the current one.
int _previousPeriodDays(InsightsPeriod period) => switch (period) {
  InsightsPeriod.week => 7,
  InsightsPeriod.thirtyDays => 30,
};

PlanInsight _plan(InsightsInput input, InsightsRange range) {
  var classes = 0;
  var training = 0;
  var exams = 0;

  for (
    var day = range.fromDay;
    day.compareTo(range.toDay) <= 0;
    day = addDays(day, 1)
  ) {
    for (final occurrence in occurrencesForDay(
      input.planItems,
      input.planEvents,
      day,
    )) {
      if (occurrence.kind == PlanKind.classSession) {
        classes++;
      } else if (occurrence.kind == PlanKind.training) {
        training++;
      } else if (occurrence.kind == PlanKind.exam) {
        exams++;
      }
    }
  }

  String? nextName;
  int? nextDays;
  for (var offset = 0; offset < insightsExamHorizonDays; offset++) {
    final day = addDays(range.today, offset);
    for (final occurrence in occurrencesForDay(
      input.planItems,
      input.planEvents,
      day,
    )) {
      if (occurrence.kind == PlanKind.exam) {
        nextName = occurrence.name;
        nextDays = offset;
        break;
      }
    }
    if (nextName != null) break;
  }

  return PlanInsight(
    classCount: classes,
    trainingCount: training,
    examCount: exams,
    nextExamName: nextName,
    nextExamDaysAhead: nextDays,
  );
}

// ---------------------------------------------------------------------------
// Coach context
// ---------------------------------------------------------------------------

/// Largest coach context the UI will show (a hard cap, not a target).
const int coachContextMaxChars = 1500;

/// The compact plain-text block a future Coach would receive.
///
/// Six fixed lines, deterministic for a given snapshot, always under
/// [coachContextMaxChars]. It contains **only** numbers, day keys, habit
/// names, money category names, plan item names, plan kinds and focus
/// minutes — never a transaction note, food name, plan location/note,
/// habit log note or focus session detail
/// (docs/phase6/INSIGHTS_SPEC.md).
String coachContext(InsightsSnapshot snapshot) {
  final range = snapshot.range;
  final lines = <String>[
    'Orbit Insights - ${range.periodWord} ${range.fromDay}..${range.toDay}'
        ' (today ${range.today})',
    _habitsLine(snapshot.habits),
    _fuelLine(snapshot.fuel),
    _moneyLine(snapshot.wallet),
    _planLine(snapshot.plan),
    _focusLine(snapshot.focus),
  ];
  return lines.join('\n');
}

String _habitsLine(HabitsInsight h) {
  if (h.activeHabits == 0) return 'Habits: no habits yet';
  final parts = <String>['${h.activeHabits} active'];
  parts.add(
    h.completionPct == null
        ? 'completion n/a'
        : 'completion ${h.completionPct}% '
              '(${h.doneDays}/${h.scheduledDays} scheduled)',
  );
  parts.add(
    h.averageStrength == null
        ? 'avg strength n/a'
        : 'avg strength ${h.averageStrength}',
  );
  if (h.bestHabitName != null) {
    parts.add('best "${h.bestHabitName}" ${h.bestHabitStrength}');
    // "weakest" is left out when it is the same habit as best (one habit,
    // or every habit equally strong).
    if (h.weakestHabitName != null &&
        h.weakestHabitName != h.bestHabitName) {
      parts.add('weakest "${h.weakestHabitName}" ${h.weakestHabitStrength}');
    }
  }
  return 'Habits: ${parts.join(', ')}';
}

String _fuelLine(FuelInsight f) {
  final parts = <String>[];
  if (f.averageKcal == null) {
    parts.add('no calories logged');
  } else {
    parts.add('avg ${f.averageKcal} kcal on ${f.loggedDays} logged days');
  }
  parts.add(
    f.onTargetDays == null
        ? 'no calorie target'
        : 'on target ${f.onTargetDays} of ${f.loggedDays}',
  );
  final change = f.weightChangeGrams;
  parts.add(
    change == null ? 'no weight change' : 'weight ${_kgSigned(change)} kg',
  );
  return 'Fuel: ${parts.join(', ')}';
}

String _moneyLine(WalletInsight w) {
  final parts = <String>[];
  if (w.spentPaisa == 0 && w.previousSpentPaisa == null) {
    parts.add('nothing spent');
  } else if (w.previousSpentPaisa == null) {
    parts.add('spent ${formatPaisa(w.spentPaisa)}, no previous spending');
  } else {
    final delta = w.spentPaisa - w.previousSpentPaisa!;
    final word = delta > 0
        ? 'up'
        : delta < 0
        ? 'down'
        : 'level';
    parts.add(
      'spent ${formatPaisa(w.spentPaisa)} vs '
      '${formatPaisa(w.previousSpentPaisa!)} previous '
      '($word ${formatPaisa(delta.abs())})',
    );
  }
  if (w.topCategoryName != null) {
    parts.add(
      'top category "${w.topCategoryName}" '
      '${formatPaisa(w.topCategoryPaisa ?? 0)}',
    );
  }
  parts.add(
    w.monthUsage.state == BudgetState.none
        ? 'no ${monthLabel(w.month)} budget'
        : '${monthLabel(w.month)} budget '
              '${(w.monthUsage.ratio * 100).round()}% (${_stateWord(w.monthUsage.state)})',
  );
  return 'Money: ${parts.join(', ')}';
}

String _planLine(PlanInsight p) {
  final parts = <String>[
    _count(p.classCount, 'class', 'classes'),
    _count(p.trainingCount, 'training', 'trainings'),
    _count(p.examCount, 'exam', 'exams'),
  ];
  parts.add(
    p.nextExamName == null
        ? 'no upcoming exam'
        : 'next exam "${p.nextExamName}" ${_dayWord(p.nextExamDaysAhead)}',
  );
  return 'Plan: ${parts.join(', ')}';
}

/// Focus minutes for the period plus the top habits by minutes. At most
/// five habits are named so the line stays short; the rest collapse into
/// a count.
String _focusLine(FocusInsight f) {
  if (f.totalMinutes == 0) return 'Focus: no focus sessions';
  final parts = <String>['${f.totalMinutes} min'];
  for (final habit in f.byHabit.take(5)) {
    parts.add('"${habit.name}" ${habit.minutes} min');
  }
  if (f.byHabit.length > 5) {
    parts.add('and ${f.byHabit.length - 5} more');
  }
  return 'Focus: ${parts.join(', ')}';
}

/// `1 class` / `3 classes` — never "1 classes" or "0 class".
String _count(int count, String one, String many) =>
    '$count ${count == 1 ? one : many}';

/// `today` / `tomorrow` / `in 5 days` instead of a bare "in 0 days".
String _dayWord(int? daysAhead) {
  final days = daysAhead ?? 0;
  return switch (days) {
    <= 0 => 'today',
    1 => 'tomorrow',
    _ => 'in $days days',
  };
}

String _stateWord(BudgetState state) => switch (state) {
  BudgetState.none => 'none',
  BudgetState.ok => 'ok',
  BudgetState.warn => 'warn',
  BudgetState.over => 'over',
};

/// Grams as signed kilograms with one decimal: -30000 -> "-30.0".
String _kgSigned(int grams) {
  final kg = grams / 1000;
  final text = kg.abs().toStringAsFixed(1);
  return grams < 0 ? '-$text' : '+$text';
}
