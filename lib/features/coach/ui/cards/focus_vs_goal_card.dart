import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/orbit_theme.dart';
import '../../../../core/time/day_key.dart';
import '../../../../core/widgets/orbit_card.dart';
import '../../../focus/domain/focus_info.dart';
import '../../../focus/providers/focus_providers.dart';
import '../../../habits/engine/habit_engine.dart' show addDays;
import '../../../habits/providers/habit_providers.dart';

/// The `focus_vs_goal` Coach card: focused minutes over the last
/// [days] (7 or 30, registry-validated) against the same-length period
/// right before it, plus the habits those minutes went to. Every number
/// comes from [FocusSessionInfo] rows via the focus domain helpers — the
/// model never supplies a figure.
class FocusVsGoalCard extends ConsumerWidget {
  const FocusVsGoalCard({required this.days, this.cardKey, super.key});

  /// Window in days: 7 or 30 (registry-validated, default 30).
  final int days;

  /// Test/find key on the card.
  final Key? cardKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;

    final sessions = ref.watch(focusSessionsProvider).value;
    if (sessions == null) {
      return Text(
        'Reading your focus…',
        style: text.caption.copyWith(color: colors.muted),
      );
    }

    final today = ref.watch(dayKeyProvider);
    final infos = [
      for (final s in sessions)
        FocusSessionInfo(
          startedAtMs: s.startedAt,
          endedAtMs: s.endedAt,
          habitId: s.habitId,
        ),
    ];

    final from = addDays(today, -(days - 1));
    final previousFrom = addDays(today, -(2 * days - 1));
    final previousTo = addDays(today, -days);

    final current = focusMinutesInRange(infos, from, today);
    final previous = focusMinutesInRange(infos, previousFrom, previousTo);
    if (current == 0 && previous == 0) {
      return Text(
        'No focus sessions yet.',
        style: text.caption.copyWith(color: colors.muted),
      );
    }

    final byHabitId = focusMinutesByHabitInRange(infos, from, today);
    final habitNames = {
      for (final habit in ref.watch(allHabitsProvider).value ?? const [])
        habit.id: habit.name,
    };
    final topHabits = [
      for (final entry in byHabitId.entries)
        if (entry.value > 0 && habitNames[entry.key] != null)
          (name: habitNames[entry.key]!, minutes: entry.value),
    ]..sort((a, b) {
        final byMinutes = b.minutes.compareTo(a.minutes);
        return byMinutes != 0 ? byMinutes : a.name.compareTo(b.name);
      });

    return OrbitCard(
      key: cardKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Focus · last $days days',
            style: text.label.copyWith(color: colors.ink),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          SizedBox(height: context.orbitSpace.space3),
          _FocusRow(
            label: 'This period',
            value: formatFocusMinutes(current),
            emphasis: true,
          ),
          _FocusRow(
            label: 'Previous $days days',
            value: formatFocusMinutes(previous),
          ),
          _FocusRow(
            label: 'Per day',
            value: formatFocusMinutes((current / days).round()),
          ),
          _FocusRow(label: 'Change', value: _changeLabel(current, previous)),
          for (final habit in topHabits.take(3))
            _FocusRow(
              label: '"${habit.name}"',
              value: formatFocusMinutes(habit.minutes),
            ),
        ],
      ),
    );
  }

  /// Percent change vs the previous period; 'New' when there was none.
  static String _changeLabel(int current, int previous) {
    if (previous == 0) return current == 0 ? 'None' : 'New';
    final pct = ((current - previous) * 100 / previous).round();
    if (pct == 0) return 'Level';
    return pct > 0 ? '+$pct%' : '$pct%';
  }
}

class _FocusRow extends StatelessWidget {
  const _FocusRow({
    required this.label,
    required this.value,
    this.emphasis = false,
  });

  final String label;
  final String value;
  final bool emphasis;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;

    return Padding(
      padding: EdgeInsets.only(top: space.space1),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: text.caption.copyWith(color: colors.text2),
            ),
          ),
          Text(
            value,
            style: (emphasis ? text.cardTitle : text.bodyStrong).copyWith(
              color: colors.ink,
            ),
          ),
        ],
      ),
    );
  }
}
