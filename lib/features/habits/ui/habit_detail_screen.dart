import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/db/app_database.dart';
import '../../../core/prefs/prefs_providers.dart';
import '../../../core/theme/orbit_colors.dart';
import '../../../core/theme/orbit_space.dart';
import '../../../core/theme/orbit_text.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/day_key.dart';
import '../../../core/time/kathmandu_day.dart';
import '../../../core/time/week_start.dart';
import '../../../core/widgets/orbit_glyph.dart';
import '../../notes/providers/notes_providers.dart';
import '../data/habit_repository.dart';
import '../engine/habit_engine.dart';
import '../providers/habit_providers.dart';
import '../providers/habit_steps_providers.dart';
import 'habit_form_screen.dart';
import 'habit_log_sheet.dart';
import 'habit_pause_sheet.dart';
import 'steps_sheet.dart';

/// Habit detail: streak/strength tiles, a month calendar with tap-to-mark
/// days, Pause/Archive actions and the latest notes on this habit (redesign
/// spec section 3, section 6).
class HabitDetailScreen extends ConsumerStatefulWidget {
  const HabitDetailScreen({required this.habitId, super.key});

  final int habitId;

  @override
  ConsumerState<HabitDetailScreen> createState() => _HabitDetailScreenState();
}

class _HabitDetailScreenState extends ConsumerState<HabitDetailScreen> {
  static const _monthNames = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  static const _monthShort = [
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

  /// Single-letter column headers, indexed by `DateTime.weekday - 1`.
  static const _weekdayInitials = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  /// First of the month currently shown in the calendar.
  late DateTime _month;

  /// Tapped calendar day ('YYYY-MM-DD') — drives the selection strip.
  String? _selectedDay;

  @override
  void initState() {
    super.initState();
    // The injected clock, never DateTime.now() (AGENTS.md data rules).
    final today = KathmanduDay.fromDayKey(
      KathmanduDay.dayKey(ref.read(clockProvider)()),
    );
    _month = DateTime(today?.year ?? 1970, today?.month ?? 1);
  }

  static String _dayLabel(String dayKey) {
    final d = KathmanduDay.fromDayKey(dayKey);
    if (d == null) return dayKey;
    return '${d.day} ${_HabitDetailScreenState._monthShort[d.month - 1]}';
  }

  void _shiftMonth(int delta) {
    setState(() {
      _month = DateTime(_month.year, _month.month + delta);
      _selectedDay = null;
    });
  }

  HabitInfo _infoOf(Habit habit, {required bool hasSteps}) => HabitInfo(
    id: habit.id,
    kind: habit.kind,
    target: habit.target,
    scheduleMask: habit.scheduleMask,
    createdAtMs: habit.createdAt,
    archivedAtMs: habit.archivedAt,
    hasSteps: hasSteps,
    pausedFrom: habit.pausedFrom,
    pausedUntil: habit.pausedUntil,
  );

  /// The "open past days" rule (QUESTIONS #14): not future, not paused,
  /// scheduled, on/after the habit's start day.
  bool _editableDay(
    HabitInfo info,
    Map<String, int> logsByDay,
    String? startDay,
    String day,
    String today,
  ) {
    if (day.compareTo(today) > 0) return false;
    if (startDay != null && day.compareTo(startDay) < 0) return false;
    return isScheduledDay(info, day);
  }

  bool _doneOn(HabitInfo info, HabitLog? log, String day, String today) {
    if (log == null) return false;
    return day.compareTo(today) <= 0 && habitDayDone(info, log.value);
  }

  /// "Mark done" on a missed day: check habits write a 1 directly; count and
  /// duration open the log sheet; steps habits open their checklist (both
  /// keep `habit_logs` and the step rows in sync, DECISIONS #33).
  Future<void> _markDone(
    Habit habit,
    String day,
    HabitLog? existingLog,
    bool hasSteps,
  ) async {
    if (habit.kind == 'check') {
      await ref
          .read(habitRepositoryProvider)
          .upsertHabitLog(habitId: habit.id, day: day, value: 1);
      return;
    }
    if (hasSteps) {
      await StepsSheet.show(context, habit: habit, day: day);
    } else {
      await HabitLogSheet.show(
        context,
        habit: habit,
        day: day,
        existingLog: existingLog,
      );
    }
  }

  Future<void> _undo(Habit habit, HabitLog log) async {
    await ref.read(habitRepositoryProvider).deleteHabitLog(log.id);
  }

  Future<void> _openEdit(Habit habit) =>
      HabitFormSheet.show(context, habit: habit);

  Future<void> _openPause(Habit habit) async {
    final today = ref.read(dayKeyProvider);
    await HabitPauseSheet.show(context, habit: habit, today: today);
  }

  Future<void> _confirmArchive(Habit habit) async {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: colors.surface,
        title: Text('Archive habit?', style: text.rowTitle),
        content: Text(
          '"${habit.name}" leaves Today but keeps its history.',
          style: text.body.copyWith(color: colors.muted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text('Cancel', style: text.body),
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
    if (confirmed == true && mounted) {
      await ref.read(habitRepositoryProvider).archiveHabit(habit.id);
      if (mounted) context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;

    final habitAsync = ref.watch(allHabitsProvider);
    final statsAsync = ref.watch(habitStatsProvider(widget.habitId));
    final logsAsync = ref.watch(habitLogsProvider(widget.habitId));
    final stepsAsync = ref.watch(habitStepsProvider(widget.habitId));
    final today = ref.watch(dayKeyProvider);
    final firstWeekday = ref.watch(weekStartWeekdayProvider);

    return Scaffold(
      backgroundColor: colors.ground,
      body: SafeArea(
        child: habitAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('$e')),
          data: (habits) {
            Habit? found;
            for (final h in habits) {
              if (h.id == widget.habitId) found = h;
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
            final hasSteps =
                (stepsAsync.value ?? const <HabitStep>[]).isNotEmpty;
            return ListView(
              padding: EdgeInsets.fromLTRB(
                space.space4,
                space.space5,
                space.space4,
                space.space6,
              ),
              children: [
                _buildHeader(context, habit, colors, text, space),
                SizedBox(height: space.space4),
                _buildIdentity(context, habit, colors, text, space),
                SizedBox(height: space.space4),
                statsAsync.when(
                  loading: () => const SizedBox.shrink(),
                  error: (e, _) => const SizedBox.shrink(),
                  data: (stats) {
                    if (stats == null) return const SizedBox.shrink();
                    return _StatTiles(stats: stats);
                  },
                ),
                SizedBox(height: space.space3),
                _buildCalendar(
                  context,
                  habit,
                  logsAsync.value ?? const <HabitLog>[],
                  hasSteps,
                  today,
                  firstWeekday,
                  colors,
                  text,
                  space,
                ),
                SizedBox(height: space.space4),
                _buildActions(context, habit, colors, text, space),
                SizedBox(height: space.space4),
                _buildNotes(context, colors, text, space),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context,
    Habit habit,
    OrbitColors colors,
    OrbitText text,
    OrbitSpace space,
  ) {
    return Row(
      children: [
        _HeaderButton(
          key: const Key('habit-detail-back'),
          icon: LucideIcons.chevronLeft,
          tooltip: 'Back',
          onTap: () => context.pop(),
        ),
        SizedBox(width: space.space1),
        Expanded(
          child: Text(
            habit.name,
            style: text.pageTitle.copyWith(color: colors.ink),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        _HeaderButton(
          key: const Key('habit-detail-edit'),
          icon: LucideIcons.pencil,
          tooltip: 'Edit habit',
          onTap: () => _openEdit(habit),
        ),
      ],
    );
  }

  Widget _buildIdentity(
    BuildContext context,
    Habit habit,
    OrbitColors colors,
    OrbitText text,
    OrbitSpace space,
  ) {
    final radius = context.orbitRadius;
    final logs =
        ref.watch(habitLogsProvider(widget.habitId)).value ??
        const <HabitLog>[];
    final steps =
        ref.watch(habitStepsProvider(widget.habitId)).value ??
        const <HabitStep>[];
    final info = _infoOf(habit, hasSteps: steps.isNotEmpty);
    final logsByDay = {for (final l in logs) l.day: l.value};
    final startDay = habitStartDay(info, logsByDay);
    final since = startDay == null ? null : _dayLabel(startDay);
    final schedule = switch (habit.scheduleMask) {
      127 => 'Daily',
      31 => 'Weekdays',
      _ => 'Custom',
    };

    return Row(
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: ShapeDecoration(
            color: colors.surface2,
            shape: orbitShape(radius.card),
          ),
          child: Center(
            child: OrbitGlyph(
              icon: habit.icon,
              fallback: LucideIcons.repeat,
              size: 24,
              color: colors.ink,
            ),
          ),
        ),
        SizedBox(width: space.space3),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                since == null ? schedule : '$schedule · since $since',
                style: text.label.copyWith(color: colors.text2),
              ),
              SizedBox(height: space.space1),
              Text(
                habit.focusMinutes == null
                    ? 'Done by Focus: off'
                    : 'Done by Focus after ${habit.focusMinutes} min',
                style: text.label.copyWith(color: colors.ink),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCalendar(
    BuildContext context,
    Habit habit,
    List<HabitLog> logs,
    bool hasSteps,
    String today,
    int firstWeekday,
    OrbitColors colors,
    OrbitText text,
    OrbitSpace space,
  ) {
    final radius = context.orbitRadius;
    final info = _infoOf(habit, hasSteps: hasSteps);
    final logsByDay = {for (final l in logs) l.day: l.value};
    final logByDay = {for (final l in logs) l.day: l};
    final startDay = habitStartDay(info, logsByDay);

    final year = _month.year;
    final month = _month.month;
    final daysInMonth = DateTime(year, month + 1, 0).day;
    // Blank cells before the 1st so columns start on the Week starts day.
    final leading =
        (DateTime(year, month, 1).weekday - firstWeekday) % 7;

    // Whole week-start-aligned weeks; out-of-month cells stay blank.
    final cells = <String?>[];
    for (var i = 0; i < leading; i++) {
      cells.add(null);
    }
    for (var d = 1; d <= daysInMonth; d++) {
      cells.add(
        '$year-${month.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}',
      );
    }
    // Whole week-start-aligned weeks: up to 6 rows for a 31-day month.
    while (cells.length % 7 != 0) {
      cells.add(null);
    }

    final selected = _selectedDay;
    final selectedLog = selected == null ? null : logByDay[selected];
    final selectedDone =
        selected != null && _doneOn(info, selectedLog, selected, today);

    return Container(
      padding: EdgeInsets.all(space.space4),
      decoration: ShapeDecoration(
        color: colors.surface,
        shape: orbitShape(radius.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _monthNames[month - 1],
                  style: text.cardTitle.copyWith(color: colors.ink),
                ),
              ),
              _MonthNavButton(
                key: const Key('cal-prev'),
                icon: LucideIcons.chevronLeft,
                tooltip: 'Previous month',
                onTap: () => _shiftMonth(-1),
              ),
              _MonthNavButton(
                key: const Key('cal-next'),
                icon: LucideIcons.chevronRight,
                tooltip: 'Next month',
                onTap: () => _shiftMonth(1),
              ),
            ],
          ),
          SizedBox(height: space.space2),
          Row(
            children: [
              for (final weekday in weekWeekdays(firstWeekday))
                Expanded(
                  child: Center(
                    child: Text(
                      _weekdayInitials[weekday - 1],
                      style: text.small.copyWith(color: colors.text3),
                    ),
                  ),
                ),
            ],
          ),
          SizedBox(height: space.space2),
          GridView.count(
            crossAxisCount: 7,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: space.space1,
            crossAxisSpacing: space.space1,
            childAspectRatio: 1,
            children: [
              for (final day in cells)
                day == null
                    ? const SizedBox.shrink()
                    : _DayCell(
                        key: ValueKey('cal-$day'),
                        day: day,
                        state: _dayState(info, logsByDay, startDay, day, today),
                        isToday: day == today,
                        isSelected: day == selected,
                        onTap:
                            _editableDay(info, logsByDay, startDay, day, today)
                            ? () => setState(() => _selectedDay = day)
                            : null,
                      ),
            ],
          ),
          if (selected != null &&
              _editableDay(info, logsByDay, startDay, selected, today)) ...[
            SizedBox(height: space.space2),
            _SelectionStrip(
              label:
                  '${_dayLabel(selected)} · ${selectedDone ? 'Done' : 'Missed'}',
              actionLabel: selectedDone ? 'Undo' : 'Mark done',
              // Steps habits always go through the checklist so the step
              // rows and habit_logs stay in sync.
              onAction: hasSteps
                  ? () => StepsSheet.show(context, habit: habit, day: selected)
                  : selectedDone
                  ? (selectedLog == null
                        ? null
                        : () => _undo(habit, selectedLog))
                  : () => _markDone(habit, selected, selectedLog, false),
            ),
          ],
        ],
      ),
    );
  }

  /// done / missed / upcoming for one calendar day.
  _DayVisual _dayState(
    HabitInfo info,
    Map<String, int> logsByDay,
    String? startDay,
    String day,
    String today,
  ) {
    if (day.compareTo(today) > 0) return _DayVisual.upcoming;
    if (startDay != null && day.compareTo(startDay) < 0) {
      return _DayVisual.upcoming;
    }
    if (!isScheduledDay(info, day)) return _DayVisual.upcoming;
    final value = logsByDay[day];
    if (value != null && habitDayDone(info, value)) return _DayVisual.done;
    return _DayVisual.missed;
  }

  Widget _buildActions(
    BuildContext context,
    Habit habit,
    OrbitColors colors,
    OrbitText text,
    OrbitSpace space,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (habit.pausedFrom != null || habit.pausedUntil != null) ...[
          Text(
            _pauseNote(habit),
            style: text.caption.copyWith(color: colors.text2),
          ),
          SizedBox(height: space.space3),
        ],
        Row(
          children: [
            Expanded(
              child: _ActionButton(
                key: const Key('habit-detail-pause'),
                label: 'Pause habit…',
                color: colors.ink,
                onTap: () => _openPause(habit),
              ),
            ),
            SizedBox(width: space.space2),
            Expanded(
              child: _ActionButton(
                key: const Key('habit-detail-archive'),
                label: 'Archive',
                color: colors.alert,
                onTap: () => _confirmArchive(habit),
              ),
            ),
          ],
        ),
      ],
    );
  }

  static String _pauseNote(Habit habit) {
    final from = habit.pausedFrom;
    final until = habit.pausedUntil;
    if (from != null && until != null) return 'Paused $from – $until';
    if (from != null) return 'Paused from $from';
    return until == null ? 'Paused' : 'Paused until $until';
  }

  /// The latest three notes tagged to this habit, plus "See all" into the
  /// Notes screen scoped to it. Latest 3 only — the list lives in Notes.
  Widget _buildNotes(
    BuildContext context,
    OrbitColors colors,
    OrbitText text,
    OrbitSpace space,
  ) {
    final radius = context.orbitRadius;
    final notes = ref.watch(notesForHabitProvider(widget.habitId)).value ??
        const <Note>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Notes on this habit',
                style: text.section.copyWith(color: colors.ink),
              ),
            ),
            TextButton(
              key: const Key('habit-notes-see-all'),
              onPressed: () => context.push('/notes?habit=${widget.habitId}'),
              child: Text(
                'See all',
                style: text.label.copyWith(color: colors.text2),
              ),
            ),
          ],
        ),
        if (notes.isEmpty)
          Text(
            'No notes yet.',
            style: text.body.copyWith(color: colors.muted),
          )
        else
          for (final note in notes.take(3)) ...[
            Material(
              color: colors.surface,
              shape: orbitShape(radius.card),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: Key('habit-note-${note.id}'),
                onTap: () => context.push('/notes/${note.id}'),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: space.space4,
                    vertical: space.space3,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          note.title.trim().isEmpty
                              ? note.body
                              : note.title,
                          style: text.rowTitle.copyWith(color: colors.ink),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      SizedBox(width: space.space2),
                      Icon(
                        LucideIcons.stickyNote,
                        size: 16,
                        color: colors.text3,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            SizedBox(height: space.space2),
          ],
      ],
    );
  }
}

enum _DayVisual { done, missed, upcoming }

/// 2x2 stat tiles: current streak, best streak, last-30-days %, strength.
class _StatTiles extends StatelessWidget {
  const _StatTiles({required this.stats});

  final HabitStats stats;

  static String _percent(double? fraction) {
    if (fraction == null) return '-';
    return '${(fraction * 100).round()}%';
  }

  static String _days(int n) => '$n ${n == 1 ? 'day' : 'days'}';

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    Widget tile(String value, String label) {
      return Expanded(
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: space.space3,
            vertical: space.space3,
          ),
          decoration: ShapeDecoration(
            color: colors.surface,
            shape: orbitShape(radius.card),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: text.blockNumber.copyWith(color: colors.ink),
                ),
              ),
              Text(label, style: text.caption.copyWith(color: colors.text2)),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        Row(
          children: [
            tile(_days(stats.currentStreak), 'Current streak'),
            SizedBox(width: space.space2),
            tile(_days(stats.bestStreak), 'Best streak'),
          ],
        ),
        SizedBox(height: space.space2),
        Row(
          children: [
            tile(_percent(stats.completion30d), 'Last 30 days'),
            SizedBox(width: space.space2),
            tile(stats.strength?.toString() ?? '-', 'Strength'),
          ],
        ),
      ],
    );
  }
}

/// Transparent 44px header button (back / edit).
class _HeaderButton extends StatelessWidget {
  const _HeaderButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    super.key,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final radius = context.orbitRadius;
    return Semantics(
      button: true,
      label: tooltip,
      child: Material(
        color: Colors.transparent,
        shape: orbitShape(radius.iconTile),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(icon, size: 20, color: colors.ink),
          ),
        ),
      ),
    );
  }
}

/// 44px month-nav chevron.
class _MonthNavButton extends StatelessWidget {
  const _MonthNavButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    super.key,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final radius = context.orbitRadius;
    return Semantics(
      button: true,
      label: tooltip,
      child: Material(
        color: Colors.transparent,
        shape: orbitShape(radius.iconTile),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(icon, size: 20, color: colors.ink),
          ),
        ),
      ),
    );
  }
}

/// One calendar day cell: done = accent, missed = surface2, upcoming = dim.
class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.state,
    required this.isToday,
    required this.isSelected,
    required this.onTap,
    super.key,
  });

  final String day;
  final _DayVisual state;
  final bool isToday;
  final bool isSelected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final radius = context.orbitRadius;

    final (bg, fg) = switch (state) {
      _DayVisual.done => (colors.accent, colors.onAccent),
      _DayVisual.missed => (colors.surface2, colors.text2),
      _DayVisual.upcoming => (Colors.transparent, colors.disabled),
    };

    final dayNumber = int.tryParse(day.substring(8)) ?? 0;

    return Semantics(
      button: onTap != null,
      label:
          '${_HabitDetailScreenState._dayLabel(day)}: ${switch (state) {
            _DayVisual.done => 'Done',
            _DayVisual.missed => 'Missed',
            _DayVisual.upcoming => 'Upcoming',
          }}',
      child: Material(
        color: bg,
        shape: orbitShape(radius.chip),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              border: isSelected
                  ? Border.all(color: colors.text2, width: 2)
                  : isToday
                  ? Border.all(color: colors.ink, width: 1.5)
                  : null,
            ),
            child: Center(
              child: Text('$dayNumber', style: text.label.copyWith(color: fg)),
            ),
          ),
        ),
      ),
    );
  }
}

/// "10 Dec · Done" strip with the Mark done / Undo button.
class _SelectionStrip extends StatelessWidget {
  const _SelectionStrip({
    required this.label,
    required this.actionLabel,
    required this.onAction,
  });

  final String label;
  final String actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: space.space2,
        vertical: space.space2,
      ),
      decoration: ShapeDecoration(
        color: colors.surface2,
        shape: orbitShape(radius.chip),
      ),
      child: Row(
        children: [
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(left: space.space2),
              child: Text(
                label,
                style: text.labelS.copyWith(color: colors.ink),
              ),
            ),
          ),
          Material(
            color: colors.accent,
            shape: orbitShape(radius.segment),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onAction,
              child: SizedBox(
                height: 30,
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: space.space3),
                  child: Center(
                    child: Text(
                      actionLabel,
                      style: text.labelS.copyWith(color: colors.onAccent),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 48px surface action button (Pause habit… / Archive).
class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.label,
    required this.color,
    required this.onTap,
    super.key,
  });

  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final radius = context.orbitRadius;
    return Material(
      color: colors.surface,
      shape: orbitShape(radius.card),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 48,
          child: Center(
            child: Text(label, style: text.label.copyWith(color: color)),
          ),
        ),
      ),
    );
  }
}
