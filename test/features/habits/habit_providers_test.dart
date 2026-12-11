import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/features/habits/data/habit_repository.dart';
import 'package:orbit/features/habits/providers/habit_providers.dart';

/// Provider tests: real drift DB in memory + fixed clock.
/// Fixed instant: 2026-03-10 18:16 UTC = 2026-03-11 00:01 NPT (Wednesday).
void main() {
  final fixedInstant = DateTime.utc(2026, 3, 10, 18, 16);
  const today = '2026-03-11';

  late AppDatabase db;
  late ProviderContainer container;
  late HabitRepository repo;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(() => fixedInstant),
      ],
    );
    repo = container.read(habitRepositoryProvider);
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  Future<int> addHabit({
    String name = 'Gym',
    String kind = 'check',
    int mask = 127,
  }) => repo.createHabit(name: name, kind: kind, scheduleMask: mask);

  test('habitStatsProvider emits streaks and updates on new logs', () async {
    final habitId = await addHabit();
    final emissions = <HabitStats?>[];
    final sub = container.listen(
      habitStatsProvider(habitId),
      (_, next) {
        if (next.hasValue) emissions.add(next.value);
      },
      fireImmediately: true,
    );
    addTearDown(sub.close);

    await pumpEventQueue();
    expect(emissions.last, isNotNull);
    expect(emissions.last!.currentStreak, 0);
    expect(emissions.last!.todayScheduled, isTrue);

    // Log yesterday and today -> current streak 2, todayDone.
    await repo.upsertHabitLog(habitId: habitId, day: '2026-03-10', value: 1);
    await repo.upsertHabitLog(habitId: habitId, day: today, value: 1);
    await pumpEventQueue();

    final stats = emissions.last!;
    expect(stats.currentStreak, 2);
    expect(stats.bestStreak, 2);
    expect(stats.todayDone, isTrue);
    // Habit lifetime starts at the earliest log (03-10), so the 7-day
    // window only holds 2 scheduled days — both done.
    expect(stats.completion7d, 1.0);
  });

  test('habitStatsProvider returns null for unknown habit', () async {
    final stats = await container.read(habitStatsProvider(999).future);
    expect(stats, isNull);
  });

  test('habitStatsProvider works for archived habits', () async {
    final habitId = await addHabit();
    await repo.archiveHabit(habitId);
    await repo.upsertHabitLog(habitId: habitId, day: today, value: 1);
    final stats = await container.read(habitStatsProvider(habitId).future);
    expect(stats, isNotNull);
    expect(stats!.todayDone, isTrue);
  });

  test('habitHeatmapProvider emits week-aligned cells', () async {
    final habitId = await addHabit(mask: 1 | 4 | 16); // Mon/Wed/Fri
    final emissions = <List<HeatmapCell>>[];
    final sub = container.listen(
      habitHeatmapProvider((habitId: habitId, weeks: 1)),
      (_, next) {
        final value = next.value;
        if (value != null) emissions.add(value);
      },
      fireImmediately: true,
    );
    addTearDown(sub.close);

    await repo.upsertHabitLog(habitId: habitId, day: today, value: 1);
    await pumpEventQueue();

    final cells = emissions.last;
    // Today is Wed 2026-03-11; week starts Mon 03-09 -> 3 cells.
    expect(cells.map((c) => c.day), ['2026-03-09', '2026-03-10', '2026-03-11']);
    final byDay = {for (final c in cells) c.day: c.intensity};
    // Habit was created today (NPT 03-11), so Mon/Tue cells predate it.
    expect(byDay['2026-03-09'], isNull);
    expect(byDay['2026-03-10'], isNull);
    expect(byDay['2026-03-11'], 3); // Wed scheduled + done
  });

  test('todayHabitsSummaryProvider counts scheduled+done active habits', () async {
    final a = await addHabit(name: 'A');
    final b = await addHabit(name: 'B');
    final archived = await addHabit(name: 'Old');
    await repo.archiveHabit(archived);
    await repo.upsertHabitLog(habitId: a, day: today, value: 1);

    final emissions = <TodayHabitsSummary>[];
    final sub = container.listen(
      todayHabitsSummaryProvider,
      (_, next) {
        final value = next.value;
        if (value != null) emissions.add(value);
      },
      fireImmediately: true,
    );
    addTearDown(sub.close);
    await pumpEventQueue();

    // A and B scheduled today (mask 127); archived excluded. A done.
    expect(emissions.last.scheduled, 2);
    expect(emissions.last.done, 1);

    // Completing B updates the stream.
    await repo.upsertHabitLog(habitId: b, day: today, value: 1);
    await pumpEventQueue();
    expect(emissions.last.scheduled, 2);
    expect(emissions.last.done, 2);
  });

  test('paused habits leave the board and the summary', () async {
    final pausedId = await addHabit(name: 'Travel');
    final activeId = await addHabit(name: 'Read');
    await repo.pauseHabit(pausedId, '2026-03-10', '2026-03-20');
    await repo.upsertHabitLog(habitId: activeId, day: today, value: 1);

    final summary = await container.read(todayHabitsSummaryProvider.future);
    expect(summary.scheduled, 1);
    expect(summary.done, 1);

    final board = await container.read(todayHabitBoardProvider.future);
    expect(board.scheduled.map((h) => h.id), [activeId]);
    expect(board.paused.map((h) => h.id), [pausedId]);
    expect(board.unscheduled, isEmpty);

    // Resuming puts it back on the board.
    await repo.resumeHabit(pausedId);
    await pumpEventQueue();
    final board2 = await container.read(todayHabitBoardProvider.future);
    expect(board2.paused, isEmpty);
    expect(board2.scheduled.map((h) => h.id), contains(pausedId));
  });

  test('todayHabitsSummaryProvider respects schedule masks', () async {
    // Habit scheduled Mon/Wed/Fri only; today is Wednesday -> scheduled.
    final wed = await addHabit(name: 'MWF', mask: 1 | 4 | 16);
    // Habit scheduled only Sundays -> not scheduled today.
    await addHabit(name: 'Sun', mask: 64);
    await repo.upsertHabitLog(habitId: wed, day: today, value: 1);

    final summary = await container.read(todayHabitsSummaryProvider.future);
    expect(summary.scheduled, 1);
    expect(summary.done, 1);
  });
}
