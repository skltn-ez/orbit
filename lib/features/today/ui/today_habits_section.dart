import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/db/app_database.dart';
import '../../../core/prefs/prefs_providers.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/time/day_key.dart';
import '../../../core/widgets/segmented_selector.dart';
import '../../habits/providers/habit_providers.dart';
import '../providers/today_habit_strip_providers.dart';
import 'today_habit_card.dart';

/// The habits part of Today: a "Habits" header with Manage, one
/// Week/Month/Year switch for all cards, the cards, and the collapsed
/// "Not scheduled today" and "Paused (n)" groups.
///
/// Tapping a dash in Week view opens the inline day row under that card; a
/// second tap on the same dash closes it. The view and the open row are
/// in memory only.
class TodayHabitsSection extends ConsumerStatefulWidget {
  const TodayHabitsSection({super.key});

  @override
  ConsumerState<TodayHabitsSection> createState() => _TodayHabitsSectionState();
}

class _TodayHabitsSectionState extends ConsumerState<TodayHabitsSection> {
  bool _showUnscheduled = false;
  bool _showPaused = false;

  /// The habit and dash whose inline day row is open, if any.
  int? _openHabitId;
  int? _openIndex;

  static const List<OrbitSegment> _segments = [
    OrbitSegment(label: 'Week'),
    OrbitSegment(label: 'Month'),
    OrbitSegment(label: 'Year'),
  ];

  void _closeDay() {
    setState(() {
      _openHabitId = null;
      _openIndex = null;
    });
  }

  void _onDashTap(int habitId, int index, HabitStripRow row) {
    if (!row.days[index].editable) return;
    setState(() {
      final alreadyOpen = _openHabitId == habitId && _openIndex == index;
      _openHabitId = alreadyOpen ? null : habitId;
      _openIndex = alreadyOpen ? null : index;
    });
  }

  void _onViewSelected(int index) {
    ref.read(habitStripViewProvider.notifier).state =
        HabitStripView.values[index];
    // Dash positions change with the view, so an open day row would point
    // at the wrong day.
    _closeDay();
  }

  Widget _card({
    required Habit habit,
    required TodayHabitBoard board,
    required Map<int, HabitStripRow> rows,
    required String today,
    bool paused = false,
  }) {
    final space = context.orbitSpace;
    final row = rows[habit.id];
    final isOpen =
        row != null &&
        row.view == HabitStripView.week &&
        _openHabitId == habit.id &&
        _openIndex != null;

    return Padding(
      padding: EdgeInsets.only(bottom: space.space3),
      child: TodayHabitCard(
        habit: habit,
        day: today,
        row: row,
        log: board.logsByHabit[habit.id],
        paused: paused,
        openDay: isOpen ? row.days[_openIndex!] : null,
        onDashTap: row == null
            ? null
            : (index) => _onDashTap(habit.id, index, row),
        onCloseDay: isOpen ? _closeDay : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final today = ref.watch(dayKeyProvider);
    final prefs = ref.watch(prefsProvider).value;
    final viewSwitcherOn = prefs?.viewSwitcher ?? true;
    final showPaused = prefs?.showPaused ?? true;
    final onlyToday = prefs?.onlyToday ?? false;
    final view = ref.watch(habitStripViewProvider);
    // With the switcher hidden the strip stays on Week: a stored Month/Year
    // choice is reset the moment the flag goes off.
    ref.listen(prefsProvider, (_, next) {
      final p = next.value;
      if (p != null &&
          !p.viewSwitcher &&
          ref.read(habitStripViewProvider) != HabitStripView.week) {
        ref.read(habitStripViewProvider.notifier).state =
            HabitStripView.week;
      }
    });
    final rows = ref.watch(habitStripDataProvider).value?.rows ?? const {};
    final boardAsync = ref.watch(todayHabitBoardProvider);
    // Archived habits keep the section (and its Manage button) reachable
    // even when no active habit is left — same rule the old Today had.
    final hasArchived =
        ref.watch(allHabitsProvider).value?.any((h) => h.archivedAt != null) ??
        false;

    return boardAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (e, _) => Text('$e'),
      data: (board) {
        final unscheduled = onlyToday
            ? const <Habit>[]
            : board.unscheduled;
        final paused = showPaused ? board.paused : const <Habit>[];
        final hasCards =
            board.scheduled.isNotEmpty ||
            unscheduled.isNotEmpty ||
            paused.isNotEmpty;
        if (!hasCards && !hasArchived) {
          return const SizedBox.shrink();
        }

        Widget card(Habit habit, {bool paused = false}) => _card(
          habit: habit,
          board: board,
          rows: rows,
          today: today,
          paused: paused,
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ---- header ----
            // Top margin 14 from the previous section: the screen's 10 px
            // gap plus this 4 px.
            Padding(
              padding: EdgeInsets.only(top: space.space1, bottom: space.space2),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Habits',
                      style: text.section.copyWith(color: colors.ink),
                    ),
                  ),
                  TextButton(
                    key: const Key('habit-strip-manage'),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(64, TodayHabitCard.tickSize),
                    ),
                    onPressed: () => context.push('/habits/manage'),
                    child: Text(
                      'Manage',
                      style: text.label.copyWith(color: colors.done),
                    ),
                  ),
                ],
              ),
            ),

            // ---- one view switch for every card ----
            if (hasCards && viewSwitcherOn) ...[
              SegmentedSelector(
                segments: _segments,
                selectedIndex: view.index,
                accentColor: colors.accent,
                onSelected: _onViewSelected,
              ),
              SizedBox(height: space.space3),
            ],

            // ---- cards ----
            for (final habit in board.scheduled) card(habit),

            if (unscheduled.isNotEmpty) ...[
              _GroupToggle(
                label: 'Not scheduled today (${unscheduled.length})',
                expanded: _showUnscheduled,
                onTap: () =>
                    setState(() => _showUnscheduled = !_showUnscheduled),
              ),
              if (_showUnscheduled)
                for (final habit in unscheduled) card(habit),
            ],

            if (paused.isNotEmpty) ...[
              _GroupToggle(
                label: 'Paused (${paused.length})',
                expanded: _showPaused,
                onTap: () => setState(() => _showPaused = !_showPaused),
              ),
              if (_showPaused)
                for (final habit in paused) card(habit, paused: true),
            ],
          ],
        );
      },
    );
  }
}

/// A collapsed-group header: chevron and muted caption, as on the old Today
/// screen.
class _GroupToggle extends StatelessWidget {
  const _GroupToggle({
    required this.label,
    required this.expanded,
    required this.onTap,
  });

  final String label;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(radius.iconTile),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: space.space2),
        child: Row(
          children: [
            Icon(
              expanded ? LucideIcons.chevronDown : LucideIcons.chevronRight,
              size: 18,
              color: colors.muted,
            ),
            SizedBox(width: space.space2),
            Text(label, style: text.caption.copyWith(color: colors.muted)),
          ],
        ),
      ),
    );
  }
}
