import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart' hide Block;
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/theme/orbit_theme.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/day_key.dart';
import '../../../core/update/update_providers.dart';
import '../../../core/time/kathmandu_day.dart';
import '../../../core/widgets/add_fab.dart';
import '../../../core/widgets/create_menu.dart';
import '../../../features/shell/empty_tab_scaffold.dart';
import '../../fuel/ui/food_entry_sheet.dart';
import '../../fuel/ui/weight_sheet.dart';
import '../../habits/providers/habit_providers.dart';
import '../../habits/ui/habit_tile.dart';
import '../../plan/ui/plan_sheet_actions.dart';
import '../../todos/ui/todo_sheet.dart';
import '../../todos/ui/todos_section.dart';
import '../../wallet/ui/transaction_sheet.dart';
import '../providers/today_providers.dart';
import 'today_glance.dart';
import 'today_hero.dart';
import 'today_next_up.dart';
import 'update_banner.dart';

/// Today — one lilac hero, the areas at a glance, the habit rows and the
/// to-dos. Lilac is the owner colour of Today.
///
/// All stats come from the habit engine and the feature providers; no
/// streak/done math lives in this file.
class TodayScreen extends ConsumerStatefulWidget {
  const TodayScreen({super.key});

  @override
  ConsumerState<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends ConsumerState<TodayScreen>
    with WidgetsBindingObserver {
  bool _showUnscheduled = false;
  bool _showPaused = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    // The minute timer does not run while the app is suspended. A new ticker
    // reads the clock at once, so a day that changed in the background is
    // picked up as soon as the app is back.
    ref.invalidate(nowTickProvider);
    ref.read(updateProvider.notifier).checkIfDue();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    // Tick-derived: date line, hero, strip, glance and to-dos all follow it,
    // so crossing midnight updates the whole screen without a restart.
    final today = ref.watch(dayKeyProvider);
    final heroAsync = ref.watch(todayHeroProvider);
    final boardAsync = ref.watch(todayHabitBoardProvider);
    final hasArchived =
        ref.watch(allHabitsProvider).value?.any((h) => h.archivedAt != null) ??
        false;

    return Stack(
      children: [
        SafeArea(
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              space.space5,
              space.space4,
              space.space5,
              // Clears the floating nav bar *and* the Create new button.
              EmptyTabScaffold.navBarReserve +
                  AddFab.size +
                  space.space4 +
                  space.space3,
            ),
            children: [
              // ---- header: date line, title, settings ----
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _dateLine(today),
                          style: text.label.copyWith(color: colors.muted),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        SizedBox(height: space.space1),
                        Text(
                          'Today',
                          style: text.screenTitle.copyWith(color: colors.ink),
                        ),
                      ],
                    ),
                  ),
                  _SettingsButton(),
                ],
              ),
              SizedBox(height: space.space4),

              // ---- update available (hidden unless a newer release) ----
              const UpdateBanner(),
              SizedBox(height: space.space3),

              // ---- lilac hero ----
              heroAsync.when(
                loading: () => const SizedBox.shrink(),
                error: (e, _) => Text('$e'),
                data: (hero) => TodayHeroCard(
                  hero: hero,
                  today: today,
                  onAddHabit: () => context.push('/habit/new'),
                ),
              ),
              SizedBox(height: space.space3),

              // ---- area glance (Fuel / Wallet) ----
              const TodayGlanceRow(),

              // ---- next up (hidden when the day is clear) ----
              const TodayNextUpCard(),
              SizedBox(height: space.space4),

              // ---- habits ----
              Padding(
                padding: EdgeInsets.only(bottom: space.space2),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Habits',
                        style: text.rowTitle.copyWith(
                          color: colors.ink,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    _ManageButton(),
                  ],
                ),
              ),
              boardAsync.when(
                loading: () => const SizedBox.shrink(),
                error: (e, _) => Text('$e'),
                data: (board) {
                  if (board.scheduled.isEmpty &&
                      board.unscheduled.isEmpty &&
                      board.paused.isEmpty &&
                      !hasArchived) {
                    return const SizedBox.shrink();
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final habit in board.scheduled)
                        HabitTile(
                          habit: habit,
                          day: today,
                          log: board.logsByHabit[habit.id],
                        ),
                      if (board.unscheduled.isNotEmpty) ...[
                        InkWell(
                          onTap: () => setState(
                            () => _showUnscheduled = !_showUnscheduled,
                          ),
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
                            HabitTile(
                              habit: habit,
                              day: today,
                              log: board.logsByHabit[habit.id],
                            ),
                      ],
                      if (board.paused.isNotEmpty) ...[
                        InkWell(
                          onTap: () =>
                              setState(() => _showPaused = !_showPaused),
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
                                  _showPaused
                                      ? LucideIcons.chevronDown
                                      : LucideIcons.chevronRight,
                                  size: 18,
                                  color: colors.muted,
                                ),
                                SizedBox(width: space.space2),
                                Text(
                                  'Paused (${board.paused.length})',
                                  style: text.caption.copyWith(
                                    color: colors.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (_showPaused)
                          for (final habit in board.paused)
                            HabitTile(
                              habit: habit,
                              day: today,
                              log: board.logsByHabit[habit.id],
                              paused: true,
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
        // Full-bleed so the scrim covers the screen; the button itself is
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

/// "Wednesday, 9 Dec" — the Kathmandu date of [dayKey].
String _dateLine(String dayKey) {
  final wall = KathmanduDay.fromDayKey(dayKey);
  if (wall == null) return dayKey;
  const weekdays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  const months = [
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
  return '${weekdays[wall.weekday - 1]}, ${wall.day} '
      '${months[wall.month - 1]}';
}

/// 44x44 settings button in the header.
class _SettingsButton extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final radius = context.orbitRadius;

    return Semantics(
      button: true,
      label: 'Settings',
      child: Material(
        key: const Key('today-settings'),
        color: colors.surface,
        borderRadius: BorderRadius.circular(radius.radiusSm),
        child: InkWell(
          onTap: () => context.push('/settings'),
          borderRadius: BorderRadius.circular(radius.radiusSm),
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(LucideIcons.settings, size: 20, color: colors.muted),
          ),
        ),
      ),
    );
  }
}

class _ManageButton extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    return TextButton(
      key: const Key('habits-manage'),
      style: TextButton.styleFrom(minimumSize: const Size(64, 44)),
      onPressed: () => context.push('/habits/manage'),
      child: Text('Manage', style: text.label.copyWith(color: colors.habit)),
    );
  }
}
