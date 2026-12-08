import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/db/app_database.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/pop_on_change.dart';
import '../data/habit_repository.dart';
import '../providers/habit_providers.dart';
import 'habit_log_sheet.dart';

/// One habit row on the Today tab: name, streak, value and done state.
///
/// [log] is today's log for this habit (null = nothing logged yet).
/// [day] is today's 'YYYY-MM-DD' key.
class HabitTile extends ConsumerWidget {
  const HabitTile({
    required this.habit,
    required this.day,
    this.log,
    super.key,
  });

  final Habit habit;
  final String day;
  final HabitLog? log;

  bool get _isCheck => habit.kind == 'check';

  String get _valueLabel {
    if (_isCheck) return '';
    final value = log?.value ?? 0;
    final target = habit.target;
    final unit = habit.unit;
    final targetText = target != null ? '$target' : '-';
    final unitText = unit != null && unit.isNotEmpty ? ' $unit' : '';
    return '$value / $targetText$unitText';
  }

  Future<void> _onTap(BuildContext context, WidgetRef ref) async {
    final repo = ref.read(habitRepositoryProvider);
    if (_isCheck) {
      if (log != null && log!.value >= 1) {
        await repo.deleteHabitLog(log!.id);
      } else {
        await repo.upsertHabitLog(habitId: habit.id, day: day, value: 1);
        await HapticFeedback.lightImpact();
      }
      return;
    }
    if (habit.kind == 'count') {
      // Tap = +1; long-press opens the sheet for an exact value.
      final current = log?.value ?? 0;
      final target = habit.target;
      final doneBefore = target != null && current >= target;
      await repo.upsertHabitLog(
        habitId: habit.id,
        day: day,
        value: current + 1,
      );
      if (!doneBefore && target != null && current + 1 >= target) {
        await HapticFeedback.lightImpact();
      }
      return;
    }
    // duration -> sheet for minutes
    await HabitLogSheet.show(
      context,
      habit: habit,
      day: day,
      existingLog: log,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final stats = ref.watch(habitStatsProvider(habit.id)).value;
    final streak = stats?.currentStreak ?? 0;
    final done = stats?.todayDone ?? false;

    return PopOnChange(
      // The tick pops when the habit becomes done — not on every rebuild and
      // not for a tile that mounts already done.
      trigger: done,
      child: Padding(
        padding: EdgeInsets.only(bottom: space.space3),
        child: Material(
        color: colors.surface,
        borderRadius: BorderRadius.circular(radius.radiusMd),
        child: InkWell(
          onTap: () => _onTap(context, ref),
          onLongPress: _isCheck
              ? null
              : () => HabitLogSheet.show(
                  context,
                  habit: habit,
                  day: day,
                  existingLog: log,
                ),
          borderRadius: BorderRadius.circular(radius.radiusMd),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: space.space4,
              vertical: space.space3,
            ),
            child: Row(
              children: [
                // Streak flame + count (or done check for check habits)
                SizedBox(
                  width: space.space6 * 2,
                  child: Column(
                    children: [
                      Icon(
                        _isCheck
                            ? (done
                                ? LucideIcons.checkCircle2
                                : LucideIcons.circle)
                            : LucideIcons.flame,
                        size: 20,
                        color: done || (!_isCheck && streak > 0)
                            ? colors.habit
                            : colors.muted,
                      ),
                      if (!_isCheck) ...[
                        SizedBox(height: space.space1),
                        Text(
                          '$streak',
                          style: text.caption.copyWith(
                            color: streak > 0 ? colors.habit : colors.muted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                SizedBox(width: space.space3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GestureDetector(
                        onTap: () => context.push('/habit/${habit.id}'),
                        child: Text(
                          habit.name,
                          style: text.rowTitle.copyWith(color: colors.ink),
                        ),
                      ),
                      SizedBox(height: space.space1),
                      Text(
                        _isCheck
                            ? (streak > 0
                                ? '$streak day streak'
                                : 'Tap to check off')
                            : _valueLabel,
                        style: text.caption.copyWith(color: colors.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        ),
      ),
    );
  }
}
