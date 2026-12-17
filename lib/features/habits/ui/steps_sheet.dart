import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/db/app_database.dart';
import '../../../core/haptics.dart';
import '../../../core/theme/orbit_sizes.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/animated_progress_bar.dart';
import '../../../core/widgets/orbit_button.dart';
import '../../../core/widgets/orbit_sheet.dart';
import '../data/steps_repository.dart';
import '../providers/habit_steps_providers.dart';

/// The day's checklist for a "steps" habit: one row per step, ticking writes
/// the step log and `habit_logs.value` together (one transaction).
///
/// The pop + haptic for the whole habit fire on the Today tile (its
/// [PopOnChange] watches `todayDone`), but the last step also gets the same
/// light haptic here so the tick feels immediate.
class StepsSheet extends ConsumerWidget {
  const StepsSheet({required this.habit, required this.day, super.key});

  final Habit habit;

  /// 'YYYY-MM-DD' day being edited (today from the clock).
  final String day;

  static Future<void> show(
    BuildContext context, {
    required Habit habit,
    required String day,
  }) {
    return showOrbitSheet<void>(
      context,
      builder: (_) => StepsSheet(habit: habit, day: day),
    );
  }

  Future<void> _toggle(
    BuildContext context,
    WidgetRef ref,
    HabitStep step,
    Set<int> checked,
  ) async {
    final repo = ref.read(stepsRepositoryProvider);
    final wasDone = checked.length >= (habit.target ?? 0);
    final count = await repo.toggleStep(
      habitId: habit.id,
      stepId: step.id,
      day: day,
    );
    final target = habit.target ?? 0;
    if (target > 0 && !wasDone && count >= target) {
      await orbitHaptic(ref, HapticFeedback.lightImpact);
    }
    // Nothing else to do: the step streams repaint the sheet.
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final stepsAsync = ref.watch(habitStepsProvider(habit.id));
    final checked =
        ref
            .watch(habitCheckedStepsProvider((habitId: habit.id, day: day)))
            .value ??
        const <int>{};
    final steps = stepsAsync.value ?? const <HabitStep>[];
    final target = steps.isEmpty ? (habit.target ?? 0) : steps.length;
    final done = target > 0 && checked.length >= target;

    return Padding(
      padding: EdgeInsets.only(
        left: space.space5,
        right: space.space5,
        top: space.space4,
        bottom: MediaQuery.of(context).viewInsets.bottom + space.space5,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            habit.name,
            style: text.rowTitle.copyWith(color: colors.ink),
          ),
          SizedBox(height: space.space1),
          Text(
            '${checked.length} of $target steps',
            style: text.caption.copyWith(color: colors.muted),
          ),
          SizedBox(height: space.space3),
          AnimatedProgressBar(
            value: target == 0 ? 0 : checked.length / target,
            color: colors.habit,
            trackColor: colors.hairline,
          ),
          SizedBox(height: space.space4),
          for (final step in steps)
            _StepRow(
              key: ValueKey('step-${step.id}'),
              title: step.title,
              checked: checked.contains(step.id),
              onTap: () => _toggle(context, ref, step, checked),
            ),
          SizedBox(height: space.space3),
          if (done)
            Text(
              'Done for today.',
              style: text.caption.copyWith(color: colors.habit),
            ),
          SizedBox(height: space.space2),
          Center(
            child: OrbitButton(
              label: 'Close',
              variant: OrbitButtonVariant.secondary,
              size: OrbitButtonSize.compact,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
        ],
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.title,
    required this.checked,
    required this.onTap,
    super.key,
  });

  final String title;
  final bool checked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Padding(
      padding: EdgeInsets.only(bottom: space.space2),
      child: Material(
        color: colors.ground,
        borderRadius: BorderRadius.circular(radius.radiusMd),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(radius.radiusMd),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: space.space4,
              vertical: space.space3,
            ),
            child: Row(
              children: [
                Icon(
                  checked ? LucideIcons.checkCircle2 : LucideIcons.circle,
                  size: OrbitSizes.iconLarge,
                  color: checked ? colors.habit : colors.muted,
                ),
                SizedBox(width: space.space3),
                Expanded(
                  child: Text(
                    title,
                    style: text.body.copyWith(
                      color: checked ? colors.muted : colors.ink,
                      decoration: checked ? TextDecoration.lineThrough : null,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
