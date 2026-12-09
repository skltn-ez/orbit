import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/db/app_database.dart';
import '../../../core/theme/orbit_colors.dart';
import '../../../core/theme/orbit_radius.dart';
import '../../../core/theme/orbit_space.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/kathmandu_day.dart';
import '../../../core/widgets/animated_number.dart';
import '../../../core/widgets/appear_on_mount.dart';
import '../data/habit_repository.dart';
import '../providers/habit_providers.dart';
import 'habit_log_sheet.dart';
import 'habit_pause_sheet.dart';

/// Habit detail: streaks, completion rates and a 12-week heatmap.
/// Tapping a past heatmap cell opens the log sheet for that day.
class HabitDetailScreen extends ConsumerWidget {
  const HabitDetailScreen({required this.habitId, super.key});

  final int habitId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;

    final habitAsync = ref.watch(allHabitsProvider);
    final statsAsync = ref.watch(habitStatsProvider(habitId));
    final heatmapAsync = ref.watch(
      habitHeatmapProvider((habitId: habitId, weeks: 12)),
    );
    final logsAsync = ref.watch(habitLogsProvider(habitId));

    return Scaffold(
      backgroundColor: colors.ground,
      body: SafeArea(
        child: habitAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('$e')),
          data: (habits) {
            Habit? found;
            for (final h in habits) {
              if (h.id == habitId) found = h;
            }
            final habit = found;
            if (habit == null) {
              return Center(
                child: Text(
                  'Habit not found',
                  style: text.body.copyWith(color: colors.muted),
                ),
              );
            }
            return ListView(
              padding: EdgeInsets.symmetric(
                horizontal: space.space5,
                vertical: space.space4,
              ),
              children: [
                // Header
                Row(
                  children: [
                    IconButton(
                      icon: Icon(LucideIcons.arrowLeft, color: colors.ink),
                      onPressed: () => context.pop(),
                    ),
                    Expanded(
                      child: Text(
                        habit.name,
                        style: text.screenTitle.copyWith(color: colors.ink),
                      ),
                    ),
                    PopupMenuButton<String>(
                      icon: Icon(LucideIcons.moreVertical, color: colors.muted),
                      color: colors.surface,
                      onSelected: (value) async {
                        if (value == 'edit') {
                          await context.push('/habit/$habitId/edit');
                        } else if (value == 'pause') {
                          final today = KathmanduDay.dayKey(
                            ref.read(clockProvider)(),
                          );
                          await HabitPauseSheet.show(
                            context,
                            habit: habit,
                            today: today,
                          );
                        } else if (value == 'archive') {
                          await _confirmArchive(context, ref, habit);
                        }
                      },
                      itemBuilder: (context) => [
                        PopupMenuItem(
                          value: 'edit',
                          child: Text(
                            'Edit',
                            style: text.body.copyWith(color: colors.ink),
                          ),
                        ),
                        PopupMenuItem(
                          value: 'pause',
                          child: Text(
                            'Pause habit…',
                            style: text.body.copyWith(color: colors.ink),
                          ),
                        ),
                        PopupMenuItem(
                          value: 'archive',
                          child: Text(
                            'Archive',
                            style: text.body.copyWith(color: colors.alert),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                SizedBox(height: space.space4),
                if (habit.pausedFrom != null || habit.pausedUntil != null) ...[
                  Text(
                    _pauseNote(habit),
                    style: text.caption.copyWith(color: colors.muted),
                  ),
                  SizedBox(height: space.space3),
                ],

                // Stats row
                statsAsync.when(
                  loading: () => const SizedBox.shrink(),
                  error: (e, _) => const SizedBox.shrink(),
                  data: (stats) {
                    if (stats == null) return const SizedBox.shrink();
                    return Row(
                      children: [
                        _Stat(
                          label: 'Current',
                          value: '${stats.currentStreak}',
                        ),
                        _Stat(label: 'Best', value: '${stats.bestStreak}'),
                        _Stat(
                          label: 'Strength',
                          value: stats.strength == null
                              ? '-'
                              : '${stats.strength}',
                          number: stats.strength,
                          color: colors.habit,
                        ),
                        _Stat(
                          label: '7 days',
                          value: _percent(stats.completion7d),
                        ),
                        _Stat(
                          label: '30 days',
                          value: _percent(stats.completion30d),
                        ),
                      ],
                    );
                  },
                ),
                SizedBox(height: space.space6),

                // Heatmap
                Text(
                  'Last 12 weeks',
                  style: text.label.copyWith(color: colors.muted),
                ),
                SizedBox(height: space.space3),
                heatmapAsync.when(
                  loading: () => Center(
                    child: Padding(
                      padding: EdgeInsets.all(space.space4),
                      child: const CircularProgressIndicator(),
                    ),
                  ),
                  error: (e, _) => Text('$e'),
                  data: (cells) => logsAsync.when(
                    loading: () => const SizedBox.shrink(),
                    error: (e, _) => const SizedBox.shrink(),
                    data: (logs) {
                      final logByDay = {for (final l in logs) l.day: l};
                      final todayDay = KathmanduDay.dayKey(
                        ref.watch(clockProvider)(),
                      );
                      // Fade only: the grid is the screen's body, not a row.
                      return AppearOnMount(
                        slidePixels: 0,
                        child: _HeatmapGrid(
                          habit: habit,
                          cells: cells,
                          logByDay: logByDay,
                          todayDay: todayDay,
                        ),
                      );
                    },
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  static String _percent(double? fraction) {
    if (fraction == null) return '-';
    return '${(fraction * 100).round()}%';
  }

  static String _pauseNote(Habit habit) {
    final from = habit.pausedFrom;
    final until = habit.pausedUntil;
    if (from != null && until != null) return 'Paused $from – $until';
    if (from != null) return 'Paused from $from';
    return until == null ? 'Paused' : 'Paused until $until';
  }

  Future<void> _confirmArchive(
    BuildContext context,
    WidgetRef ref,
    Habit habit,
  ) async {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: colors.surface,
        title: Text(
          'Archive habit?',
          style: text.rowTitle.copyWith(color: colors.ink),
        ),
        content: Text(
          '"${habit.name}" leaves Today but keeps its history.',
          style: text.body.copyWith(color: colors.muted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(
              'Cancel',
              style: text.body.copyWith(color: colors.muted),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(
              'Archive',
              style: text.label.copyWith(color: colors.alert),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await ref.read(habitRepositoryProvider).archiveHabit(habit.id);
      if (context.mounted) context.pop();
    }
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.label,
    required this.value,
    this.number,
    this.color,
  });

  final String label;
  final String value;

  /// When set, the value counts to this number instead of jumping.
  final int? number;

  /// Overrides the value colour (strength is lilac, `colors.habit`).
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final style = text.blockNumber.copyWith(color: color ?? colors.ink);
    final count = number;

    return Expanded(
      child: Column(
        children: [
          // Five stats share the row: scale a wide value ("100%") down
          // rather than overflow on a narrow phone.
          FittedBox(
            fit: BoxFit.scaleDown,
            child: count == null
                ? Text(value, style: style)
                : AnimatedNumber(
                    value: count,
                    format: (v) => '${v.round()}',
                    style: style,
                  ),
          ),
          Text(label, style: text.caption.copyWith(color: colors.muted)),
        ],
      ),
    );
  }
}

class _HeatmapGrid extends StatelessWidget {
  const _HeatmapGrid({
    required this.habit,
    required this.cells,
    required this.logByDay,
    required this.todayDay,
  });

  final Habit habit;
  final List<HeatmapCell> cells;
  final Map<String, HabitLog> logByDay;

  /// Today's 'YYYY-MM-DD' key from the injected clock.
  final String todayDay;

  static const int _weeks = 12;

  Color _cellColor(OrbitColors colors, int? intensity) {
    return switch (intensity) {
      3 => colors.habit,
      2 => colors.habitMid,
      1 => colors.habitLow,
      0 => colors.hairline,
      _ => colors.surface,
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final effectiveToday = todayDay;

    // Chunk cells into weeks of 7 (last chunk may be partial).
    final weeks = <List<HeatmapCell?>>[];
    for (var i = 0; i < cells.length; i += 7) {
      final chunk = cells.sublist(
        i,
        i + 7 < cells.length ? i + 7 : cells.length,
      );
      weeks.add(List<HeatmapCell?>.from(chunk));
    }
    // Pad last week to 7 with nulls for grid alignment.
    if (weeks.isNotEmpty && weeks.last.length < 7) {
      weeks.last.addAll(List.filled(7 - weeks.last.length, null));
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final gap = space.space1;
        final cellSize = (constraints.maxWidth - gap * (_weeks - 1)) / _weeks;
        return Column(
          children: [
            for (var weekday = 0; weekday < 7; weekday++)
              Padding(
                padding: EdgeInsets.only(bottom: gap),
                child: Row(
                  children: [
                    for (var w = 0; w < _weeks; w++)
                      Padding(
                        padding: EdgeInsets.only(
                          right: w == _weeks - 1 ? 0 : gap,
                        ),
                        child: _cell(
                          context,
                          colors,
                          space,
                          radius,
                          cellSize,
                          weeks,
                          w,
                          weekday,
                          effectiveToday,
                        ),
                      ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _cell(
    BuildContext context,
    OrbitColors colors,
    OrbitSpace space,
    OrbitRadius radius,
    double size,
    List<List<HeatmapCell?>> weeks,
    int w,
    int weekday,
    String effectiveToday,
  ) {
    HeatmapCell? cell;
    if (w < weeks.length && weekday < weeks[w].length) {
      cell = weeks[w][weekday];
    }
    final day = cell?.day;
    final intensity = cell?.intensity;
    final isFuture = day != null && day.compareTo(effectiveToday) > 0;
    final tappable = day != null && !isFuture;

    return GestureDetector(
      key: ValueKey('heat-${cell?.day}'),
      onTap: tappable
          ? () => HabitLogSheet.show(
              context,
              habit: habit,
              day: day,
              existingLog: logByDay[day],
            )
          : null,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: isFuture ? colors.ground : _cellColor(colors, intensity),
          borderRadius: BorderRadius.circular(radius.radiusSm / 2),
        ),
      ),
    );
  }
}
