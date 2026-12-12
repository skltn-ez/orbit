import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/db/app_database.dart';
import '../../../core/prefs/prefs_providers.dart';
import '../../../core/time/day_key.dart';
import '../../../core/time/kathmandu_day.dart';
import '../../../core/time/week_start.dart';
import '../../../core/theme/orbit_colors.dart';
import '../../../core/theme/orbit_sizes.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/animated_progress_bar.dart';
import '../../../core/widgets/orbit_card.dart';
import '../../../core/widgets/orbit_header_button.dart';
import '../../../core/widgets/segmented_selector.dart';
import '../../habits/engine/habit_engine.dart' show addDays;
import '../../habits/providers/habit_providers.dart';
import '../domain/focus_info.dart';
import '../domain/focus_stats.dart';
import '../providers/focus_providers.dart';

/// Focus stats (`/focus/stats`): the six tiles, the focus streak, the
/// Week/Month/Year bar chart, minutes by habit and the 90-day heatmap —
/// all from [focusStatsProvider] (docs/redesign spec section 7,
/// values/focus.md "Focus stats").
class FocusStatsScreen extends ConsumerStatefulWidget {
  const FocusStatsScreen({super.key});

  @override
  ConsumerState<FocusStatsScreen> createState() => _FocusStatsScreenState();
}

class _FocusStatsScreenState extends ConsumerState<FocusStatsScreen> {
  /// 0 = Week, 1 = Month, 2 = Year.
  int _range = 0;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final sessionsAsync = ref.watch(focusSessionsProvider);
    final snapshot = ref.watch(focusStatsProvider);

    return Scaffold(
      backgroundColor: colors.ground,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Header(),
            Expanded(
              child: sessionsAsync.when(
                loading: () =>
                    const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text('$e')),
                data: (sessions) {
                  final hasSessions = sessions.any((s) => s.endedAt != null);
                  if (!hasSessions) return const _EmptyState();
                  if (snapshot == null) {
                    return const Center(
                      child: CircularProgressIndicator(),
                    );
                  }
                  return _StatsList(
                    snapshot: snapshot,
                    range: _range,
                    onRange: (i) => setState(() => _range = i),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Back chevron, "Focus stats" title and the history button (opens the
/// Focus session screen — the mockup's history target).
class _Header extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final text = context.orbitText;
    final space = context.orbitSpace;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        space.space4,
        space.space4,
        space.space4,
        0,
      ),
      child: Row(
        children: [
          OrbitHeaderButton(
            key: const Key('focus-stats-back'),
            icon: LucideIcons.chevronLeft,
            label: 'Back',
            onTap: () => context.pop(),
          ),
          SizedBox(width: space.space1),
          Expanded(
            child: Text(
              'Focus stats',
              style: text.pageTitle.copyWith(color: context.orbitColors.ink),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          OrbitHeaderButton(
            key: const Key('focus-stats-history'),
            icon: LucideIcons.history,
            label: 'History',
            onTap: () => context.push('/focus'),
          ),
        ],
      ),
    );
  }
}

/// The whole stats column: tiles, streak, chart card, by-habit, heatmap.
class _StatsList extends ConsumerWidget {
  const _StatsList({
    required this.snapshot,
    required this.range,
    required this.onRange,
  });

  final FocusStatsSnapshot snapshot;
  final int range;
  final ValueChanged<int> onRange;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final space = context.orbitSpace;
    final totals = snapshot.totals;

    return ListView(
      padding: EdgeInsets.fromLTRB(
        space.space4,
        space.space4,
        space.space4,
        space.space6,
      ),
      children: [
        // ---- six tiles, 2 columns x 3 rows ----
        _TileGrid(
          tiles: [
            (formatFocusMinutes(totals.todayMinutes), 'Today'),
            (formatFocusMinutes(totals.weekMinutes), 'This week'),
            (formatFocusMinutes(totals.monthMinutes), 'This month'),
            (formatFocusMinutes(totals.totalMinutes), 'Total'),
            ('${totals.sessionsThisWeek}', 'Sessions this week'),
            (
              formatFocusMinutes(totals.averageSessionMinutes.round()),
              'Average session',
            ),
          ],
        ),
        SizedBox(height: space.space3),

        // ---- focus streak ----
        _StreakRow(days: totals.streakDays),
        SizedBox(height: space.space3),

        // ---- Week / Month / Year bars ----
        _FocusTimeCard(snapshot: snapshot, range: range, onRange: onRange),
        SizedBox(height: space.space3),

        // ---- by habit ----
        _ByHabitCard(minutesByHabit: snapshot.minutesByHabit),
        SizedBox(height: space.space3),

        // ---- 90-day heatmap ----
        const _ActivityCard(),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;

    return Center(
      child: Padding(
        padding: EdgeInsets.all(space.space6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.timer, size: 28, color: colors.text3),
            SizedBox(height: space.space3),
            Text(
              'No focus sessions yet',
              style: text.cardTitle.copyWith(color: colors.ink),
            ),
            SizedBox(height: space.space1),
            Text(
              'Start a focus session to fill this page.',
              style: text.caption.copyWith(color: colors.text2),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

/// The 2x3 tile grid (value over label, surface cards).
class _TileGrid extends StatelessWidget {
  const _TileGrid({required this.tiles});

  /// (value, label) pairs in reading order.
  final List<(String, String)> tiles;

  @override
  Widget build(BuildContext context) {
    final space = context.orbitSpace;

    return Column(
      children: [
        for (var row = 0; row < tiles.length ~/ 2; row++) ...[
          if (row > 0) SizedBox(height: space.space2),
          Row(
            children: [
              for (var col = 0; col < 2; col++) ...[
                if (col > 0) SizedBox(width: space.space2),
                Expanded(child: _StatTile(tile: tiles[row * 2 + col])),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.tile});

  final (String, String) tile;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Container(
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
              tile.$1,
              style: text.blockNumber.copyWith(color: colors.ink),
            ),
          ),
          SizedBox(height: space.space1),
          Text(tile.$2, style: text.caption.copyWith(color: colors.text2)),
        ],
      ),
    );
  }
}

/// Flame tile + "Focus streak" + the day count.
class _StreakRow extends StatelessWidget {
  const _StreakRow({required this.days});

  final int days;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: space.space4,
        vertical: space.space3,
      ),
      decoration: ShapeDecoration(
        color: colors.surface,
        shape: orbitShape(radius.card),
      ),
      child: Row(
        children: [
          Container(
            width: OrbitSizes.controlCompact,
            height: OrbitSizes.controlCompact,
            decoration: ShapeDecoration(
              color: colors.surface2,
              shape: orbitShape(radius.iconTile),
            ),
            child: Icon(
              LucideIcons.flame,
              size: OrbitSizes.iconMedium,
              color: colors.done,
            ),
          ),
          SizedBox(width: space.space3),
          Expanded(
            child: Text(
              'Focus streak',
              style: text.bodyStrong.copyWith(color: colors.ink),
            ),
          ),
          Text(
            '$days ${days == 1 ? 'day' : 'days'}',
            style: text.blockNumber.copyWith(color: colors.ink),
          ),
        ],
      ),
    );
  }
}

/// "Focus time" card: Week/Month/Year segmented switch, the period total,
/// its delta line, the bar chart and the bar labels.
class _FocusTimeCard extends ConsumerWidget {
  const _FocusTimeCard({
    required this.snapshot,
    required this.range,
    required this.onRange,
  });

  final FocusStatsSnapshot snapshot;
  final int range;
  final ValueChanged<int> onRange;

  static const _chartHeight = 130.0;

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

  static const _yearLetters = [
    'J',
    'F',
    'M',
    'A',
    'M',
    'J',
    'J',
    'A',
    'S',
    'O',
    'N',
    'D',
  ];

  static const _weekdayLetters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  List<FocusBar> get _bars => switch (range) {
    1 => snapshot.monthBars,
    2 => snapshot.yearBars,
    _ => snapshot.weekBars,
  };

  int get _total => switch (range) {
    1 => snapshot.totals.monthMinutes,
    2 => snapshot.totals.totalMinutes,
    _ => snapshot.totals.weekMinutes,
  };

  /// Delta line for Week/Month: signed percent vs the previous period,
  /// or an honest "no focus" note when there is nothing to compare.
  static String? _periodDelta(
    int current,
    int previous, {
    required String label,
  }) {
    if (previous <= 0) {
      if (current <= 0) return null;
      return label == 'last week'
          ? 'No focus last week'
          : 'No focus in $label';
    }
    final pct = ((current - previous) / previous * 100).round();
    if (pct == 0) return 'No change vs $label';
    return '${pct > 0 ? '+' : ''}$pct% vs $label';
  }

  String? _sinceLabel(String? firstMonth) {
    if (firstMonth == null) return null;
    final month = int.tryParse(firstMonth.substring(5, 7));
    if (month == null || month < 1 || month > 12) return null;
    return 'Since you started in ${_monthShort[month - 1]}';
  }

  int _monthIndex(String? monthKey) {
    if (monthKey == null) return 1;
    return int.tryParse(monthKey.substring(5, 7)) ?? 1;
  }

  String _barLabel(FocusBar bar) => switch (range) {
    1 => bar.key, // 'W1'..'Wn'
    2 => _yearLetters[_monthIndex(bar.key) - 1],
    _ => _weekdayLetters[
        (KathmanduDay.fromDayKey(bar.key)?.weekday ?? 1) - 1
      ],
  };

  String? _delta(String today) {
    return switch (range) {
      1 => _periodDelta(
        _total,
        snapshot.previousMonthMinutes,
        label: _previousMonthName(today),
      ),
      2 => _sinceLabel(snapshot.firstSessionMonth),
      _ => _periodDelta(
        _total,
        snapshot.previousWeekMinutes,
        label: 'last week',
      ),
    };
  }

  /// Full name of the calendar month before [today]'s.
  static String _previousMonthName(String today) {
    final year = int.parse(today.substring(0, 4));
    final month = int.parse(today.substring(5, 7));
    final prev = DateTime(year, month - 1);
    return _monthNames[prev.month - 1];
  }

  double _barFraction(int minutes, int maxMinutes) {
    if (maxMinutes <= 0) return 0.04;
    final pct = minutes == 0
        ? 4
        : ((minutes / maxMinutes) * 100).round().clamp(4, 100);
    return pct / 100;
  }

  Color _barColor(OrbitColors colors, FocusBar bar) {
    if (bar.isCurrent) return colors.ink;
    return bar.minutes == 0 ? colors.surface2 : colors.text3;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;

    final bars = _bars;
    final maxMinutes = bars.fold<int>(
      0,
      (m, b) => b.minutes > m ? b.minutes : m,
    );
    final delta = _delta(ref.watch(dayKeyProvider));

    return OrbitCard(
      padding: EdgeInsets.all(space.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Focus time', style: text.cardTitle.copyWith(color: colors.ink)),
          SizedBox(height: space.space3),
          SegmentedSelector(
            segments: const [
              OrbitSegment(label: 'Week'),
              OrbitSegment(label: 'Month'),
              OrbitSegment(label: 'Year'),
            ],
            selectedIndex: range,
            accentColor: colors.accent,
            onSelected: onRange,
          ),
          SizedBox(height: space.space3),
          Text(
            formatFocusMinutes(_total),
            style: text.blockNumber.copyWith(color: colors.ink),
          ),
          if (delta != null) ...[
            SizedBox(height: space.space1),
            Text(
              delta,
              style: text.caption.copyWith(color: colors.text2),
            ),
          ],
          SizedBox(height: space.space3),
          SizedBox(
            height: _chartHeight,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final bar in bars) ...[
                  if (bar != bars.first) SizedBox(width: space.space2),
                  Expanded(
                    child: _Bar(
                      fraction: _barFraction(bar.minutes, maxMinutes),
                      color: _barColor(colors, bar),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const _DashedBaseline(),
          SizedBox(height: space.space1),
          Row(
            children: [
              for (final bar in bars) ...[
                if (bar != bars.first) SizedBox(width: space.space2),
                Expanded(
                  child: Text(
                    _barLabel(bar),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.clip,
                    style: text.small.copyWith(
                      color: bar.isCurrent ? colors.ink : colors.text3,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}


/// One chart bar: full-width column, bottom-aligned inside the chart.
class _Bar extends StatelessWidget {
  const _Bar({required this.fraction, required this.color});

  /// Height as a fraction of the chart height (0.04 minimum, like the mock).
  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.bottomCenter,
      child: FractionallySizedBox(
        heightFactor: fraction,
        widthFactor: 1,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ),
    );
  }
}

/// The dashed baseline under the bars (mockup border-bottom 1px dashed).
class _DashedBaseline extends StatelessWidget {
  const _DashedBaseline();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 1,
      child: CustomPaint(painter: _DashPainter(context.orbitColors.line)),
    );
  }
}

class _DashPainter extends CustomPainter {
  _DashPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    const dash = 4.0;
    const gap = 4.0;
    var x = 0.0;
    while (x < size.width) {
      canvas.drawLine(
        Offset(x, 0.5),
        Offset(x + dash > size.width ? size.width : x + dash, 0.5),
        paint,
      );
      x += dash + gap;
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) => old.color != color;
}

/// "By habit" card: one row per habit with focus minutes, widest first.
class _ByHabitCard extends ConsumerWidget {
  const _ByHabitCard({required this.minutesByHabit});

  final Map<int, int> minutesByHabit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    final habits = ref.watch(allHabitsProvider).value ?? const <Habit>[];
    final names = {for (final h in habits) h.id: h.name};

    final rows = [
      for (final entry in minutesByHabit.entries)
        if (entry.value > 0)
          (names[entry.key] ?? 'Habit ${entry.key}', entry.value),
    ]..sort((a, b) => b.$2.compareTo(a.$2));

    final maxMinutes = rows.fold<int>(0, (m, r) => r.$2 > m ? r.$2 : m);

    // Mockup fills: white, then light grey, then grey for the rest.
    Color fillFor(int index) => switch (index) {
      0 => colors.ink,
      1 => colors.text2,
      _ => colors.text3,
    };

    return OrbitCard(
      padding: EdgeInsets.all(space.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('By habit', style: text.cardTitle.copyWith(color: colors.ink)),
          SizedBox(height: space.space3),
          if (rows.isEmpty)
            Text(
              'No habit-linked focus yet.',
              style: text.caption.copyWith(color: colors.muted),
            )
          else
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0) SizedBox(height: space.space3),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      rows[i].$1,
                      style: text.bodyStrong.copyWith(color: colors.ink),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  SizedBox(width: space.space2),
                  Text(
                    formatFocusMinutes(rows[i].$2),
                    style: text.caption.copyWith(color: colors.text2),
                  ),
                ],
              ),
              SizedBox(height: space.space1),
              AnimatedProgressBar(
                value: maxMinutes == 0 ? 0 : rows[i].$2 / maxMinutes,
                color: fillFor(i),
                trackColor: colors.surface2,
                borderRadius: radius.segment,
              ),
            ],
        ],
      ),
    );
  }
}

/// "Focus activity" card: the 90-day heatmap, week columns oldest to
/// newest (today bottom-right), plus the Less/More legend.
class _ActivityCard extends ConsumerWidget {
  const _ActivityCard();

  /// Fill per intensity level: empty, then four rising shades to ink.
  Color _fill(OrbitColors colors, int level) => switch (level) {
    0 => colors.surface2,
    1 => colors.disabled,
    2 => colors.text3,
    3 => colors.muted,
    _ => colors.ink,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    final snapshot = ref.watch(focusStatsProvider);
    final levels = snapshot?.heatmapLevels ?? const <int>[];
    final today = ref.watch(dayKeyProvider);
    final firstWeekday = ref.watch(weekStartWeekdayProvider);

    // Map each level to (column, row): columns are week starts counted
    // back from today's week, rows follow the Week starts preference.
    final cells = <(int column, int row, int level)>{};
    var maxColumn = 0;
    final todayWeekStart = startOfWeekKey(today, firstWeekday);
    for (var i = 0; i < levels.length; i++) {
      final day = addDays(today, i - (levels.length - 1));
      final column = _weeksBetween(
        startOfWeekKey(day, firstWeekday),
        todayWeekStart,
      );
      if (column < 0) continue;
      cells.add((column, weekRowOf(day, firstWeekday), levels[i]));
      if (column > maxColumn) maxColumn = column;
    }
    final columns = maxColumn + 1;

    return OrbitCard(
      padding: EdgeInsets.all(space.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Focus activity',
            style: text.cardTitle.copyWith(color: colors.ink),
          ),
          SizedBox(height: space.space3),
          if (columns == 0)
            Text(
              'No focus sessions yet.',
              style: text.caption.copyWith(color: colors.muted),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final gap = space.space1;
                final cell =
                    (constraints.maxWidth - gap * (columns - 1)) / columns;
                int? levelAt(int column, int row) {
                  for (final c in cells) {
                    if (c.$1 == column && c.$2 == row) return c.$3;
                  }
                  return null;
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (var c = 0; c < columns; c++) ...[
                          if (c > 0) SizedBox(width: gap),
                          Column(
                            children: [
                              for (var r = 0; r < 7; r++) ...[
                                if (r > 0) SizedBox(height: gap),
                                DecoratedBox(
                                  decoration: ShapeDecoration(
                                    color: switch (levelAt(c, r)) {
                                      null => Colors.transparent,
                                      final level => _fill(colors, level),
                                    },
                                    shape: orbitShape(radius.segment / 2),
                                  ),
                                  child: SizedBox(
                                    width: cell,
                                    height: cell,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ],
                    ),
                    SizedBox(height: space.space3),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(
                          'Less',
                          style: text.small.copyWith(color: colors.muted),
                        ),
                        SizedBox(width: gap),
                        for (var level = 0; level <= 4; level++) ...[
                          DecoratedBox(
                            decoration: ShapeDecoration(
                              color: _fill(colors, level),
                              shape: orbitShape(radius.segment / 2),
                            ),
                            child: SizedBox(
                              width: space.space3,
                              height: space.space3,
                            ),
                          ),
                          SizedBox(width: gap),
                        ],
                        Text(
                          'More',
                          style: text.small.copyWith(color: colors.muted),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }

  /// Whole weeks between two 'YYYY-MM-DD' week-start keys (0 = same week).
  static int _weeksBetween(String fromWeekStart, String toWeekStart) {
    final a = KathmanduDay.fromDayKey(fromWeekStart)!;
    final b = KathmanduDay.fromDayKey(toWeekStart)!;
    final days = DateTime.utc(
      b.year,
      b.month,
      b.day,
    ).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
    return days ~/ 7;
  }
}
