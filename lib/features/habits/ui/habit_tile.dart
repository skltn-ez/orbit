import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/db/app_database.dart';
import '../../../core/motion/orbit_motion.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/animated_progress_bar.dart';
import '../../../core/widgets/pop_on_change.dart';
import '../data/habit_repository.dart';
import '../providers/habit_providers.dart';
import '../providers/habit_steps_providers.dart';
import 'habit_log_sheet.dart';
import 'steps_sheet.dart';

/// One habit row on Today.
///
/// * Done today: the whole row is a lilac block, title and caption in
///   `on-block`, and the right button is an `on-block` circle with a lilac
///   check (tap = undo).
/// * Pending: a `surface` row with a lilac ring on the right (tap = check a
///   check habit, or open the log sheet for count/duration).
/// * Steps: a `surface` row with a 6 px bar and "2 / 4 steps"; the ring
///   holds a list icon and opens the checklist sheet.
///
/// The row body opens the habit detail; long-press keeps the old sheet
/// behaviour. [log] is today's log (null = nothing logged yet), [day] is
/// today's 'YYYY-MM-DD'.
class HabitTile extends ConsumerWidget {
  const HabitTile({
    required this.habit,
    required this.day,
    this.log,
    this.paused = false,
    super.key,
  });

  final Habit habit;
  final String day;
  final HabitLog? log;

  /// Paused today: shown muted under "Paused", no check action (#36).
  final bool paused;

  /// Vertical row padding from the approved mockup.
  static const double rowPadding = 14;

  /// The round action target on the right.
  static const double actionSize = 44;

  /// Ring thickness on a pending row.
  static const double ringWidth = 2;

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

  Future<void> _undo(WidgetRef ref) async {
    final existing = log;
    if (existing == null) return;
    await ref.read(habitRepositoryProvider).deleteHabitLog(existing.id);
  }

  Future<void> _complete(WidgetRef ref) async {
    await ref
        .read(habitRepositoryProvider)
        .upsertHabitLog(habitId: habit.id, day: day, value: 1);
    await HapticFeedback.lightImpact();
  }

  /// What the right-hand button does for this row.
  Future<void> _onAction(
    BuildContext context,
    WidgetRef ref, {
    required bool done,
    required bool hasSteps,
  }) async {
    if (hasSteps) {
      await StepsSheet.show(context, habit: habit, day: day);
      return;
    }
    if (done) {
      await _undo(ref);
      return;
    }
    if (_isCheck) {
      await _complete(ref);
      return;
    }
    // Count and duration: the sheet sets an exact value.
    await HabitLogSheet.show(context, habit: habit, day: day, existingLog: log);
  }

  void _openDetail(BuildContext context) => context.push('/habit/${habit.id}');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final stats = ref.watch(habitStatsProvider(habit.id)).value;
    final streak = stats?.currentStreak ?? 0;
    final done = stats?.todayDone ?? false;
    final stepsState = ref.watch(habitIdsWithStepsProvider);
    final hasSteps = stepsState.value?.contains(habit.id) ?? false;
    // Until the steps set emits, a steps habit (kind 'count') would look
    // like a plain counter and the action would open the numeric sheet.
    final stepsPending = !stepsState.hasValue;
    final target = habit.target ?? 0;
    final checkedToday = log?.value ?? 0;
    final doneBlock =
        !paused && (done || (hasSteps && target > 0 && checkedToday >= target));

    final caption = paused
        ? 'Paused'
        : _caption(
            done: doneBlock,
            hasSteps: hasSteps,
            streak: streak,
            checkedToday: checkedToday,
            target: target,
          );

    return PopOnChange(
      trigger: done,
      child: Padding(
        padding: EdgeInsets.only(bottom: space.space3),
        child: AnimatedContainer(
          duration: OrbitMotion.of(context),
          curve: OrbitMotion.curve,
          decoration: BoxDecoration(
            color: doneBlock ? colors.blockFill(colors.habit) : colors.surface,
            borderRadius: BorderRadius.circular(radius.radiusRow),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: () => _openDetail(context),
              onLongPress: paused || stepsPending
                  ? null
                  : () => hasSteps
                        ? StepsSheet.show(context, habit: habit, day: day)
                        : _isCheck
                        ? null
                        : HabitLogSheet.show(
                            context,
                            habit: habit,
                            day: day,
                            existingLog: log,
                          ),
              borderRadius: BorderRadius.circular(radius.radiusRow),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: space.space4,
                  vertical: rowPadding,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            habit.name,
                            style: text.rowTitle.copyWith(
                              color: doneBlock
                                  ? colors.onBlockFill(colors.habit)
                                  : colors.ink,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          SizedBox(height: space.space1),
                          Text(
                            caption,
                            style: text.caption.copyWith(
                              color: doneBlock
                                  ? colors.onBlockFill(colors.habit)
                                  : colors.muted,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (hasSteps && !doneBlock) ...[
                            SizedBox(height: space.space2),
                            AnimatedProgressBar(
                              value: target == 0 ? 0 : checkedToday / target,
                              color: colors.habit,
                              trackColor: colors.hairline,
                            ),
                          ],
                        ],
                      ),
                    ),
                    SizedBox(width: space.space3),
                    _ActionButton(
                      habitId: habit.id,
                      size: actionSize,
                      ringWidth: ringWidth,
                      done: doneBlock,
                      hasSteps: hasSteps,
                      semanticLabel: paused ? 'Paused' : null,
                      onTap: paused || stepsPending
                          ? null
                          : () => _onAction(
                              context,
                              ref,
                              done: doneBlock,
                              hasSteps: hasSteps,
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _caption({
    required bool done,
    required bool hasSteps,
    required int streak,
    required int checkedToday,
    required int target,
  }) {
    final streakText = streak > 0 ? '$streak day streak' : '';
    if (hasSteps) {
      if (done) {
        return streakText.isEmpty
            ? '$checkedToday / $target steps'
            : '$checkedToday / $target steps · $streakText';
      }
      return '$checkedToday / $target steps';
    }
    if (done) {
      if (_isCheck) return streakText.isEmpty ? 'Done' : 'Done · $streakText';
      return streakText.isEmpty
          ? '$checkedToday / $target$_unitSuffix'
          : '$checkedToday / $target$_unitSuffix · $streakText';
    }
    if (_isCheck) {
      return streakText.isEmpty ? 'Tap to check off' : streakText;
    }
    return _valueLabel;
  }

  String get _unitSuffix {
    final unit = habit.unit;
    return unit != null && unit.isNotEmpty ? ' $unit' : '';
  }
}

/// The 44x44 round action on the right of a habit row.
class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.habitId,
    required this.size,
    required this.ringWidth,
    required this.done,
    required this.hasSteps,
    required this.onTap,
    this.semanticLabel,
  });

  final int habitId;
  final double size;
  final double ringWidth;

  /// The row is a done block: filled `on-block` circle with a lilac check.
  final bool done;

  /// Steps habits always open the checklist sheet.
  final bool hasSteps;

  /// Overrides the a11y label (paused rows announce "Paused", not an
  /// action they cannot perform).
  final String? semanticLabel;

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;

    final icon = done
        ? LucideIcons.check
        : hasSteps
        ? LucideIcons.listChecks
        : null;

    return Semantics(
      button: true,
      label:
          semanticLabel ??
          (done ? 'Undo' : (hasSteps ? 'Open checklist' : 'Complete')),
      child: Material(
        color: done ? colors.onBlock : colors.surface,
        shape: CircleBorder(
          side: done
              ? BorderSide.none
              : BorderSide(color: colors.habit, width: ringWidth),
        ),
        child: InkWell(
          key: Key('habit-action-$habitId'),
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: size,
            height: size,
            child: icon == null
                ? null
                : Icon(icon, size: 20, color: colors.habit),
          ),
        ),
      ),
    );
  }
}
