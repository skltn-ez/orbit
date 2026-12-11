import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/widgets/dash_strip.dart';
import 'package:orbit/features/habits/engine/habit_engine.dart';
import 'package:orbit/features/today/providers/today_habit_strip_providers.dart';

/// Wednesday 11 Mar 2026 in Asia/Kathmandu.
const _today = '2026-03-11';

/// A habit created long before the window, so every day is after its start.
final _created = DateTime.utc(2025, 12, 1).millisecondsSinceEpoch;

HabitInfo _info({
  String kind = 'check',
  int? target,
  int mask = 127,
  bool steps = false,
  String? pausedFrom,
  String? pausedUntil,
  int? createdAtMs,
}) {
  return HabitInfo(
    id: 1,
    kind: kind,
    target: target,
    scheduleMask: mask,
    createdAtMs: createdAtMs ?? _created,
    hasSteps: steps,
    pausedFrom: pausedFrom,
    pausedUntil: pausedUntil,
  );
}

/// Every day from [from] to [to] inclusive, logged with [value].
Map<String, int> _range(String from, String to, int value) {
  final out = <String, int>{};
  for (var d = from; d.compareTo(to) <= 0; d = addDays(d, 1)) {
    out[d] = value;
  }
  return out;
}

HabitStripRow _row(
  HabitInfo info, {
  Map<String, int> logs = const <String, int>{},
  Map<String, int> logIds = const <String, int>{},
  HabitStripView view = HabitStripView.week,
}) {
  return buildHabitStripRow(
    habit: info,
    logsByDay: logs,
    logIds: logIds,
    view: view,
    today: _today,
  );
}

void main() {
  group('week view', () {
    test('seven days ending today: done, empty and a pending today', () {
      final row = _row(_info(), logs: {'2026-03-10': 1});

      expect(row.days.map((d) => d.day).toList(), [
        '2026-03-05',
        '2026-03-06',
        '2026-03-07',
        '2026-03-08',
        '2026-03-09',
        '2026-03-10',
        '2026-03-11',
      ]);
      expect(row.states, [
        DashState.empty,
        DashState.empty,
        DashState.empty,
        DashState.empty,
        DashState.empty,
        DashState.done,
        DashState.empty,
      ]);
      expect(row.todayIndex, 6);
    });

    test('unscheduled days are muted and not tappable', () {
      // Mon-Fri only (mask 31). 7 Mar is a Saturday, 8 Mar a Sunday.
      final row = _row(_info(mask: 31));

      expect(row.days[2].state, DashState.muted);
      expect(row.days[2].editable, isFalse);
      expect(row.days[3].state, DashState.muted);
      expect(row.days[4].state, DashState.empty);
      expect(row.days[4].editable, isTrue);
    });

    test('paused days are muted and not tappable (DECISIONS #36)', () {
      final row = _row(
        _info(pausedFrom: '2026-03-09', pausedUntil: '2026-03-10'),
        logs: {'2026-03-10': 1},
      );

      expect(row.days[4].state, DashState.muted);
      expect(row.days[5].state, DashState.muted);
      expect(row.days[4].editable, isFalse);
      expect(row.days[5].editable, isFalse);
      expect(row.days[6].editable, isTrue);
    });

    test('days before the start day are muted and not tappable', () {
      final row = _row(
        _info(createdAtMs: DateTime.utc(2026, 3, 9).millisecondsSinceEpoch),
      );

      expect(row.days[3].state, DashState.muted);
      expect(row.days[3].editable, isFalse);
      // 9 Mar is the start day itself.
      expect(row.days[4].state, DashState.empty);
      expect(row.days[4].editable, isTrue);
    });

    test('a partly done count habit is partial', () {
      final row = _row(
        _info(kind: 'count', target: 4),
        logs: {'2026-03-10': 2},
      );

      expect(row.days[5].state, DashState.partial);
      expect(row.days[5].value, 2);
    });

    test('steps habit: 2 of 4 is partial, 4 of 4 is done', () {
      final partial = _row(
        _info(kind: 'count', target: 4, steps: true),
        logs: {'2026-03-10': 2},
      );
      final done = _row(
        _info(kind: 'count', target: 4, steps: true),
        logs: {'2026-03-10': 4},
      );

      expect(partial.days[5].state, DashState.partial);
      expect(done.days[5].state, DashState.done);
    });

    test('the log id of a day is carried for undo', () {
      final row = _row(
        _info(),
        logs: {'2026-03-10': 1},
        logIds: {'2026-03-10': 77},
      );

      expect(row.days[5].logId, 77);
      expect(row.days[4].logId, isNull);
    });
  });

  group('month view', () {
    test('thirty days ending today', () {
      final row = _row(_info(), view: HabitStripView.month);

      expect(row.days.length, 30);
      expect(row.days.first.day, '2026-02-10');
      expect(row.days.last.day, _today);
      expect(dashCountFor(HabitStripView.month), 30);
    });
  });

  group('year view', () {
    test('twelve months ending with the current month', () {
      final row = _row(_info(), view: HabitStripView.year);

      expect(row.days.length, 12);
      expect(row.days.first.day, '2025-04-01');
      expect(row.days.last.day, '2026-03-01');
      expect(row.todayIndex, 11);
      expect(dashCountFor(HabitStripView.year), 12);
    });

    test('a month is done when all its scheduled days are done', () {
      // Every day of March up to yesterday is done; today is pending and
      // left out (DECISIONS #16), so March is done.
      final logs = _range('2026-03-01', '2026-03-10', 1);
      final row = _row(_info(), logs: logs, view: HabitStripView.year);

      expect(row.days.last.state, DashState.done);
    });

    test('half of a month is partial, nothing is empty', () {
      // February 2026 has 28 scheduled days; 14 are done = 50%.
      final logs = _range('2026-02-01', '2026-02-14', 1);
      final row = _row(_info(), logs: logs, view: HabitStripView.year);

      expect(row.days[10].day, '2026-02-01');
      expect(row.days[10].state, DashState.partial);
      // January has no logs at all: empty, not muted.
      expect(row.days[9].state, DashState.empty);
    });

    test('months before the habit started are muted', () {
      final row = _row(_info(), view: HabitStripView.year);

      // April to November 2025 are before the 1 Dec 2025 start day.
      for (var i = 0; i <= 7; i++) {
        expect(row.days[i].state, DashState.muted, reason: 'month $i');
      }
      expect(row.days[8].state, DashState.empty);
    });

    test('a paused month is muted', () {
      final row = _row(
        _info(pausedFrom: '2026-03-01'),
        logs: _range('2026-02-01', '2026-02-28', 1),
        view: HabitStripView.year,
      );

      expect(row.days.last.state, DashState.muted);
      expect(row.days[10].state, DashState.done);
    });

    test(
      'steps habit: partial credit counts, 2 of 4 a day is half a month',
      () {
        // Every day of February at 2 of 4 steps = credit 0.5 = partial.
        final logs = _range('2026-02-01', '2026-02-28', 2);
        final row = _row(
          _info(kind: 'count', target: 4, steps: true),
          logs: logs,
          view: HabitStripView.year,
        );

        expect(row.days[10].state, DashState.partial);
      },
    );

    test('steps habit: one step of four a day is too little for partial', () {
      // 1 of 4 = credit 0.25 each day, below the 50% partial line.
      final logs = _range('2026-02-01', '2026-02-28', 1);
      final row = _row(
        _info(kind: 'count', target: 4, steps: true),
        logs: logs,
        view: HabitStripView.year,
      );

      expect(row.days[10].state, DashState.empty);
    });
  });
}
