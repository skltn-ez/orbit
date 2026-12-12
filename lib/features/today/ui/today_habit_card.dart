import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/db/app_database.dart';
import '../../../core/haptics.dart';
import '../../../core/theme/orbit_sizes.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/prefs/prefs_providers.dart';
import '../../../core/time/kathmandu_day.dart';
import '../../../core/widgets/dash_strip.dart';
import '../../../core/widgets/orbit_glyph.dart';
import '../../../core/widgets/orbit_snackbar.dart';
import '../../../core/widgets/pop_on_change.dart';
import '../../habits/data/habit_repository.dart';
import '../../habits/providers/habit_providers.dart';
import '../../habits/providers/habit_steps_providers.dart';
import '../../habits/ui/habit_log_sheet.dart';
import '../../habits/ui/steps_sheet.dart';
import '../providers/today_habit_strip_providers.dart';

/// One habit card on Today: icon tile, name, streak and schedule, a 48 dp
/// tick button on the right, and the dash strip under the row.
///
/// The tick toggles a check habit, opens the log sheet for a count or
/// duration habit, and opens the steps sheet for a steps habit.
/// Paused habits show no action (DECISIONS #36).
class TodayHabitCard extends ConsumerWidget {
  const TodayHabitCard({
    required this.habit,
    required this.day,
    this.row,
    this.log,
    this.paused = false,
    this.openDay,
    this.onDashTap,
    this.onCloseDay,
    super.key,
  });

  final Habit habit;

  /// Today's 'YYYY-MM-DD'.
  final String day;

  /// The strip for this habit, or null to hide the strip.
  final HabitStripRow? row;

  /// Today's log for this habit, if any.
  final HabitLog? log;

  /// Paused today: muted, no tick.
  final bool paused;

  /// The dash whose inline day row is open (Week view only), or null.
  final HabitStripDay? openDay;

  /// Tapping a dash (Week view). The section decides whether it opens,
  /// closes or switches the inline row.
  final ValueChanged<int>? onDashTap;

  /// Closes the inline day row.
  final VoidCallback? onCloseDay;

  /// Icon tile edge.
  static const double iconTileSize = 40;

  /// Icon inside the icon tile.
  static const double iconSize = 20;

  /// Round tick button: 48 dp touch target (Android guideline).
  static const double tickSize = 48;

  /// Streak flame.
  static const double flameSize = 14;

  bool get _isCheck => habit.kind == 'check';

  Future<void> _undo(WidgetRef ref) async {
    final existing = log;
    if (existing == null) return;
    await ref.read(habitRepositoryProvider).deleteHabitLog(existing.id);
  }

  Future<void> _complete(WidgetRef ref) async {
    await ref
        .read(habitRepositoryProvider)
        .upsertHabitLog(habitId: habit.id, day: day, value: 1);
    await orbitHaptic(ref, HapticFeedback.lightImpact);
  }

  /// What the tick does for this card right now.
  Future<void> _onTick(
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
      if (!context.mounted) return;
      // Captured now: the card may be gone by the time Undo is tapped.
      final container = ProviderScope.containerOf(context);
      showOrbitSnackBar(
        context,
        '${habit.name} done',
        actionLabel: 'Undo',
        onAction: () => _undoCompletion(container),
      );
      return;
    }
    await HabitLogSheet.show(context, habit: habit, day: day, existingLog: log);
  }

  /// Reverts the tick from the snackbar. Reads today's log at tap time, so
  /// it removes the row this tick wrote.
  Future<void> _undoCompletion(ProviderContainer container) async {
    final current = container
        .read(todayHabitBoardProvider)
        .value
        ?.logsByHabit[habit.id];
    if (current == null) return;
    await container.read(habitRepositoryProvider).deleteHabitLog(current.id);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    final stats = ref.watch(habitStatsProvider(habit.id)).value;
    final streak = stats?.currentStreak ?? 0;
    final statsDone = stats?.todayDone ?? false;
    final stepsState = ref.watch(habitIdsWithStepsProvider);
    final hasSteps = stepsState.value?.contains(habit.id) ?? false;
    // Until the steps set emits, a steps habit would look like a counter.
    final stepsPending = !stepsState.hasValue;
    final target = habit.target ?? 0;
    final checkedToday = log?.value ?? 0;
    final done =
        !paused &&
        (statsDone || (hasSteps && target > 0 && checkedToday >= target));

    final tickEnabled = !paused && !stepsPending;
    final tickEffect = ref.watch(prefsProvider).value?.tickEffect ?? true;

    final card = Container(
      decoration: ShapeDecoration(
        color: colors.surface,
        shape: orbitShape(radius.card),
      ),
      padding: EdgeInsets.fromLTRB(
        space.space4,
        space.space4,
        space.space4,
        row != null ? OrbitSizes.habitCardBottomPadding : space.space4,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: iconTileSize,
                height: iconTileSize,
                decoration: ShapeDecoration(
                  color: colors.surface2,
                  shape: orbitShape(radius.iconTile),
                ),
                child: OrbitGlyph(
                  icon: habit.icon,
                  fallback: LucideIcons.repeat,
                  size: iconSize,
                  color: paused ? colors.muted : colors.ink,
                ),
              ),
              SizedBox(width: space.space3),
              Expanded(
                child: InkWell(
                  key: Key('habit-card-open-${habit.id}'),
                  onTap: () => context.push('/habit/${habit.id}'),
                  borderRadius: BorderRadius.circular(radius.iconTile),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: TodayHabitCard.tickSize,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          habit.name,
                          style: text.cardTitle.copyWith(
                            color: paused ? colors.muted : colors.ink,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        SizedBox(height: space.space1),
                        Row(
                          children: [
                            if (paused)
                              Expanded(
                                child: Text(
                                  'Paused',
                                  style: text.caption.copyWith(
                                    color: colors.muted,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              )
                            else ...[
                              Icon(
                                LucideIcons.flame,
                                size: flameSize,
                                color: streak > 0 ? colors.done : colors.muted,
                              ),
                              SizedBox(width: space.space1),
                              Flexible(
                                child: Text(
                                  '${_streakText(streak)} · '
                                  '${scheduleText(habit.scheduleMask)}',
                                  style: text.caption.copyWith(
                                    color: colors.muted,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              SizedBox(width: space.space3),
              _TickButton(
                habitId: habit.id,
                done: done,
                hasSteps: hasSteps,
                enabled: tickEnabled,
                paused: paused,
                onTap: tickEnabled
                    ? () => _onTick(
                        context,
                        ref,
                        done: done,
                        hasSteps: hasSteps,
                      )
                    : null,
              ),
            ],
          ),
          if (row != null) ...[
            const SizedBox(height: OrbitSizes.habitStripGap),
            DashStrip(
              states: row!.states,
              todayIndex: row!.todayIndex,
              // Taps only in Week view, and only on days the rule allows.
              onTapIndex: row!.view == HabitStripView.week ? onDashTap : null,
              tappable: row!.tappable,
            ),
          ],
          if (openDay != null) ...[
            SizedBox(height: space.space2),
            _DayRow(habit: habit, day: openDay!, onClose: onCloseDay),
          ],
        ],
      ),
    );

    // The Tick effect pref simply switches the shared card pop off; the
    // haptic on tick stays governed by the Haptics flag (orbitHaptic).
    return tickEffect ? PopOnChange(trigger: done, child: card) : card;
  }

  static String _streakText(int streak) =>
      streak > 0 ? '$streak day streak' : 'No streak yet';
}

/// The inline row under a card for one tapped day (Week view): "Tue 8 Dec ·
/// Done" with Mark done or Undo, and a close button.
///
/// Mark done writes the day's full value (check = 1, count/duration = target).
/// Undo deletes that day's log row. A steps habit opens the steps sheet for
/// the day instead, so its checklist rows stay in step with the count.
class _DayRow extends ConsumerWidget {
  const _DayRow({
    required this.habit,
    required this.day,
    required this.onClose,
  });

  final Habit habit;
  final HabitStripDay day;
  final VoidCallback? onClose;

  static const List<String> _weekdays = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  static const List<String> _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  /// "Tue 8 Dec" for a Kathmandu 'YYYY-MM-DD' key.
  static String _dayLabel(String dayKey) {
    final wall = KathmanduDay.fromDayKey(dayKey);
    if (wall == null) return dayKey;
    return '${_weekdays[wall.weekday - 1]} ${wall.day} '
        '${_months[wall.month - 1]}';
  }

  bool get _done => day.state == DashState.done;

  String get _statusText {
    switch (day.state) {
      case DashState.done:
        return 'Done';
      case DashState.partial:
        final target = habit.target;
        return target == null
            ? 'Partial ${day.value}'
            : 'Partial ${day.value}/$target';
      case DashState.empty:
      case DashState.muted:
        return 'Not done';
    }
  }

  Future<void> _onAction(
    BuildContext context,
    WidgetRef ref, {
    required bool hasSteps,
  }) async {
    if (hasSteps) {
      await StepsSheet.show(context, habit: habit, day: day.day);
      return;
    }
    final repo = ref.read(habitRepositoryProvider);
    if (_done) {
      final logId = day.logId;
      if (logId != null) await repo.deleteHabitLog(logId);
      return;
    }
    await repo.upsertHabitLog(
      habitId: habit.id,
      day: day.day,
      value: habit.kind == 'check' ? 1 : (habit.target ?? 1),
    );
    await orbitHaptic(ref, HapticFeedback.lightImpact);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final hasSteps =
        ref.watch(habitIdsWithStepsProvider).value?.contains(habit.id) ?? false;

    return Material(
      color: colors.surface2,
      shape: orbitShape(radius.chip),
      child: Padding(
        padding: EdgeInsets.only(left: space.space4, right: space.space1),
        child: Row(
          children: [
            Expanded(
              child: Text(
                '${_dayLabel(day.day)} · $_statusText',
                style: text.bodyStrong.copyWith(color: colors.ink),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            TextButton(
              key: Key('habit-day-action-${habit.id}'),
              style: TextButton.styleFrom(
                minimumSize: const Size(
                  TodayHabitCard.tickSize,
                  TodayHabitCard.tickSize,
                ),
              ),
              onPressed: () => _onAction(context, ref, hasSteps: hasSteps),
              child: Text(
                _done ? 'Undo' : 'Mark done',
                style: text.label.copyWith(color: colors.ink),
              ),
            ),
            IconButton(
              key: Key('habit-day-close-${habit.id}'),
              tooltip: 'Close',
              onPressed: onClose,
              icon: Icon(LucideIcons.x, size: 18, color: colors.muted),
            ),
          ],
        ),
      ),
    );
  }
}

/// The round tick on the right of a habit card (48 dp).
class _TickButton extends StatelessWidget {
  const _TickButton({
    required this.habitId,
    required this.done,
    required this.hasSteps,
    required this.enabled,
    required this.paused,
    required this.onTap,
  });

  final int habitId;
  final bool done;
  final bool hasSteps;
  final bool enabled;
  final bool paused;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;

    final IconData icon;
    if (hasSteps) {
      icon = LucideIcons.listChecks;
    } else {
      icon = LucideIcons.check;
    }
    final Color iconColor;
    if (done) {
      iconColor = colors.onAccent;
    } else {
      iconColor = paused ? colors.disabled : colors.muted;
    }

    final label = paused
        ? 'Paused'
        : done
        ? 'Undo'
        : hasSteps
        ? 'Open checklist'
        : 'Complete';

    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: Material(
        color: done ? colors.done : colors.surface2,
        shape: const CircleBorder(),
        child: InkWell(
          key: Key('habit-card-tick-$habitId'),
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: TodayHabitCard.tickSize,
            height: TodayHabitCard.tickSize,
            child: Icon(icon, size: TodayHabitCard.iconSize, color: iconColor),
          ),
        ),
      ),
    );
  }
}

/// "Daily", "Weekdays", "Weekends" or the short days, e.g. "Mon, Wed, Fri".
/// [mask] is the weekday bitmask Mon=1 … Sun=64.
String scheduleText(int mask) {
  if (mask == 127) return 'Daily';
  if (mask == 31) return 'Weekdays';
  if (mask == 96) return 'Weekends';
  const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  final picked = [
    for (var i = 0; i < names.length; i++)
      if ((mask & (1 << i)) != 0) names[i],
  ];
  return picked.isEmpty ? 'Never' : picked.join(', ');
}

/// Lucide icon for a habit's stored icon name. Unknown or null names get a
/// default icon.
IconData habitCardIcon(String? name) {
  switch (name) {
    case 'dumbbell':
      return LucideIcons.dumbbell;
    case 'book-open':
      return LucideIcons.bookOpen;
    case 'droplet':
      return LucideIcons.droplet;
    case 'moon':
      return LucideIcons.moon;
    case 'sun':
      return LucideIcons.sun;
    case 'heart':
      return LucideIcons.heart;
    case 'star':
      return LucideIcons.star;
    case 'zap':
      return LucideIcons.zap;
    case 'coffee':
      return LucideIcons.coffee;
    case 'footprints':
      return LucideIcons.footprints;
    case 'timer':
      return LucideIcons.timer;
    case 'brain':
      return LucideIcons.brain;
    case 'music':
      return LucideIcons.music;
    case 'target':
      return LucideIcons.target;
    case 'smile':
      return LucideIcons.smile;
    case 'leaf':
      return LucideIcons.leaf;
    default:
      return LucideIcons.repeat;
  }
}
