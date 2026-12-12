import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/features/fuel/data/fuel_repository.dart';
import 'package:orbit/features/habits/data/habit_repository.dart';
import 'package:orbit/features/insights/providers/insights_providers.dart';
import 'package:orbit/features/plan/data/plan_repository.dart';
import 'package:orbit/features/profile/data/profile_repository.dart';
import 'package:orbit/features/todos/data/todo_repository.dart';
import 'package:orbit/features/wallet/data/wallet_repository.dart';
import 'package:orbit/features/habits/data/steps_repository.dart';

/// Fixed instant: 2026-03-10 18:16 UTC = 2026-03-11 00:01 NPT (Wednesday).
final fixedInstant = DateTime.utc(2026, 3, 10, 18, 16);
const today = '2026-03-11';
const monday = '2026-03-09';

/// Distinctive strings that must never reach the coach context.
const secretFoodName = 'SECRETFOODNAME';
const secretTxnNote = 'SECRETTXNNOTE';
const secretHabitNote = 'SECRETHABITNOTE';
const secretPlanNote = 'SECRETPLANNOTE';
const secretTodoTitle = 'SECRETTODOTITLE';
const secretStepTitle = 'SECRETSTEPTITLE';

void main() {
  late AppDatabase db;
  late ProviderContainer container;
  late HabitRepository habits;
  late FuelRepository fuel;
  late WalletRepository wallet;
  late PlanRepository plan;
  late ProfileRepository profile;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(() => fixedInstant),
      ],
    );
    habits = container.read(habitRepositoryProvider);
    fuel = container.read(fuelRepositoryProvider);
    wallet = container.read(walletRepositoryProvider);
    plan = container.read(planRepositoryProvider);
    profile = container.read(profileRepositoryProvider);
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  /// Listens so the stream is live, waits for the first emission and returns
  /// the current snapshot.
  Future<InsightsSnapshot> snapshot() async {
    final sub = container.listen(insightsProvider, (_, _) {});
    addTearDown(sub.close);
    await pumpEventQueue();
    return container.read(insightsProvider).value!;
  }

  Future<int> categoryId(String name) async {
    final rows = await wallet.watchCategories(kind: 'expense').first;
    return rows.firstWhere((c) => c.name == name).id;
  }

  test('today comes from the injected clock', () {
    expect(container.read(insightsTodayProvider), today);
    expect(container.read(insightsPeriodProvider), InsightsPeriod.week);
  });

  test('an empty database gives honest nulls and no crash', () async {
    final s = await snapshot();
    expect(s.isEmpty, isTrue);
    expect(s.range.fromDay, monday);
    expect(s.habits.completionPct, isNull);
    expect(s.fuel.averageKcal, isNull);
    expect(s.wallet.spentPaisa, 0);
    expect(s.plan.examCount, 0);
    expect(container.read(coachContextProvider)!.split('\n'), hasLength(6));
  });

  test('seeded data flows into every card', () async {
    final food = await categoryId('Food');

    final sleep = await habits.createHabit(name: 'Sleep 7h', kind: 'check');
    final gym = await habits.createHabit(
      name: 'Gym',
      kind: 'check',
      scheduleMask: 21, // Mon + Wed + Fri
    );
    await habits.upsertHabitLog(
      habitId: sleep,
      day: monday,
      value: 1,
      note: secretHabitNote,
    );
    await habits.upsertHabitLog(habitId: gym, day: monday, value: 1);

    await profile.saveProfile(kcalTarget: 2000);
    await fuel.addFoodEntry(
      day: monday,
      meal: 'lunch',
      name: secretFoodName,
      kcal: 1900,
    );
    await fuel.upsertWeightEntry(day: monday, weightGrams: 72500);
    await fuel.upsertWeightEntry(day: today, weightGrams: 72200);

    await wallet.addTransaction(
      day: monday,
      amountPaisa: 65000,
      kind: 'expense',
      categoryId: food,
      note: secretTxnNote,
    );
    await wallet.addTransaction(
      day: today,
      amountPaisa: 120000,
      kind: 'expense',
      categoryId: food,
    );
    await wallet.setMonthlyBudget(month: '2026-03', amountPaisa: 100000);

    await plan.addItem(
      name: 'Gym',
      kind: 'training',
      weekdayMask: 4, // Wednesday
      startMinute: 1095,
      endMinute: 1155,
      note: secretPlanNote,
    );
    await plan.addEvent(
      name: 'Database exam',
      kind: 'exam',
      day: today,
      startMinute: 540,
      endMinute: 660,
    );

    // A finished 25-minute focus session on Monday linked to Gym. Focus
    // sessions carry no title or note, so only minutes + the habit name
    // can reach the context.
    await db.into(db.focusSessions).insert(
      FocusSessionsCompanion.insert(
        startedAt: DateTime.utc(2026, 3, 9, 4).millisecondsSinceEpoch,
        endedAt: Value(
          DateTime.utc(2026, 3, 9, 4, 25).millisecondsSinceEpoch,
        ),
        plannedMin: const Value(25),
        mode: 'timer',
        habitId: Value(gym),
        completed: const Value(1),
      ),
    );

    final s = await snapshot();
    expect(s.habits.activeHabits, 2);
    // Mon 9th done, Tue 10th missed, today pending and out of both counts:
    // 2 of 3 scheduled days across the two habits.
    expect(s.habits.completionPct, 67);
    expect(s.habits.bestHabitName, isNotNull);
    expect(s.fuel.averageKcal, 1900);
    expect(s.fuel.loggedDays, 1);
    expect(s.fuel.weightChangeGrams, -300);
    expect(s.wallet.spentPaisa, 185000);
    expect(s.wallet.topCategoryName, 'Food');
    expect(s.wallet.monthUsage.state, BudgetState.over);
    expect(s.plan.trainingCount, 1);
    expect(s.plan.examCount, 1);
    expect(s.plan.nextExamName, 'Database exam');
    expect(s.plan.nextExamDaysAhead, 0);
    expect(s.focus.totalMinutes, 25);
    expect(s.focus.byHabit.single.name, 'Gym');
    expect(s.focus.byHabit.single.minutes, 25);
    expect(s.isEmpty, isFalse);

    // The coach context is numbers, names and kinds only — never a note or
    // a food name, even though those rows are in the DB.
    final text = container.read(coachContextProvider)!;
    expect(text, isNot(contains(secretFoodName)));
    expect(text, isNot(contains(secretTxnNote)));
    expect(text, isNot(contains(secretHabitNote)));
    expect(text, isNot(contains(secretPlanNote)));
    expect(text, contains('Focus: 25 min, "Gym" 25 min'));
    expect(text, contains('"Gym"'));
    expect(text, contains('"Food"'));
    expect(text.length, lessThanOrEqualTo(coachContextMaxChars));
  });

  test('switching the period changes the numbers', () async {
    final food = await categoryId('Food');
    // Outside the week, inside the last 30 days.
    await wallet.addTransaction(
      day: '2026-02-20',
      amountPaisa: 30000,
      kind: 'expense',
      categoryId: food,
    );
    await wallet.addTransaction(
      day: monday,
      amountPaisa: 10000,
      kind: 'expense',
      categoryId: food,
    );

    final week = await snapshot();
    expect(week.range.dayCount, 3);
    expect(week.wallet.spentPaisa, 10000);

    container.read(insightsPeriodProvider.notifier).state =
        InsightsPeriod.thirtyDays;
    await pumpEventQueue();
    final month = container.read(insightsProvider).value!;
    expect(month.range.dayCount, 30);
    expect(month.wallet.spentPaisa, 40000);
  });

  test(
    'the previous period compares a whole week, not a partial one',
    () async {
      final food = await categoryId('Food');
      // Previous Mon..Sun.
      await wallet.addTransaction(
        day: '2026-03-05',
        amountPaisa: 50000,
        kind: 'expense',
        categoryId: food,
      );
      await wallet.addTransaction(
        day: monday,
        amountPaisa: 20000,
        kind: 'expense',
        categoryId: food,
      );

      final s = await snapshot();
      expect(s.wallet.previousSpentPaisa, 50000);
      expect(s.wallet.deltaPaisa, -30000);
      expect(container.read(coachContextProvider), contains('down'));
    },
  );

  test('archived habits and archived plan items are excluded', () async {
    final kept = await habits.createHabit(name: 'Water', kind: 'check');
    final archived = await habits.createHabit(name: 'Old habit', kind: 'check');
    await habits.upsertHabitLog(habitId: kept, day: monday, value: 1);
    await habits.upsertHabitLog(habitId: archived, day: monday, value: 1);
    await habits.archiveHabit(archived);

    final item = await plan.addItem(
      name: 'Old class',
      kind: 'class',
      weekdayMask: 4,
      startMinute: 600,
      endMinute: 660,
    );
    await plan.archiveItem(item);

    final s = await snapshot();
    expect(s.habits.activeHabits, 1);
    expect(s.habits.bestHabitName, 'Water');
    expect(s.plan.classCount, 0);
    expect(container.read(coachContextProvider), isNot(contains('Old habit')));
    expect(container.read(coachContextProvider), isNot(contains('Old class')));
  });

  test('a habit logged today counts only once it is done', () async {
    final habit = await habits.createHabit(name: 'Water', kind: 'check');
    final before = await snapshot();
    // The only scheduled day in the period is the pending today.
    expect(before.habits.completionPct, isNull);

    await habits.upsertHabitLog(habitId: habit, day: today, value: 1);
    await pumpEventQueue();
    final after = container.read(insightsProvider).value!;
    expect(after.habits.completionPct, 100);
    expect(after.habits.scheduledDays, 1);
  });

  test('coach context never contains to-do or step titles', () async {
    await container
        .read(todoRepositoryProvider)
        .addTodo(title: secretTodoTitle, dueDay: today);
    final habitId = await habits.createHabit(
      name: 'Walk',
      kind: 'count',
      target: 2,
    );
    await container.read(stepsRepositoryProvider).setSteps(habitId, [
      (id: null, title: secretStepTitle),
      (id: null, title: 'Second step'),
    ]);
    // value == target: the only active habit, so it is the "best" habit
    // named in the context — proving real habit data reaches it while the
    // to-do and step titles do not.
    await habits.upsertHabitLog(habitId: habitId, day: today, value: 2);

    await snapshot();
    final text = container.read(coachContextProvider)!;
    expect(text, isNot(contains(secretTodoTitle)));
    expect(text, isNot(contains(secretStepTitle)));
    expect(text, contains('"Walk"'));
  });

  group('habit window (heatmap, stats, weekday rates)', () {
    /// Keeps the window live, lets it resolve, then returns it.
    Future<InsightsWindow> window() async {
      final sub = container.listen(insightsWindowProvider, (_, _) {});
      addTearDown(sub.close);
      await pumpEventQueue();
      return container.read(insightsWindowProvider)!;
    }

    int? levelOf(InsightsWindow w, String day) =>
        w.cells.firstWhere((cell) => cell.day == day).level;

    test('count days take the partial and done levels', () async {
      final water = await habits.createHabit(
        name: 'Water',
        kind: 'count',
        target: 3,
      );
      await habits.upsertHabitLog(habitId: water, day: monday, value: 1);
      await habits.upsertHabitLog(habitId: water, day: '2026-03-10', value: 2);
      await habits.upsertHabitLog(habitId: water, day: today, value: 3);

      final w = await window();
      expect(levelOf(w, monday), 1); // 1 of 3: low partial
      expect(levelOf(w, '2026-03-10'), 2); // 2 of 3: mid partial
      expect(levelOf(w, today), 3); // 3 of 3: done
    });

    test('the window is 90 days ending today', () async {
      await habits.createHabit(name: 'Sleep 7h', kind: 'check');

      final w = await window();
      expect(w.cells.last.day, today);
      final inWindow = w.cells.where(
        (cell) => cell.day.compareTo('2025-12-12') >= 0,
      );
      expect(inWindow.length, insightsWindowDays);
      // Days before the window stay blank.
      expect(
        w.cells
            .where((cell) => cell.day.compareTo('2025-12-12') < 0)
            .every((cell) => cell.level == null),
        isTrue,
      );
    });

    test('a pending today is blank and out of the stats', () async {
      final sleep = await habits.createHabit(name: 'Sleep 7h', kind: 'check');
      await habits.upsertHabitLog(habitId: sleep, day: monday, value: 1);

      final w = await window();
      expect(levelOf(w, today), isNull);
      expect(w.completions, 1); // Monday done
      expect(w.scheduled, 2); // Monday and Tuesday; today is pending
      expect(w.completionPct, 50);
    });

    test(
      'weekday rates: done is 1, missed is 0, nothing due is null',
      () async {
        final sleep = await habits.createHabit(name: 'Sleep 7h', kind: 'check');
        await habits.upsertHabitLog(habitId: sleep, day: monday, value: 1);

        final rates = (await window()).weekdayRates;
        expect(rates[0], 1.0); // Monday
        expect(rates[1], 0.0); // Tuesday, missed
        expect(rates[2], isNull); // Wednesday is today, still pending
        expect(rates[6], isNull); // Sunday, before the habit started
      },
    );

    test('a chip filter counts only its habit', () async {
      final read = await habits.createHabit(name: 'Read', kind: 'check');
      await habits.createHabit(name: 'Walk', kind: 'check');
      await habits.upsertHabitLog(habitId: read, day: monday, value: 1);

      container.read(insightsHabitFilterProvider.notifier).state = read;
      final w = await window();
      expect(w.name, 'Read');
      expect(w.completions, 1);
      expect(w.scheduled, 2);
    });

    test('an archived filter falls back to All', () async {
      final read = await habits.createHabit(name: 'Read', kind: 'check');
      await habits.archiveHabit(read);

      container.read(insightsHabitFilterProvider.notifier).state = read;
      final w = await window();
      expect(w.name, isNull);
    });
  });
}
