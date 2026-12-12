import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/money/paisa.dart';
import '../../../core/prefs/prefs_providers.dart';
import '../../../core/theme/orbit_colors.dart';
import '../../../core/theme/orbit_sizes.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/time/week_start.dart';
import '../../../core/widgets/orbit_card.dart';
import '../../../core/widgets/orbit_glyph.dart';
import '../../../features/shell/empty_tab_scaffold.dart';
import '../providers/insights_providers.dart';
import 'insight_cards.dart';

/// Insights: the habit heatmap and stats for the chosen filter chip (Last 90
/// days), a weekday rate chart, and this week's numbers across Orbit. Numbers
/// come from the insights engine only; no notes, food names or to-dos.
class InsightsScreen extends ConsumerWidget {
  const InsightsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final window = ref.watch(insightsWindowProvider);

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: space.space5,
          right: space.space5,
          top: space.space4,
          bottom: EmptyTabScaffold.navBarReserve,
        ),
        child: ListView(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Insights',
                    style: text.tabTitle.copyWith(color: colors.ink),
                  ),
                ),
                FilledButton(
                  key: const Key('insights-ask-coach'),
                  style: FilledButton.styleFrom(
                    backgroundColor: colors.accent,
                    foregroundColor: colors.onAccent,
                    shape: orbitShape(radius.chip),
                    textStyle: text.label,
                  ),
                  onPressed: () => context.push('/insights/coach'),
                  child: const Text('Ask Coach'),
                ),
              ],
            ),
            SizedBox(height: space.space3),
            const _HabitFilterChips(),
            SizedBox(height: space.space3),
            const _HeatmapCard(),
            SizedBox(height: space.space3),
            _StatTiles(window: window),
            SizedBox(height: space.space3),
            _ConsistencyAndBestDays(window: window),
            SizedBox(height: space.space4),
            Text(
              'This week across Orbit',
              style: text.section.copyWith(color: colors.ink),
            ),
            SizedBox(height: space.space3),
            const _ThisWeekCard(),
            SizedBox(height: space.space3),
            OrbitCard(
              key: const Key('insights-coach-context'),
              onTap: () => context.push('/insights/coach-context'),
              child: Row(
                children: [
                  const _IconTile(icon: LucideIcons.eye),
                  SizedBox(width: space.space3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'What Coach sees',
                          style: text.rowTitle.copyWith(color: colors.ink),
                        ),
                        Text(
                          'Numbers and names only, never notes',
                          style: text.caption.copyWith(color: colors.muted),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    LucideIcons.chevronRight,
                    size: space.space4,
                    color: colors.muted,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The 34 px square icon tile (line fill, text-coloured icon).
class _IconTile extends StatelessWidget {
  const _IconTile({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return DecoratedBox(
      decoration: ShapeDecoration(
        color: colors.line,
        shape: orbitShape(radius.iconTile),
      ),
      child: SizedBox.square(
        dimension: space.space6 + space.space3,
        child: Icon(icon, size: space.space4, color: colors.ink),
      ),
    );
  }
}

/// 2 x 2 stat tiles: completions, best streak, current streak, completion
/// rate. Each value is "—" while the snapshot is loading.
class _StatTiles extends StatelessWidget {
  const _StatTiles({required this.window});

  final InsightsWindow? window;

  @override
  Widget build(BuildContext context) {
    final space = context.orbitSpace;
    final pct = window?.completionPct;

    Widget tile(String key, IconData icon, String value, String label) =>
        Expanded(
          child: _StatTile(
            tileKey: Key(key),
            icon: icon,
            value: value,
            label: label,
          ),
        );

    return Column(
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              tile(
                'insights-stat-completions',
                LucideIcons.hash,
                window == null ? '—' : '${window!.completions}',
                'Completions',
              ),
              SizedBox(width: space.space3),
              tile(
                'insights-stat-best-streak',
                LucideIcons.trophy,
                window == null ? '—' : '${window!.bestStreak}',
                'Best streak',
              ),
            ],
          ),
        ),
        SizedBox(height: space.space3),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              tile(
                'insights-stat-current-streak',
                LucideIcons.flame,
                window == null ? '—' : '${window!.currentStreak}',
                'Current streak',
              ),
              SizedBox(width: space.space3),
              tile(
                'insights-stat-rate',
                LucideIcons.percent,
                pct == null ? '—' : '$pct%',
                'Completion rate',
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.tileKey,
    required this.icon,
    required this.value,
    required this.label,
  });

  final Key tileKey;
  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;

    return OrbitCard(
      key: tileKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _IconTile(icon: icon),
          SizedBox(height: space.space3),
          Text(value, style: text.blockNumber.copyWith(color: colors.ink)),
          Text(label, style: text.caption.copyWith(color: colors.muted)),
        ],
      ),
    );
  }
}

/// Consistency gauge (completion rate over the window) beside the weekday
/// bars. Both cards stretch to the same height.
class _ConsistencyAndBestDays extends ConsumerWidget {
  const _ConsistencyAndBestDays({required this.window});

  final InsightsWindow? window;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final space = context.orbitSpace;
    final pct = window?.completionPct;
    final firstWeekday = ref.watch(weekStartWeekdayProvider);

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _ConsistencyCard(
              fraction: pct == null ? 0 : pct / 100,
              valueText: pct == null ? '—' : '$pct%',
            ),
          ),
          SizedBox(width: space.space3),
          Expanded(
            child: _BestDaysCard(
              rates: window?.weekdayRates ?? const [],
              firstWeekday: firstWeekday,
            ),
          ),
        ],
      ),
    );
  }
}

class _ConsistencyCard extends StatelessWidget {
  const _ConsistencyCard({required this.fraction, required this.valueText});

  final double fraction;
  final String valueText;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;

    return OrbitCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text('Consistency', style: text.label.copyWith(color: colors.ink)),
          SizedBox(height: space.space2),
          // A semicircle gauge: 120 x 72 in the mockup, so the ratio is 5:3.
          AspectRatio(
            aspectRatio: 5 / 3,
            child: Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _GaugePainter(
                      fraction: fraction.clamp(0.0, 1.0),
                      track: colors.line,
                      arc: colors.ink,
                      stroke: space.space3,
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Text(
                    valueText,
                    style: text.blockNumber.copyWith(color: colors.ink),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: space.space2),
          Text('Last 90 days', style: text.small.copyWith(color: colors.muted)),
        ],
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  const _GaugePainter({
    required this.fraction,
    required this.track,
    required this.arc,
    required this.stroke,
  });

  final double fraction;
  final Color track;
  final Color arc;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = (size.width - stroke) / 2;
    final center = Offset(size.width / 2, size.height - stroke / 2);
    final rect = Rect.fromCircle(center: center, radius: radius);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(rect, math.pi, math.pi, false, paint..color = track);
    canvas.drawArc(
      rect,
      math.pi,
      math.pi * fraction,
      false,
      paint..color = arc,
    );
  }

  @override
  bool shouldRepaint(covariant _GaugePainter old) =>
      old.fraction != fraction ||
      old.track != track ||
      old.arc != arc ||
      old.stroke != stroke;
}

/// Weekday completion bars in Week starts order ([rates] arrives in that
/// order). The best weekday takes the text colour, the rest the nearest grey
/// token; a bar is 0 when that weekday had nothing due.
class _BestDaysCard extends StatelessWidget {
  const _BestDaysCard({required this.rates, required this.firstWeekday});

  final List<double?> rates;
  final int firstWeekday;

  /// Single letters indexed by `DateTime.weekday - 1` (Mon..Sun).
  static const _weekdayLetters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    var best = 0.0;
    for (final rate in rates) {
      if (rate != null && rate > best) best = rate;
    }
    final bestDay = best > 0 ? rates.indexOf(best) : -1;
    final barMax = space.space6 * 2 + space.space2;
    final letters = [
      for (final weekday in weekWeekdays(firstWeekday))
        _weekdayLetters[weekday - 1],
    ];

    return OrbitCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Best days', style: text.label.copyWith(color: colors.ink)),
          SizedBox(height: space.space3),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var day = 0; day < 7; day++) ...[
                if (day > 0) SizedBox(width: space.space1),
                Expanded(
                  child: Column(
                    children: [
                      SizedBox(
                        height: barMax,
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: DecoratedBox(
                            decoration: ShapeDecoration(
                              color: day == bestDay
                                  ? colors.ink
                                  : colors.disabled,
                              shape: orbitShape(radius.segment / 2),
                            ),
                            child: SizedBox(
                              width: double.infinity,
                              height: best == 0 || rates[day] == null
                                  ? 0
                                  : barMax * (rates[day]! / best),
                            ),
                          ),
                        ),
                      ),
                      SizedBox(height: space.space2),
                      Text(
                        letters[day],
                        style: text.small.copyWith(color: colors.muted),
                      ),
                    ],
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

/// "This week across Orbit": one row per area for the week snapshot. Each
/// row opens the tab that owns the numbers, as the old cards did.
class _ThisWeekCard extends ConsumerWidget {
  const _ThisWeekCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final snapshot = ref
        .watch(insightsSnapshotForPeriodProvider(InsightsPeriod.week))
        .value;

    final habits = snapshot?.habits;
    final fuel = snapshot?.fuel;
    final wallet = snapshot?.wallet;
    final weightGrams = fuel?.weightChangeGrams;
    final habitPct = habits?.completionPct;
    final onTarget = fuel?.onTargetDays;

    final rows = <_WeekRowData>[
      _WeekRowData(
        rowKey: 'insights-card-habits',
        title: 'Habits',
        value: habitPct == null ? '—' : '$habitPct%',
        sub: habits == null
            ? ''
            : '${habits.doneDays} of ${habits.scheduledDays} done',
        route: '/today',
      ),
      _WeekRowData(
        rowKey: 'insights-card-fuel',
        title: 'Fuel',
        value: onTarget == null ? '—' : '$onTarget of ${fuel!.loggedDays} days',
        sub: fuel?.averageKcal == null
            ? 'Nothing logged yet'
            : 'on calorie target',
        route: '/fuel',
      ),
      _WeekRowData(
        rowKey: 'insights-card-money',
        title: 'Wallet',
        value: wallet == null ? '—' : formatPaisa(wallet.spentPaisa),
        sub: wallet == null
            ? ''
            : switch (wallet.monthUsage.state) {
                BudgetState.over =>
                  'Over budget by ${formatPaisa(-wallet.monthUsage.remaining)}',
                BudgetState.none => 'No budget set',
                _ => '${(wallet.monthUsage.ratio * 100).round()}% of budget',
              },
        subAlert: wallet?.monthUsage.state == BudgetState.over,
        route: '/wallet',
      ),
      _WeekRowData(
        rowKey: 'insights-card-weight',
        title: 'Weight',
        value: weightGrams == null ? '—' : '${kgSigned(weightGrams)} kg',
        sub: weightGrams == null ? 'No weigh-ins this week' : 'this week',
        route: '/fuel',
      ),
    ];

    return OrbitCard(
      padding: EdgeInsets.symmetric(horizontal: space.space4),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++)
            _WeekRow(
              data: rows[i],
              showDivider: i < rows.length - 1,
              subColor: rows[i].subAlert ? colors.alert : colors.muted,
              titleStyle: text.bodyStrong.copyWith(color: colors.ink),
              valueStyle: text.bodyStrong.copyWith(color: colors.ink),
              subStyle: text.caption,
              dividerColor: colors.surface2,
            ),
        ],
      ),
    );
  }
}

class _WeekRowData {
  const _WeekRowData({
    required this.rowKey,
    required this.title,
    required this.value,
    required this.sub,
    required this.route,
    this.subAlert = false,
  });

  final String rowKey;
  final String title;
  final String value;
  final String sub;
  final String route;
  final bool subAlert;
}

class _WeekRow extends StatelessWidget {
  const _WeekRow({
    required this.data,
    required this.showDivider,
    required this.subColor,
    required this.titleStyle,
    required this.valueStyle,
    required this.subStyle,
    required this.dividerColor,
  });

  final _WeekRowData data;
  final bool showDivider;
  final Color subColor;
  final TextStyle titleStyle;
  final TextStyle valueStyle;
  final TextStyle subStyle;
  final Color dividerColor;

  @override
  Widget build(BuildContext context) {
    final space = context.orbitSpace;

    return Column(
      children: [
        InkWell(
          key: Key(data.rowKey),
          onTap: () => context.go(data.route),
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: space.space3),
            child: Row(
              children: [
                Expanded(child: Text(data.title, style: titleStyle)),
                // Flexible, so a long sub line wraps instead of overflowing
                // the row at 320 px with 1.3x text.
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        data.value,
                        style: valueStyle,
                        textAlign: TextAlign.end,
                      ),
                      Text(
                        data.sub,
                        style: subStyle.copyWith(color: subColor),
                        textAlign: TextAlign.end,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (showDivider) Divider(height: 1, color: dividerColor),
      ],
    );
  }
}

/// inverted (accent fill). A filter whose habit was archived falls back to All.
class _HabitFilterChips extends ConsumerWidget {
  const _HabitFilterChips();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final space = context.orbitSpace;
    final habits = ref.watch(insightsHabitChoicesProvider).value ?? const [];
    final selected = ref.watch(insightsHabitFilterProvider);
    final active = habits.any((habit) => habit.id == selected)
        ? selected
        : null;

    void select(int? id) =>
        ref.read(insightsHabitFilterProvider.notifier).state = id;

    return SizedBox(
      height: space.space6 * 2,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: habits.length + 1,
        separatorBuilder: (_, _) => SizedBox(width: space.space2),
        itemBuilder: (context, index) {
          if (index == 0) {
            return _FilterChip(
              chipKey: const Key('insights-chip-all'),
              label: 'All',
              selected: active == null,
              onTap: () => select(null),
            );
          }
          final habit = habits[index - 1];
          return _FilterChip(
            chipKey: Key('insights-chip-${habit.id}'),
            label: habit.name,
            icon: habit.icon,
            selected: active == habit.id,
            onTap: () => select(habit.id),
          );
        },
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.chipKey,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final Key chipKey;
  final String label;

  /// Stored habit icon (Lucide name or emoji) shown before the label.
  final String? icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final shape = orbitShape(radius.chip);

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Center(
        child: Material(
          key: chipKey,
          color: selected ? colors.accent : colors.surface,
          shape: shape,
          child: InkWell(
            customBorder: shape,
            onTap: onTap,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: space.space4,
                vertical: space.space2,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null && icon!.isNotEmpty) ...[
                    OrbitGlyph(
                      icon: icon,
                      fallback: LucideIcons.repeat,
                      size: OrbitSizes.iconSmall,
                      color: selected ? colors.onAccent : colors.muted,
                    ),
                    SizedBox(width: space.space1),
                  ],
                  Text(
                    label,
                    style: text.label.copyWith(
                      color: selected ? colors.onAccent : colors.muted,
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

const _monthNames = [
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

/// Heat fill per level: blank (transparent), empty, partial x2, done.
Color _heatFill(OrbitColors colors, int? level) => switch (level) {
  null => Colors.transparent,
  0 => colors.line,
  1 => colors.habitLow,
  2 => colors.habitMid,
  _ => colors.done,
};

/// "Last 90 days" heatmap for the chosen chip: Week starts..+6 rows, one
/// column per week, oldest on the left. Blank cells sit outside the window
/// or are unscheduled.
class _HeatmapCard extends ConsumerWidget {
  const _HeatmapCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final window = ref.watch(insightsWindowProvider);
    final cells = window?.cells ?? const <InsightsHeatCell>[];
    final columns = cells.isEmpty ? 0 : cells.last.column + 1;
    final gap = space.space1;

    /// Cell for [column] and [row], or null past the newest day.
    InsightsHeatCell? cellAt(int column, int row) {
      final index = column * 7 + row;
      return index < cells.length ? cells[index] : null;
    }

    /// The month name on the first column that starts a new month.
    String monthLabel(int column) {
      final cell = cellAt(column, 0);
      if (cell == null) return '';
      final month = int.parse(cell.day.substring(5, 7));
      if (column > 0) {
        final before = cellAt(column - 1, 0);
        if (before != null && int.parse(before.day.substring(5, 7)) == month) {
          return '';
        }
      }
      return _monthNames[month - 1];
    }

    return DecoratedBox(
      key: const Key('insights-heatmap'),
      decoration: ShapeDecoration(
        color: colors.surface,
        shape: orbitShape(radius.card),
      ),
      child: Padding(
        padding: EdgeInsets.all(space.space4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              window?.name ?? 'All habits',
              style: text.cardTitle.copyWith(color: colors.ink),
            ),
            Text(
              'Last 90 days',
              style: text.caption.copyWith(color: colors.muted),
            ),
            SizedBox(height: space.space3),
            LayoutBuilder(
              builder: (context, constraints) {
                if (columns == 0) return const SizedBox.shrink();
                final cell =
                    (constraints.maxWidth - gap * (columns - 1)) / columns;
                final stripe = orbitShape(radius.segment / 2);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        for (var c = 0; c < columns; c++) ...[
                          if (c > 0) SizedBox(width: gap),
                          SizedBox(
                            width: cell,
                            child: Text(
                              monthLabel(c),
                              softWrap: false,
                              overflow: TextOverflow.visible,
                              style: text.small.copyWith(color: colors.muted),
                            ),
                          ),
                        ],
                      ],
                    ),
                    SizedBox(height: space.space2),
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
                                    color: _heatFill(
                                      colors,
                                      cellAt(c, r)?.level,
                                    ),
                                    shape: stripe,
                                  ),
                                  child: SizedBox(width: cell, height: cell),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ],
                    ),
                  ],
                );
              },
            ),
            SizedBox(height: space.space3),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text('Less', style: text.small.copyWith(color: colors.muted)),
                SizedBox(width: gap),
                for (final level in const [0, 1, 2, 3]) ...[
                  DecoratedBox(
                    decoration: ShapeDecoration(
                      color: _heatFill(colors, level),
                      shape: orbitShape(radius.segment / 2),
                    ),
                    child: SizedBox(width: space.space3, height: space.space3),
                  ),
                  SizedBox(width: gap),
                ],
                Text('More', style: text.small.copyWith(color: colors.muted)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
