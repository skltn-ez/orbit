import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/theme/orbit_colors.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/orbit_card.dart';
import '../../../core/widgets/segmented_selector.dart';
import '../../../features/shell/empty_tab_scaffold.dart';
import '../providers/insights_providers.dart';
import 'insight_cards.dart';

/// Insights — one card per life area for the selected period, in that area's
/// Blocks colour (lilac habits, yellow food, green money, blue plan; coral
/// only when the month is over budget). Lilac `habit` is the owner colour.
class InsightsScreen extends ConsumerWidget {
  const InsightsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final period = ref.watch(insightsPeriodProvider);
    final snapshotAsync = ref.watch(insightsProvider);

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
            SegmentedSelector(
              key: const Key('insights-period'),
              segments: const [
                OrbitSegment(label: 'Week'),
                OrbitSegment(label: '30 days'),
              ],
              selectedIndex: period.index,
              accentColor: colors.habit,
              onSelected: (index) =>
                  ref.read(insightsPeriodProvider.notifier).state =
                      InsightsPeriod.values[index],
            ),
            SizedBox(height: space.space4),
            snapshotAsync.when(
              loading: () => Padding(
                padding: EdgeInsets.symmetric(vertical: space.space6),
                child: const Center(child: CircularProgressIndicator()),
              ),
              error: (error, _) => Text(
                '$error',
                style: text.body.copyWith(color: colors.alert),
              ),
              data: (snapshot) => Column(
                children: [
                  HabitsInsightCard(snapshot: snapshot),
                  SizedBox(height: space.space3),
                  FuelInsightCard(snapshot: snapshot),
                  SizedBox(height: space.space3),
                  MoneyInsightCard(snapshot: snapshot),
                  SizedBox(height: space.space3),
                  PlanInsightCard(snapshot: snapshot),
                ],
              ),
            ),
            SizedBox(height: space.space4),
            OutlinedButton.icon(
              key: const Key('insights-coach-context'),
              onPressed: () => context.push('/insights/coach-context'),
              icon: const Icon(LucideIcons.eye, size: 18),
              label: const Text('What Coach sees'),
            ),
            SizedBox(height: space.space3),
            const _CoachRow(),
          ],
        ),
      ),
    );
  }
}

/// Coach entry — opens the Phase 6b chat.
class _CoachRow extends StatelessWidget {
  const _CoachRow();

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;

    return Semantics(
      button: true,
      label: 'Coach',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => context.push('/insights/coach'),
        child: OrbitCard(
          key: const Key('insights-coach'),
          child: Row(
            children: [
              Icon(LucideIcons.sparkles, size: 20, color: colors.habit),
              SizedBox(width: space.space3),
              Expanded(
                child: Text(
                  'Coach',
                  style: text.rowTitle.copyWith(color: colors.ink),
                ),
              ),
              Icon(LucideIcons.chevronRight, color: colors.muted, size: 18),
            ],
          ),
        ),
      ),
    );
  }
}

/// Habit filter: "All" plus one chip per active habit. The selected chip is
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
  });

  final Key chipKey;
  final String label;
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
              child: Text(
                label,
                style: text.label.copyWith(
                  color: selected ? colors.onAccent : colors.muted,
                ),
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

/// "Last 90 days" heatmap for the chosen chip: Mon-Sun rows, one column per
/// week, oldest on the left. Blank cells sit outside the window or are
/// unscheduled.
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
