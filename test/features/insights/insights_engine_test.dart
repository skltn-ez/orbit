import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/time/kathmandu_day.dart';
import 'package:orbit/features/focus/domain/focus_info.dart'
    show FocusSessionInfo;
import 'package:orbit/features/fuel/engine/fuel_engine.dart'
    show FoodEntryInfo, WeightEntryInfo;
import 'package:orbit/features/habits/engine/habit_engine.dart' show HabitInfo;
import 'package:orbit/features/insights/engine/insights_engine.dart';
import 'package:orbit/features/plan/engine/plan_engine.dart'
    show PlanEventInfo, PlanItemInfo;
import 'package:orbit/features/wallet/engine/wallet_engine.dart'
    show BudgetState, TransactionInfo;

/// Fixed "today": Wednesday 2026-03-11 in Asia/Kathmandu.
const today = '2026-03-11';

/// NPT midnight for a date (Kathmandu is UTC+05:45, so subtract 5h45m).
int nptMidnightMs(int y, int m, int d) => DateTime.utc(
  y,
  m,
  d,
).subtract(const Duration(hours: 5, minutes: 45)).millisecondsSinceEpoch;

HabitInfo habit({
  required int id,
  required int mask,
  String kind = 'check',
  int? target,
  int? createdMs,
  int? archivedMs,
}) => HabitInfo(
  id: id,
  kind: kind,
  target: target,
  scheduleMask: mask,
  createdAtMs: createdMs,
  archivedAtMs: archivedMs,
);

/// The worked example from docs/phase6/INSIGHTS_SPEC.md.
InsightsInput exampleInput({String todayDay = today}) {
  final sleepLogs = <String, int>{
    for (var d = 1; d <= 9; d++) '2026-02-${d.toString().padLeft(2, '0')}': 1,
    for (var d = 1; d <= 9; d++) '2026-03-${d.toString().padLeft(2, '0')}': 1,
    // 2026-03-10 missed; today (11th) not logged yet.
  };
  return InsightsInput(
    today: todayDay,
    habits: [
      habit(id: 1, mask: 127, createdMs: nptMidnightMs(2026, 2, 1)),
      habit(id: 2, mask: 21, createdMs: nptMidnightMs(2026, 3, 2)),
    ],
    habitNames: const {1: 'Sleep 7h', 2: 'Gym'},
    logsByHabit: {
      1: sleepLogs,
      2: const {'2026-03-09': 1},
    },
    kcalTarget: 2000,
    foodEntries: const [
      FoodEntryInfo(
        day: '2026-03-09',
        meal: 'breakfast',
        name: 'Muesli',
        kcal: 550,
      ),
      FoodEntryInfo(
        day: '2026-03-09',
        meal: 'lunch',
        name: 'Dal bhat',
        kcal: 800,
      ),
      FoodEntryInfo(
        day: '2026-03-09',
        meal: 'dinner',
        name: 'Momos',
        kcal: 550,
      ),
      FoodEntryInfo(
        day: '2026-03-10',
        meal: 'breakfast',
        name: 'Toast',
        kcal: 700,
      ),
      FoodEntryInfo(
        day: '2026-03-10',
        meal: 'lunch',
        name: 'Chowmein',
        kcal: 900,
      ),
      FoodEntryInfo(
        day: '2026-03-10',
        meal: 'dinner',
        name: 'Pizza',
        kcal: 800,
      ),
    ],
    weightEntries: const [
      WeightEntryInfo(day: '2026-03-08', weightGrams: 72600),
      WeightEntryInfo(day: '2026-03-09', weightGrams: 72500),
      WeightEntryInfo(day: '2026-03-11', weightGrams: 72200),
    ],
    transactions: const [
      TransactionInfo(
        day: '2026-03-05',
        amountPaisa: 180000,
        kind: 'expense',
        categoryId: 1,
      ),
      TransactionInfo(
        day: '2026-03-06',
        amountPaisa: 25000,
        kind: 'expense',
        categoryId: 2,
      ),
      TransactionInfo(
        day: '2026-03-09',
        amountPaisa: 65000,
        kind: 'expense',
        categoryId: 1,
      ),
      TransactionInfo(
        day: '2026-03-09',
        amountPaisa: 30000,
        kind: 'expense',
        categoryId: 2,
      ),
      TransactionInfo(
        day: '2026-03-10',
        amountPaisa: 124000,
        kind: 'expense',
        categoryId: 1,
      ),
    ],
    categoryNames: const {1: 'Food', 2: 'Transport'},
    monthBudgetPaisa: 400000,
    planItems: [
      PlanItemInfo(
        id: 1,
        name: 'DBMS class',
        kind: 'class',
        weekdayMask: 66, // Sun + Tue
        startMinute: 600,
        endMinute: 690,
        validFrom: '2026-01-05',
        validUntil: '2026-05-29',
      ),
      const PlanItemInfo(
        id: 2,
        name: 'Gym',
        kind: 'training',
        weekdayMask: 21, // Mon + Wed + Fri
        startMinute: 1095,
        endMinute: 1155,
      ),
    ],
    planEvents: const [
      PlanEventInfo(
        id: 1,
        name: 'Database exam',
        kind: 'exam',
        day: today,
        startMinute: 540,
        endMinute: 660,
      ),
    ],
  );
}

void main() {
  group('insightsRange', () {
    final cases =
        <({String today, InsightsPeriod period, String from, int days})>[
          // Monday: a one-day week.
          (
            today: '2026-03-16',
            period: InsightsPeriod.week,
            from: '2026-03-16',
            days: 1,
          ),
          // Wednesday: Mon..today.
          (
            today: '2026-03-11',
            period: InsightsPeriod.week,
            from: '2026-03-09',
            days: 3,
          ),
          // Sunday: the full seven days.
          (
            today: '2026-03-15',
            period: InsightsPeriod.week,
            from: '2026-03-09',
            days: 7,
          ),
          // Rolling 30 days, today included.
          (
            today: '2026-03-11',
            period: InsightsPeriod.thirtyDays,
            from: '2026-02-10',
            days: 30,
          ),
          // 30 days across a month/year boundary.
          (
            today: '2026-01-05',
            period: InsightsPeriod.thirtyDays,
            from: '2025-12-07',
            days: 30,
          ),
        ];

    for (final c in cases) {
      test('${c.period.name} on ${c.today} -> ${c.from} (${c.days}d)', () {
        final range = insightsRange(c.period, c.today);
        expect(range.fromDay, c.from);
        expect(range.toDay, c.today);
        expect(range.today, c.today);
        expect(range.dayCount, c.days);
      });
    }

    test('period words used in the coach context', () {
      expect(insightsRange(InsightsPeriod.week, today).periodWord, 'week');
      expect(
        insightsRange(InsightsPeriod.thirtyDays, today).periodWord,
        '30 days',
      );
    });

    test('the week boundary is the NPT midnight, not UTC', () {
      // 2026-03-15 23:59 NPT is still Sunday; one minute later it is Monday
      // and belongs to the next week.
      final sunday = DateTime.utc(2026, 3, 15, 18, 14);
      final monday = DateTime.utc(2026, 3, 15, 18, 16);
      expect(KathmanduDay.dayKey(sunday), '2026-03-15');
      expect(KathmanduDay.dayKey(monday), '2026-03-16');
      expect(
        insightsRange(InsightsPeriod.week, KathmanduDay.dayKey(sunday)).fromDay,
        '2026-03-09',
      );
      expect(
        insightsRange(InsightsPeriod.week, KathmanduDay.dayKey(monday)).fromDay,
        '2026-03-16',
      );
    });

    test('the week period follows firstWeekday', () {
      // Wed 2026-03-11: Sun-start week begins Mar 8, Sat-start Mar 7.
      expect(
        insightsRange(
          InsightsPeriod.week,
          '2026-03-11',
          firstWeekday: DateTime.sunday,
        ).fromDay,
        '2026-03-08',
      );
      expect(
        insightsRange(
          InsightsPeriod.week,
          '2026-03-11',
          firstWeekday: DateTime.saturday,
        ).fromDay,
        '2026-03-07',
      );
      // On the start weekday itself the period is a single day.
      expect(
        insightsRange(
          InsightsPeriod.week,
          '2026-03-08',
          firstWeekday: DateTime.sunday,
        ).dayCount,
        1,
      );
    });
  });

  group('empty app', () {
    final snapshot = computeInsights(
      const InsightsInput(today: today),
      InsightsPeriod.week,
    );

    test('every area reports honest nulls and zeros', () {
      expect(snapshot.isEmpty, isTrue);
      expect(snapshot.habits.activeHabits, 0);
      expect(snapshot.habits.completionPct, isNull);
      expect(snapshot.habits.scheduledDays, 0);
      expect(snapshot.habits.doneDays, 0);
      expect(snapshot.habits.averageStrength, isNull);
      expect(snapshot.habits.bestHabitName, isNull);
      expect(snapshot.habits.weakestHabitName, isNull);
      expect(snapshot.fuel.averageKcal, isNull);
      expect(snapshot.fuel.loggedDays, 0);
      expect(snapshot.fuel.onTargetDays, isNull);
      expect(snapshot.fuel.weightChangeGrams, isNull);
      expect(snapshot.wallet.spentPaisa, 0);
      expect(snapshot.wallet.previousSpentPaisa, isNull);
      expect(snapshot.wallet.topCategoryName, isNull);
      expect(snapshot.wallet.monthUsage.state, BudgetState.none);
      expect(snapshot.plan.classCount, 0);
      expect(snapshot.plan.trainingCount, 0);
      expect(snapshot.plan.examCount, 0);
      expect(snapshot.plan.nextExamName, isNull);
    });

    test('coach context stays six honest lines', () {
      final lines = coachContext(snapshot).split('\n');
      expect(lines, hasLength(6));
      expect(
        lines.first,
        'Orbit Insights - week 2026-03-09..2026-03-11 (today 2026-03-11)',
      );
      expect(lines[1], 'Habits: no habits yet');
      expect(
        lines[2],
        'Fuel: no calories logged, no calorie target, no weight change',
      );
      expect(lines[3], contains('nothing spent'));
      expect(lines[4], contains('no upcoming exam'));
      expect(lines[5], 'Focus: no focus sessions');
    });
  });

  group('one area only', () {
    test('habits only -> other lines collapse', () {
      final snapshot = computeInsights(
        InsightsInput(
          today: today,
          habits: [
            habit(id: 1, mask: 127, createdMs: nptMidnightMs(2026, 3, 1)),
          ],
          habitNames: const {1: 'Water'},
          logsByHabit: const {
            1: {'2026-03-09': 1, '2026-03-10': 1, '2026-03-11': 1},
          },
        ),
        InsightsPeriod.week,
      );
      expect(snapshot.habits.completionPct, 100);
      expect(snapshot.habits.scheduledDays, 3);
      expect(snapshot.habits.doneDays, 3);
      expect(snapshot.fuel.averageKcal, isNull);
      expect(snapshot.wallet.spentPaisa, 0);
      expect(snapshot.plan.examCount, 0);
      expect(snapshot.isEmpty, isFalse);

      final lines = coachContext(snapshot).split('\n');
      expect(lines[1], contains('completion 100% (3/3 scheduled)'));
      expect(lines[2], startsWith('Fuel: no calories logged'));
      expect(lines[3], contains('nothing spent'));
      expect(lines[4], 'Plan: 0 classes, 0 trainings, 0 exams, no upcoming exam');
    });

    test('food only -> fuel numbers, habits stay empty', () {
      final snapshot = computeInsights(
        InsightsInput(
          today: today,
          kcalTarget: 2000,
          foodEntries: const [
            FoodEntryInfo(
              day: '2026-03-10',
              meal: 'lunch',
              name: 'Dal bhat',
              kcal: 1900,
            ),
          ],
        ),
        InsightsPeriod.week,
      );
      expect(snapshot.habits.completionPct, isNull);
      expect(snapshot.fuel.averageKcal, 1900);
      expect(snapshot.fuel.loggedDays, 1);
      expect(snapshot.fuel.onTargetDays, 1);
    });

    test('wallet only -> top category and month budget state', () {
      final snapshot = computeInsights(
        InsightsInput(
          today: today,
          transactions: const [
            TransactionInfo(
              day: '2026-03-09',
              amountPaisa: 50000,
              kind: 'expense',
              categoryId: 2,
            ),
            TransactionInfo(
              day: '2026-03-10',
              amountPaisa: 10000,
              kind: 'expense',
              categoryId: 1,
            ),
            // Income never counts as spending.
            TransactionInfo(
              day: '2026-03-10',
              amountPaisa: 900000,
              kind: 'income',
              categoryId: 3,
            ),
          ],
          categoryNames: const {1: 'Transport', 2: 'Food', 3: 'Salary'},
          monthBudgetPaisa: 100000,
        ),
        InsightsPeriod.week,
      );
      expect(snapshot.wallet.spentPaisa, 60000);
      expect(snapshot.wallet.previousSpentPaisa, isNull);
      expect(snapshot.wallet.topCategoryName, 'Food');
      expect(snapshot.wallet.topCategoryPaisa, 50000);
      expect(snapshot.wallet.monthUsage.state, BudgetState.ok); // 60%
      expect(snapshot.wallet.month, '2026-03');
    });

    test('plan only -> counts and the next exam', () {
      final snapshot = computeInsights(
        InsightsInput(
          today: today,
          planEvents: const [
            PlanEventInfo(
              id: 1,
              name: 'Viva',
              kind: 'exam',
              day: '2026-03-20',
              startMinute: 540,
              endMinute: 600,
            ),
            PlanEventInfo(
              id: 2,
              name: 'Dentist',
              kind: 'other',
              day: today,
              startMinute: 1080,
              endMinute: 1140,
            ),
          ],
        ),
        InsightsPeriod.week,
      );
      expect(snapshot.plan.examCount, 0);
      expect(snapshot.plan.nextExamName, 'Viva');
      expect(snapshot.plan.nextExamDaysAhead, 9);
      expect(coachContext(snapshot), contains('next exam "Viva" in 9 days'));
    });

    test('focus only -> minutes per habit in the coach line', () {
      final snapshot = computeInsights(
        InsightsInput(
          today: today,
          habits: [
            habit(id: 2, mask: 127, createdMs: nptMidnightMs(2026, 3, 2)),
          ],
          habitNames: const {2: 'Gym'},
          focusSessions: [
            // 25 min on Monday linked to Gym.
            FocusSessionInfo(
              startedAtMs: nptMidnightMs(2026, 3, 9),
              endedAtMs: nptMidnightMs(2026, 3, 9) + 25 * 60000,
              habitId: 2,
            ),
            // 10 min free session today — counts in the total only.
            FocusSessionInfo(
              startedAtMs: nptMidnightMs(2026, 3, 11),
              endedAtMs: nptMidnightMs(2026, 3, 11) + 10 * 60000,
            ),
            // Outside the week: ignored.
            FocusSessionInfo(
              startedAtMs: nptMidnightMs(2026, 2, 20),
              endedAtMs: nptMidnightMs(2026, 2, 20) + 60 * 60000,
              habitId: 2,
            ),
            // Still running: ignored.
            FocusSessionInfo(
              startedAtMs: nptMidnightMs(2026, 3, 11),
              habitId: 2,
            ),
          ],
        ),
        InsightsPeriod.week,
      );
      expect(snapshot.focus.totalMinutes, 35);
      expect(snapshot.focus.byHabit, hasLength(1));
      expect(snapshot.focus.byHabit.single.name, 'Gym');
      expect(snapshot.focus.byHabit.single.minutes, 25);
      expect(snapshot.isEmpty, isFalse);
      expect(
        coachContext(snapshot),
        contains('Focus: 35 min, "Gym" 25 min'),
      );
    });
  });

  group('worked example (docs/phase6/INSIGHTS_SPEC.md)', () {
    final snapshot = computeInsights(exampleInput(), InsightsPeriod.week);

    test('habits: 67% of 3 scheduled days, strengths 52 / 31', () {
      expect(snapshot.habits.activeHabits, 2);
      expect(snapshot.habits.scheduledDays, 3);
      expect(snapshot.habits.doneDays, 2);
      expect(snapshot.habits.completionPct, 67);
      expect(snapshot.habits.averageStrength, 42);
      expect(snapshot.habits.bestHabitName, 'Sleep 7h');
      expect(snapshot.habits.bestHabitStrength, 52);
      expect(snapshot.habits.weakestHabitName, 'Gym');
      expect(snapshot.habits.weakestHabitStrength, 31);
    });

    test('fuel: 2150 kcal on 2 logged days, 1 on target, -300 g', () {
      expect(snapshot.fuel.averageKcal, 2150);
      expect(snapshot.fuel.loggedDays, 2);
      expect(snapshot.fuel.onTargetDays, 1);
      expect(snapshot.fuel.weightChangeGrams, -300);
    });

    test('wallet: Rs 2,190 vs Rs 2,050, Food on top, month over budget', () {
      expect(snapshot.wallet.spentPaisa, 219000);
      expect(snapshot.wallet.previousSpentPaisa, 205000);
      expect(snapshot.wallet.deltaPaisa, 14000);
      expect(snapshot.wallet.topCategoryName, 'Food');
      expect(snapshot.wallet.topCategoryPaisa, 189000);
      expect(snapshot.wallet.monthUsage.state, BudgetState.over);
      expect(snapshot.wallet.monthUsage.ratio, closeTo(1.06, 0.001));
    });

    test('plan: 1 class, 2 training, 1 exam, next exam today', () {
      expect(snapshot.plan.classCount, 1);
      expect(snapshot.plan.trainingCount, 2);
      expect(snapshot.plan.examCount, 1);
      expect(snapshot.plan.nextExamName, 'Database exam');
      expect(snapshot.plan.nextExamDaysAhead, 0);
    });

    test('the coach context block is exactly the documented text', () {
      expect(coachContext(snapshot), '''
Orbit Insights - week 2026-03-09..2026-03-11 (today 2026-03-11)
Habits: 2 active, completion 67% (2/3 scheduled), avg strength 42, best "Sleep 7h" 52, weakest "Gym" 31
Fuel: avg 2150 kcal on 2 logged days, on target 1 of 2, weight -0.3 kg
Money: spent Rs 2,190 vs Rs 2,050 previous (up Rs 140), top category "Food" Rs 1,890, March 2026 budget 106% (over)
Plan: 1 class, 2 trainings, 1 exam, next exam "Database exam" today
Focus: no focus sessions''');
    });

    test('30 days widens the wallet window and keeps the same totals', () {
      final month = computeInsights(exampleInput(), InsightsPeriod.thirtyDays);
      // Every seeded transaction falls inside the 30-day window, and the
      // previous equal period is empty.
      expect(month.range.dayCount, 30);
      expect(month.wallet.spentPaisa, 424000);
      expect(month.wallet.previousSpentPaisa, isNull);
      expect(
        month.habits.scheduledDays,
        greaterThan(snapshot.habits.scheduledDays),
      );
    });
  });

  group('rules', () {
    test('a pending today is out of both counts', () {
      final input = InsightsInput(
        today: today,
        habits: [
          habit(id: 1, mask: 127, createdMs: nptMidnightMs(2026, 3, 11)),
        ],
        habitNames: const {1: 'Water'},
      );
      // Monday: the only scheduled day is the pending today.
      final monday = computeInsights(input, InsightsPeriod.week);
      expect(monday.habits.completionPct, isNull);
      expect(monday.habits.scheduledDays, 0);

      // Logging today shifts it into both numbers.
      final logged = computeInsights(
        InsightsInput(
          today: today,
          habits: input.habits,
          habitNames: input.habitNames,
          logsByHabit: const {
            1: {'2026-03-11': 1},
          },
        ),
        InsightsPeriod.week,
      );
      expect(logged.habits.completionPct, 100);
      expect(logged.habits.scheduledDays, 1);
    });

    test('archived habits leave the aggregates and best/weakest', () {
      final snapshot = computeInsights(
        InsightsInput(
          today: today,
          habits: [
            habit(id: 1, mask: 127, createdMs: nptMidnightMs(2026, 3, 1)),
            habit(
              id: 2,
              mask: 127,
              createdMs: nptMidnightMs(2026, 3, 1),
              archivedMs: nptMidnightMs(2026, 3, 10),
            ),
          ],
          habitNames: const {1: 'Water', 2: 'Old habit'},
          logsByHabit: const {
            1: {'2026-03-09': 1},
            2: {'2026-03-09': 1, '2026-03-10': 1},
          },
        ),
        InsightsPeriod.week,
      );
      expect(snapshot.habits.activeHabits, 1);
      expect(snapshot.habits.bestHabitName, 'Water');
      expect(coachContext(snapshot), isNot(contains('Old habit')));
    });

    test('unlogged days are never counted as zero kcal', () {
      final snapshot = computeInsights(
        InsightsInput(
          today: today,
          kcalTarget: 2000,
          foodEntries: const [
            FoodEntryInfo(
              day: '2026-03-09',
              meal: 'lunch',
              name: 'Dal bhat',
              kcal: 1800,
            ),
          ],
        ),
        InsightsPeriod.week,
      );
      expect(snapshot.fuel.averageKcal, 1800);
      expect(snapshot.fuel.loggedDays, 1);
      expect(snapshot.fuel.onTargetDays, 1);
    });

    test('weight change is null-safe outside the +-3 day window', () {
      expect(
        computeInsights(
          const InsightsInput(today: today),
          InsightsPeriod.week,
        ).fuel.weightChangeGrams,
        isNull,
      );
      expect(
        computeInsights(
          InsightsInput(
            today: today,
            weightEntries: const [
              WeightEntryInfo(day: '2026-03-11', weightGrams: 72000),
            ],
          ),
          InsightsPeriod.week,
        ).fuel.weightChangeGrams,
        isNull,
      );
      // Two weigh-ins, but the period is only three days long: the latest
      // weigh-in is itself within the +-3 day window of the period start, so
      // the fuel engine's rule yields a real (zero) change, not null.
      expect(
        computeInsights(
          InsightsInput(
            today: today,
            weightEntries: const [
              WeightEntryInfo(day: '2026-02-01', weightGrams: 70000),
              WeightEntryInfo(day: '2026-03-11', weightGrams: 72000),
            ],
          ),
          InsightsPeriod.week,
        ).fuel.weightChangeGrams,
        0,
      );
      // A 30-day period moves the reference day far enough back for the
      // same two weigh-ins to have no partner -> null.
      expect(
        computeInsights(
          InsightsInput(
            today: today,
            weightEntries: const [
              WeightEntryInfo(day: '2026-02-01', weightGrams: 70000),
              WeightEntryInfo(day: '2026-03-11', weightGrams: 72000),
            ],
          ),
          InsightsPeriod.thirtyDays,
        ).fuel.weightChangeGrams,
        isNull,
      );
    });

    test('no calorie target -> onTargetDays null, weight still shown', () {
      final snapshot = computeInsights(
        InsightsInput(
          today: today,
          foodEntries: const [
            FoodEntryInfo(
              day: '2026-03-10',
              meal: 'lunch',
              name: 'Dal bhat',
              kcal: 1900,
            ),
          ],
          weightEntries: const [
            WeightEntryInfo(day: '2026-03-09', weightGrams: 72000),
            WeightEntryInfo(day: '2026-03-11', weightGrams: 72400),
          ],
        ),
        InsightsPeriod.week,
      );
      expect(snapshot.fuel.onTargetDays, isNull);
      expect(snapshot.fuel.weightChangeGrams, 400);
      expect(coachContext(snapshot), contains('weight +0.4 kg'));
    });
  });

  group('coach context privacy and shape', () {
    test('never contains a note, a food name or a plan location', () {
      final input = InsightsInput(
        today: today,
        habits: [habit(id: 1, mask: 127, createdMs: nptMidnightMs(2026, 3, 1))],
        habitNames: const {1: 'Water'},
        logsByHabit: const {
          1: {'2026-03-10': 1},
        },
        kcalTarget: 2000,
        foodEntries: const [
          FoodEntryInfo(
            day: '2026-03-10',
            meal: 'lunch',
            name: 'SECRETFOODNAME',
            kcal: 1900,
          ),
        ],
        transactions: const [
          TransactionInfo(
            day: '2026-03-10',
            amountPaisa: 50000,
            kind: 'expense',
            categoryId: 1,
            note: 'SECRETTXNNOTE',
          ),
        ],
        categoryNames: const {1: 'Food'},
        planEvents: const [
          PlanEventInfo(
            id: 1,
            name: 'Viva',
            kind: 'exam',
            day: today,
            startMinute: 540,
            endMinute: 600,
            location: 'SECRETLOCATION',
            note: 'SECRETPLANNOTE',
          ),
        ],
      );
      final text = coachContext(computeInsights(input, InsightsPeriod.week));
      expect(text, isNot(contains('SECRETFOODNAME')));
      expect(text, isNot(contains('SECRETTXNNOTE')));
      expect(text, isNot(contains('SECRETLOCATION')));
      expect(text, isNot(contains('SECRETPLANNOTE')));
      // Positive control: allowed names do appear.
      expect(text, contains('"Water"'));
      expect(text, contains('"Food"'));
      expect(text, contains('"Viva"'));
    });

    test('is deterministic and under the cap', () {
      final snapshot = computeInsights(exampleInput(), InsightsPeriod.week);
      final first = coachContext(snapshot);
      expect(coachContext(snapshot), first);
      expect(first.length, lessThanOrEqualTo(coachContextMaxChars));
      expect(first, isNot(contains('\r')));
    });

    test('ties in strength break by name, not list order', () {
      InsightsSnapshot build(List<int> order) => computeInsights(
        InsightsInput(
          today: today,
          habits: [
            for (final id in order)
              habit(id: id, mask: 127, createdMs: nptMidnightMs(2026, 3, 1)),
          ],
          habitNames: const {1: 'Alpha', 2: 'Beta'},
          logsByHabit: const {
            1: {'2026-03-09': 1, '2026-03-10': 1},
            2: {'2026-03-09': 1, '2026-03-10': 1},
          },
        ),
        InsightsPeriod.week,
      );
      expect(build([1, 2]).habits.bestHabitName, 'Alpha');
      expect(build([2, 1]).habits.bestHabitName, 'Alpha');
      // Both are equally strong, so the tie picks the same habit for best
      // and weakest — weakest is then omitted rather than repeated.
      expect(build([1, 2]).habits.weakestHabitName, isNull);
      expect(build([1, 2]).habits.weakestHabitStrength, isNull);
    });
  });

  group('coach context wording', () {
    InsightsSnapshot withExam(String day) => computeInsights(
      InsightsInput(
        today: today,
        planEvents: [
          PlanEventInfo(
            id: 1,
            name: 'Database exam',
            kind: 'exam',
            day: day,
            startMinute: 540,
            endMinute: 600,
          ),
        ],
      ),
      InsightsPeriod.week,
    );

    test('today/tomorrow instead of in 0/1 days', () {
      expect(
        coachContext(withExam('2026-03-11')),
        contains('next exam "Database exam" today'),
      );
      expect(
        coachContext(withExam('2026-03-12')),
        contains('next exam "Database exam" tomorrow'),
      );
      expect(
        coachContext(withExam('2026-03-14')),
        contains('next exam "Database exam" in 3 days'),
      );
    });

    test('plan counts use the right plural', () {
      final one = computeInsights(
        InsightsInput(
          today: today,
          planEvents: const [
            PlanEventInfo(
              id: 1,
              name: 'DBMS class',
              kind: 'class',
              day: '2026-03-09',
              startMinute: 600,
              endMinute: 660,
            ),
            PlanEventInfo(
              id: 2,
              name: 'Gym',
              kind: 'training',
              day: '2026-03-10',
              startMinute: 1080,
              endMinute: 1140,
            ),
            PlanEventInfo(
              id: 3,
              name: 'Gym',
              kind: 'training',
              day: '2026-03-11',
              startMinute: 1080,
              endMinute: 1140,
            ),
          ],
        ),
        InsightsPeriod.week,
      );
      expect(
        coachContext(one),
        contains('Plan: 1 class, 2 trainings, 0 exams'),
      );
    });

    test('a single habit is best only, never also weakest', () {
      final snapshot = computeInsights(
        InsightsInput(
          today: today,
          habits: [
            habit(id: 1, mask: 127, createdMs: nptMidnightMs(2026, 3, 1)),
          ],
          habitNames: const {1: 'Water'},
          logsByHabit: const {
            1: {'2026-03-09': 1, '2026-03-10': 1},
          },
        ),
        InsightsPeriod.week,
      );
      expect(snapshot.habits.bestHabitName, 'Water');
      expect(snapshot.habits.weakestHabitName, isNull);
      expect(coachContext(snapshot), contains('best "Water"'));
      expect(coachContext(snapshot), isNot(contains('weakest')));
    });
  });
}
