import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/plan_kind_emoji.dart';
import '../../../core/db/app_database.dart';
import '../../../core/prefs/prefs_providers.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/kathmandu_day.dart';
import '../../../core/utils/local_clock.dart';
import '../../appearance/providers/appearance_providers.dart';
import '../../habits/engine/habit_engine.dart' show addDays;
import '../data/plan_repository.dart';
import '../engine/plan_engine.dart';

export '../engine/plan_engine.dart'
    show
        PlanConflict,
        PlanEventInfo,
        PlanItemInfo,
        PlanKind,
        PlanOccurrence,
        PlanSource,
        compareOccurrences,
        formatMinutes,
        minutesOfDayOf,
        nextUp,
        occurrencesForDay,
        occurrencesForWeek,
        isPlanAllDay,
        planConflicts,
        planItemActiveOn,
        planKindFromString,
        weekDayKeys;

export '../../../core/data/plan_kind_emoji.dart'
    show planKindEmojiKey, planKindKeyOf, planKindKeys;

// Day-key math is the habits engine's, not re-written here.
export '../../habits/engine/habit_engine.dart'
    show addDays, mondayOfWeek, weekdayOf;

/// Adapts a `plan_items` row to the engine's value class.
PlanItemInfo planItemInfoOf(PlanItem i) => PlanItemInfo(
  id: i.id,
  name: i.name,
  kind: i.kind,
  weekdayMask: i.weekdayMask,
  startMinute: i.startMinute,
  endMinute: i.endMinute,
  location: i.location,
  note: i.note,
  validFrom: i.validFrom,
  validUntil: i.validUntil,
  archivedAtMs: i.archivedAt,
  sortOrder: i.sortOrder,
);

/// Adapts a `plan_events` row to the engine's value class.
PlanEventInfo planEventInfoOf(PlanEvent e) => PlanEventInfo(
  id: e.id,
  name: e.name,
  kind: e.kind,
  day: e.day,
  startMinute: e.startMinute,
  endMinute: e.endMinute,
  location: e.location,
  note: e.note,
);

/// Combines two watch streams "latest of each" — same pattern as
/// `habit_providers` / `fuel_providers` (DECISIONS #18): drift watch streams
/// never complete, so `Stream.asyncExpand` would stall forever waiting for
/// the outer stream.
Stream<R> _combineLatest<A, B, R>(
  Stream<A> streamA,
  Stream<B> streamB,
  R Function(A a, B b) combine,
) {
  late StreamController<R> controller;
  late StreamSubscription<A> subA;
  late StreamSubscription<B> subB;
  A? valueA;
  B? valueB;
  var hasA = false;
  var hasB = false;

  void tryEmit() {
    if (hasA && hasB) {
      controller.add(combine(valueA as A, valueB as B));
    }
  }

  controller = StreamController<R>(
    onListen: () {
      subA = streamA.listen((v) {
        valueA = v;
        hasA = true;
        tryEmit();
      });
      subB = streamB.listen((v) {
        valueB = v;
        hasB = true;
        tryEmit();
      });
    },
    onCancel: () async {
      await subA.cancel();
      await subB.cancel();
    },
  );
  return controller.stream;
}

/// Archived rows are included so [planItemActiveOn] (the engine) is the one
/// place that decides what is active — the list itself never churns.
Stream<(List<PlanItemInfo>, List<PlanEventInfo>)> _allPlanData(
  PlanRepository repo,
) {
  return _combineLatest(
    repo.watchItems(includeArchived: true),
    repo.watchEvents(),
    (items, events) => (
      [for (final i in items) planItemInfoOf(i)],
      [for (final e in events) planEventInfoOf(e)],
    ),
  );
}

/// The instant the Plan tab treats as "now" — from [nowTickProvider], so it
/// advances on its own while the app stays open (falling back to the clock on
/// the first frame, before the tick has emitted).
final planNowProvider = Provider<DateTime>(
  (ref) =>
      ref.watch(nowTickProvider).value ?? ref.watch(clockProvider)(),
);

/// Today's 'YYYY-MM-DD' day key in Kathmandu — follows [planNowProvider], so
/// the day view rolls over to the new day at midnight without a restart.
final planTodayProvider = Provider<String>(
  (ref) => KathmanduDay.dayKey(ref.watch(planNowProvider)),
);

/// Optional emoji per Plan kind, live from `app_settings`
/// (`plan.kindEmoji.class|training|exam|other`). Empty when unset.
final planKindEmojiProvider = StreamProvider<Map<String, String>>((ref) {
  return ref
      .watch(settingsRepositoryProvider)
      .watchAll()
      .map(planKindEmojiFrom);
});

/// The emoji for one stored kind string, or null when the kind has none.
final planKindEmojiForProvider = Provider.family<String?, String>((ref, kind) {
  return ref.watch(planKindEmojiProvider).value?[kind];
});

/// Minutes since midnight (0..1440) of the injected clock, Kathmandu wall
/// time. The engine never reads a clock; this is the only place "now" is
/// turned into a minute of day.
final planNowMinuteProvider = Provider<int>((ref) {
  final now = orbitNow(ref.watch(planNowProvider));
  return minutesOfDayOf(now.hour, now.minute);
});

/// One day of the Plan tab: its occurrences in canonical order plus the
/// overlapping pairs (empty = no warning markers).
class DayPlan {
  const DayPlan({
    required this.day,
    required this.occurrences,
    required this.conflicts,
  });

  final String day;
  final List<PlanOccurrence> occurrences;
  final List<PlanConflict> conflicts;

  bool get isOverlapping => conflicts.isNotEmpty;

  /// Whether [occurrence] takes part in at least one overlap.
  bool conflictsOf(PlanOccurrence occurrence) => conflicts.any(
    (c) =>
        (c.a.source == occurrence.source &&
            c.a.sourceId == occurrence.sourceId &&
            c.a.day == occurrence.day) ||
        (c.b.source == occurrence.source &&
            c.b.sourceId == occurrence.sourceId &&
            c.b.day == occurrence.day),
  );
}

/// Occurrences + overlaps for one 'YYYY-MM-DD' day key.
final dayPlanProvider = StreamProvider.family<DayPlan, String>((ref, day) {
  final repo = ref.watch(planRepositoryProvider);
  return _allPlanData(repo).map((data) {
    final occurrences = occurrencesForDay(data.$1, data.$2, day);
    return DayPlan(
      day: day,
      occurrences: occurrences,
      conflicts: planConflicts(occurrences),
    );
  });
});

/// Occurrences for the Week starts..+6 days of the week containing
/// [weekDay], flattened in day order. Any day key of the week works too.
final weekPlanProvider = StreamProvider.family<List<PlanOccurrence>, String>((
  ref,
  weekDay,
) {
  final repo = ref.watch(planRepositoryProvider);
  final firstWeekday = ref.watch(weekStartWeekdayProvider);
  return _allPlanData(repo).map(
    (data) => occurrencesForWeek(
      data.$1,
      data.$2,
      weekDay,
      firstWeekday: firstWeekday,
    ),
  );
});

/// What a "next up" card shows: the block running right now, or the next one
/// that has not started yet.
class PlanUpNext {
  const PlanUpNext({required this.occurrence, required this.isRunning});

  final PlanOccurrence occurrence;

  /// True when the block is in progress at the time the card was computed.
  final bool isRunning;
}

/// The block running at [minuteOfDay], else the first block that starts after
/// it, else null. Never looks at another day (engine rule).
///
/// Blocks are half-open like the engine's: 09:00-10:00 runs from 09:00 and
/// stops at 10:00. When blocks overlap, the one that started first wins, which
/// is the order [occurrencesForDay] already returns.
PlanUpNext? currentOrNextUp(
  List<PlanItemInfo> items,
  List<PlanEventInfo> events,
  String day,
  int minuteOfDay,
) {
  for (final occurrence in occurrencesForDay(items, events, day)) {
    if (isPlanAllDay(occurrence)) continue;
    if (occurrence.startMinute <= minuteOfDay &&
        minuteOfDay < occurrence.endMinute) {
      return PlanUpNext(occurrence: occurrence, isRunning: true);
    }
  }
  final next = nextUp(items, events, day, minuteOfDay);
  return next == null ? null : PlanUpNext(occurrence: next, isRunning: false);
}

/// The running block or the next one, re-evaluated on every minute tick so a
/// started block stays on the card until it ends.
final planNowUpProvider = StreamProvider<PlanUpNext?>((ref) {
  final repo = ref.watch(planRepositoryProvider);
  final ticks = minuteTicks(ref.watch(clockProvider));
  return _combineLatest(_allPlanData(repo), ticks, (data, now) {
    final wall = orbitNow(now);
    return currentOrNextUp(
      data.$1,
      data.$2,
      KathmanduDay.dayKey(now),
      minutesOfDayOf(wall.hour, wall.minute),
    );
  });
});

/// A occurrence (today or in the future) for "Next up" lookahead.
class PlanLookahead {
  const PlanLookahead({
    required this.occurrence,
    required this.isRunning,
    required this.daysAhead,
  });

  final PlanOccurrence occurrence;
  final bool isRunning;

  /// 0 = today, 1 = tomorrow, …
  final int daysAhead;
}

/// The running block, or the next one today, or the first one in the next 7
/// days.
final planNextAheadProvider = StreamProvider<PlanLookahead?>((ref) {
  final repo = ref.watch(planRepositoryProvider);
  final ticks = minuteTicks(ref.watch(clockProvider));
  final today = ref.watch(planTodayProvider);

  return _combineLatest(_allPlanData(repo), ticks, (data, now) {
    final wall = orbitNow(now);
    final minuteOfDay = minutesOfDayOf(wall.hour, wall.minute);

    // 1. Try today
    final todayUp = currentOrNextUp(data.$1, data.$2, today, minuteOfDay);
    if (todayUp != null) {
      return PlanLookahead(
        occurrence: todayUp.occurrence,
        isRunning: todayUp.isRunning,
        daysAhead: 0,
      );
    }

    // 2. Try the next 7 days
    for (var i = 1; i <= 7; i++) {
      final day = addDays(today, i);
      final occurrences = occurrencesForDay(data.$1, data.$2, day);
      final timed = [
        for (final o in occurrences)
          if (!isPlanAllDay(o)) o,
      ];
      if (timed.isNotEmpty) {
        // The first timed occurrence of the day — full-day strips are
        // never "next up".
        return PlanLookahead(
          occurrence: timed.first,
          isRunning: false,
          daysAhead: i,
        );
      }
    }

    return null;
  });
});

/// An exam-kind occurrence within the next [upcomingExamWindowDays] days.
class UpcomingExam {
  const UpcomingExam({required this.occurrence, required this.daysAhead});

  final PlanOccurrence occurrence;

  /// 0 = today, 1 = tomorrow, …
  final int daysAhead;
}

/// How far ahead [upcomingExamsProvider] looks, today included.
const int upcomingExamWindowDays = 30;

/// Exams (weekly or one-off) in the next 30 days, soonest first.
final upcomingExamsProvider = StreamProvider<List<UpcomingExam>>((ref) {
  final repo = ref.watch(planRepositoryProvider);
  final today = ref.watch(planTodayProvider);
  return _allPlanData(repo).map((data) {
    final exams = <UpcomingExam>[];
    for (var offset = 0; offset < upcomingExamWindowDays; offset++) {
      final day = addDays(today, offset);
      for (final occurrence in occurrencesForDay(data.$1, data.$2, day)) {
        if (occurrence.kind == PlanKind.exam) {
          exams.add(UpcomingExam(occurrence: occurrence, daysAhead: offset));
        }
      }
    }
    return exams;
  });
});

/// Occurrences for every day in the inclusive 'YYYY-MM-DD' range
/// `first|last`, keyed by day. Powers the Plan day strip's busy dots and
/// the month calendar sheet; [dayPlanProvider] stays the per-day view.
final planRangeProvider =
    StreamProvider.family<Map<String, List<PlanOccurrence>>, String>((
      ref,
      rangeKey,
    ) {
      final repo = ref.watch(planRepositoryProvider);
      final sep = rangeKey.indexOf('|');
      final first = rangeKey.substring(0, sep);
      final last = rangeKey.substring(sep + 1);
      return _allPlanData(repo).map((data) {
        final byDay = <String, List<PlanOccurrence>>{};
        for (var day = first; day.compareTo(last) <= 0; day = addDays(day, 1)) {
          byDay[day] = occurrencesForDay(data.$1, data.$2, day);
        }
        return byDay;
      });
    });

/// All weekly items (archived included) — the edit sheet needs the raw rows,
/// and the Settings/Plan manage list will reuse this.
final planItemsProvider = StreamProvider<List<PlanItem>>(
  (ref) => ref.watch(planRepositoryProvider).watchItems(includeArchived: true),
);

/// All one-off events — same reason as [planItemsProvider].
final planEventsProvider = StreamProvider<List<PlanEvent>>(
  (ref) => ref.watch(planRepositoryProvider).watchEvents(),
);
