import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/time/kathmandu_day.dart';
import 'package:orbit/features/focus/domain/focus_stats.dart';

void main() {
  final today = DateTime(2026, 1, 15);

  test('getTotalMinutes sums session durations accurately', () {
    final sessions = [
      FocusSession(
        id: 1,
        startedAt: DateTime(2026, 1, 15, 10, 0).millisecondsSinceEpoch,
        endedAt: DateTime(2026, 1, 15, 10, 25).millisecondsSinceEpoch,
        mode: 'timer',
        completed: 1,
      ),
      FocusSession(
        id: 2,
        startedAt: DateTime(2026, 1, 15, 11, 0).millisecondsSinceEpoch,
        endedAt: DateTime(2026, 1, 15, 11, 45).millisecondsSinceEpoch,
        mode: 'timer',
        completed: 1,
      ),
    ];

    expect(FocusStatsEngine.getTotalMinutes(sessions), 70);
  });

  test('getStreakDays calculates consecutive focus days', () {
    final day1 = DateTime(2026, 1, 15);
    final day2 = DateTime(2026, 1, 14);

    final sessions = [
      FocusSession(
        id: 1,
        startedAt: day1.millisecondsSinceEpoch,
        endedAt: day1.add(const Duration(minutes: 30)).millisecondsSinceEpoch,
        mode: 'timer',
        completed: 1,
      ),
      FocusSession(
        id: 2,
        startedAt: day2.millisecondsSinceEpoch,
        endedAt: day2.add(const Duration(minutes: 30)).millisecondsSinceEpoch,
        mode: 'timer',
        completed: 1,
      ),
    ];

    expect(FocusStatsEngine.getStreakDays(sessions, today), 2);
  });

  test('getMinutesByHabit aggregates by habit ID', () {
    final sessions = [
      FocusSession(
        id: 1,
        startedAt: today.millisecondsSinceEpoch,
        endedAt: today.add(const Duration(minutes: 30)).millisecondsSinceEpoch,
        mode: 'timer',
        habitId: 10,
        completed: 1,
      ),
      FocusSession(
        id: 2,
        startedAt: today.millisecondsSinceEpoch,
        endedAt: today.add(const Duration(minutes: 15)).millisecondsSinceEpoch,
        mode: 'timer',
        habitId: 10,
        completed: 1,
      ),
    ];

    final byHabit = FocusStatsEngine.getMinutesByHabit(sessions);
    expect(byHabit[10], 45);
  });

  test('getHeatmapLevels generates 90 day intensity levels', () {
    final sessions = [
      FocusSession(
        id: 1,
        startedAt: today.millisecondsSinceEpoch,
        endedAt: today.add(const Duration(minutes: 60)).millisecondsSinceEpoch,
        mode: 'timer',
        completed: 1,
      ),
    ];

    final levels = FocusStatsEngine.getHeatmapLevels(sessions, today);
    expect(levels.length, 90);
    expect(levels.last, 3); // today level >= 60 min -> 3
  });
}
