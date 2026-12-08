import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart' hide Block;
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/theme/orbit_space.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/kathmandu_day.dart';
import '../../../core/widgets/add_fab.dart';
import '../../../core/widgets/animated_number.dart';
import '../../../core/widgets/appear_on_mount.dart';
import '../../../core/widgets/animated_progress_bar.dart';
import '../../../core/widgets/create_menu.dart';
import '../../../core/widgets/orbit_card.dart';
import '../../../features/shell/empty_tab_scaffold.dart';
import '../../fuel/ui/food_entry_sheet.dart';
import '../../fuel/ui/weight_sheet.dart';
import '../../habits/providers/habit_providers.dart';
import '../../habits/ui/habit_tile.dart';
import '../../plan/ui/plan_sheet_actions.dart';
import '../../todos/ui/todo_sheet.dart';
import '../../todos/ui/todos_section.dart';
import '../../wallet/ui/transaction_sheet.dart';

/// Today — the habits section. Lilac is the owner colour of Today.
/// All stats come from the Phase-2 providers; no streak/done math here.
class TodayScreen extends ConsumerStatefulWidget {
  const TodayScreen({super.key});

  @override
  ConsumerState<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends ConsumerState<TodayScreen> {
  bool _showUnscheduled = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final today = KathmanduDay.dayKey(ref.watch(clockProvider)());
    final boardAsync = ref.watch(todayHabitBoardProvider);
    final summaryAsync = ref.watch(todayHabitsSummaryProvider);
    final hasArchived =
        ref
            .watch(allHabitsProvider)
            .value
            ?.any((h) => h.archivedAt != null) ??
        false;

    return Stack(
      children: [
        SafeArea(
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              space.space5,
              space.space4,
              space.space5,
              // Clears the floating nav bar *and* the Create new pill above it.
              EmptyTabScaffold.navBarReserve +
                  AddFab.size +
                  space.space3,
            ),
            children: [
              // Title row + settings gear
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Today',
                      style: text.screenTitle.copyWith(color: colors.ink),
                    ),
                  ),
                  IconButton(
                    icon: Icon(LucideIcons.settings, color: colors.muted),
                    tooltip: 'Settings',
                    onPressed: () => context.push('/settings'),
                  ),
                ],
              ),
              SizedBox(height: space.space4),

              boardAsync.when(
                loading: () => const SizedBox.shrink(),
                error: (e, _) => Text('$e'),
                data: (board) {
                  final hasAny =
                      board.scheduled.isNotEmpty ||
                      board.unscheduled.isNotEmpty;
                  if (!hasAny) {
                    // Archived habits still need a way back via Manage.
                    if (!hasArchived) return _EmptyState(space: space);
                    return Align(
                      alignment: Alignment.centerRight,
                      child: _ManageButton(),
                    );
                  }

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Summary header + progress
                      summaryAsync.when(
                        loading: () => const SizedBox.shrink(),
                        error: (e, _) => const SizedBox.shrink(),
                        data: (summary) {
                          if (summary.scheduled == 0) {
                            return const SizedBox.shrink();
                          }
                          return OrbitCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      LucideIcons.check,
                                      size: 18,
                                      color: colors.habit,
                                    ),
                                    SizedBox(width: space.space2),
                                    Text(
                                      'Habits done',
                                      style: text.label.copyWith(
                                        color: colors.muted,
                                      ),
                                    ),
                                  ],
                                ),
                                SizedBox(height: space.space2),
                                AnimatedNumber(
                                  value: summary.done,
                                  format: (v) =>
                                      '${v.round()} of ${summary.scheduled}',
                                  style: text.blockNumber.copyWith(
                                    color: colors.ink,
                                  ),
                                ),
                                SizedBox(height: space.space3),
                                AnimatedProgressBar(
                                  value: summary.done / summary.scheduled,
                                  color: colors.habit,
                                  trackColor: colors.hairline,
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                      // Manage stays reachable even with zero scheduled
                      // habits (e.g. everything archived -> unarchive).
                      Align(
                        alignment: Alignment.centerRight,
                        child: _ManageButton(),
                      ),
                      SizedBox(height: space.space3),

                      // Scheduled today
                      for (final habit in board.scheduled)
                        AppearOnMount(
                          key: ValueKey('habit-${habit.id}'),
                          child: HabitTile(
                            habit: habit,
                            day: today,
                            log: board.logsByHabit[habit.id],
                          ),
                        ),

                      // Not scheduled today (collapsed)
                      if (board.unscheduled.isNotEmpty) ...[
                        InkWell(
                          onTap: () =>
                              setState(() => _showUnscheduled = !_showUnscheduled),
                          borderRadius: BorderRadius.circular(
                            context.orbitRadius.radiusSm,
                          ),
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              vertical: space.space2,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  _showUnscheduled
                                      ? LucideIcons.chevronDown
                                      : LucideIcons.chevronRight,
                                  size: 18,
                                  color: colors.muted,
                                ),
                                SizedBox(width: space.space2),
                                Text(
                                  'Not scheduled today (${board.unscheduled.length})',
                                  style: text.caption.copyWith(
                                    color: colors.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (_showUnscheduled)
                          for (final habit in board.unscheduled)
                            AppearOnMount(
                              key: ValueKey('habit-${habit.id}'),
                              child: HabitTile(
                                habit: habit,
                                day: today,
                                log: board.logsByHabit[habit.id],
                              ),
                            ),
                      ],
                    ],
                  );
                },
              ),
              SizedBox(height: space.space6),

              // ---- to-dos (docs/phase8/SPEC.md) ----
              TodosSection(today: today),
            ],
          ),
        ),
        // Full-bleed so the scrim covers the screen; the pill itself is
        // anchored where AddFab sits on the other tabs.
        Positioned.fill(
          child: CreateMenu(
            color: colors.habit,
            label: 'Create new',
            bottom:
                EmptyTabScaffold.navBarReserve -
                OrbitNavBarReserve.inset +
                OrbitNavBarReserve.gap,
            items: [
              CreateMenuItem(
                icon: LucideIcons.utensils,
                label: 'Food',
                color: colors.food,
                onTap: () => FoodEntrySheet.show(context, day: today),
              ),
              CreateMenuItem(
                icon: LucideIcons.scale,
                label: 'Weight',
                color: colors.food,
                onTap: () => WeightSheet.show(context, day: today),
              ),
              CreateMenuItem(
                icon: LucideIcons.wallet,
                label: 'Expense',
                color: colors.money,
                onTap: () => TransactionSheet.show(context, day: today),
              ),
              CreateMenuItem(
                icon: LucideIcons.calendarPlus,
                label: 'Plan entry',
                color: colors.train,
                onTap: () => openPlanSheet(context, day: today),
              ),
              CreateMenuItem(
                icon: LucideIcons.listChecks,
                label: 'To-do',
                color: colors.train,
                onTap: () => TodoSheet.show(context, today: today),
              ),
              CreateMenuItem(
                icon: LucideIcons.repeat,
                label: 'New habit',
                color: colors.habit,
                onTap: () => context.push('/habit/new'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ManageButton extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    return TextButton(
      onPressed: () => context.push('/habits/manage'),
      child: Text('Manage', style: text.label.copyWith(color: colors.habit)),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.space});

  final OrbitSpace space;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final radius = context.orbitRadius;

    return Padding(
      padding: EdgeInsets.only(top: space.space6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'No habits yet — add your first one to start your day.',
            style: text.body.copyWith(color: colors.muted),
          ),
          SizedBox(height: space.space4),
          Material(
            color: colors.habit,
            borderRadius: BorderRadius.circular(radius.radiusMd),
            child: InkWell(
              onTap: () => context.push('/habit/new'),
              borderRadius: BorderRadius.circular(radius.radiusMd),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: space.space4,
                  vertical: space.space3,
                ),
                child: Text(
                  'Add your first habit',
                  style: text.label.copyWith(color: colors.onBlock),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
