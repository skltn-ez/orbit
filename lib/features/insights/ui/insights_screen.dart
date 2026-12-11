import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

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
              Icon(
                LucideIcons.chevronRight,
                color: colors.muted,
                size: 18,
              ),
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
