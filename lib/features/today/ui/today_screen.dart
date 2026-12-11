import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart' hide Block;
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/motion/orbit_motion.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/day_key.dart';
import '../../../core/update/update_providers.dart';
import '../../../core/time/kathmandu_day.dart';
import '../../../core/widgets/add_fab.dart';
import '../../../core/widgets/create_menu.dart';
import '../../../core/widgets/orbit_header_button.dart';
import '../../../app/shell_state.dart';
import '../../../features/shell/empty_tab_scaffold.dart';
import '../../appearance/providers/appearance_providers.dart';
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

/// `app_settings` key counting speed-dial opens; the floating labels show
/// for the first [CreateMenu.labelledOpens] opens.
const String _menuLabelOpensKey = 'today.menuLabelOpens';

/// Live count of speed-dial opens; absent or invalid reads as 0.
final _menuLabelOpensProvider = StreamProvider<int>((ref) {
  return ref
      .watch(settingsRepositoryProvider)
      .watchAll()
      .map((values) => int.tryParse(values[_menuLabelOpensKey] ?? '') ?? 0);
});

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

  /// Persists one speed-dial open while the floating-label budget lasts.
  void _noteMenuOpened() {
    final repository = ref.read(settingsRepositoryProvider);
    unawaited(
      repository.get(_menuLabelOpensKey).then((raw) {
        final count = int.tryParse(raw ?? '') ?? 0;
        if (count < CreateMenu.labelledOpens) {
          return repository.set(_menuLabelOpensKey, '${count + 1}');
        }
      }),
    );
  }

  /// Mirrors the scroll offset into [orbitTodayScrollOffset] and flips
  /// [orbitCollapse] past [orbitCollapseThreshold]. Only the outer list
  /// reports (`depth == 0`).
  bool _onScrollNotification(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    final pixels = notification.metrics.pixels;
    orbitTodayScrollOffset.value = pixels;
    final collapsed = pixels > orbitCollapseThreshold ? 1.0 : 0.0;
    if (orbitCollapse.value != collapsed) {
      orbitCollapse.value = collapsed;
    }
    return false;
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
    final menuLabelOpens = ref.watch(_menuLabelOpensProvider).value ?? 0;

    return Stack(
      children: [
        SafeArea(
          child: Stack(
            children: [
              Positioned.fill(
                child: NotificationListener<ScrollNotification>(
                  onNotification: _onScrollNotification,
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(
                      space.space5,
                      _restHeaderHeight(context),
                      space.space5,
                      // Clears the floating nav bar *and* the Create new button.
                      EmptyTabScaffold.navBarReserve +
                          AddFab.size +
                          space.space4 +
                          space.space3,
                    ),
                    children: [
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
                                  onTap: () => setState(
                                    () => _showPaused = !_showPaused,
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
              ),
              // ---- collapsed-only blur fade behind the header ----
              const Positioned(top: 0, left: 0, right: 0, child: _HeaderFade()),
              // ---- sticky header: date + title + settings ----
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: _TodayHeader(today: today),
              ),
            ],
          ),
        ),
        // Full-bleed so the scrim covers the screen; the button itself is
        // anchored where AddFab sits on the other tabs.
        Positioned.fill(
          child: CreateMenu(
            label: 'Create new',
            bottom:
                EmptyTabScaffold.navBarReserve -
                OrbitNavBarReserve.inset +
                OrbitNavBarReserve.gap,
            menuLabelOpens: menuLabelOpens,
            onOpened: _noteMenuOpened,
            rowItems: [
              CreateMenuItem(
                icon: LucideIcons.utensils,
                label: 'Fuel',
                onTap: () => FoodEntrySheet.show(context, day: today),
              ),
              CreateMenuItem(
                icon: LucideIcons.scale,
                label: 'Weight',
                onTap: () => WeightSheet.show(context, day: today),
              ),
              CreateMenuItem(
                icon: LucideIcons.wallet,
                label: 'Expense',
                onTap: () => TransactionSheet.show(context, day: today),
              ),
            ],
            columnItems: [
              CreateMenuItem(
                icon: LucideIcons.calendarPlus,
                label: 'Plan entry',
                onTap: () => openPlanSheet(context, day: today),
              ),
              CreateMenuItem(
                icon: LucideIcons.listChecks,
                label: 'To-do',
                onTap: () => TodoSheet.show(context, today: today),
              ),
              CreateMenuItem(
                icon: LucideIcons.repeat,
                label: 'Habit',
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

/// Scaled line height of [style] at the current text scale, rounded up the
/// way RenderParagraph rounds it — the header boxes are fixed-height, so an
/// underestimate by a fraction of a pixel overflows the Column inside.
double _lineHeight(BuildContext context, TextStyle style) {
  final scaler = MediaQuery.textScalerOf(context);
  return scaler
      .scale((style.fontSize ?? 12) * (style.height ?? 1))
      .ceilToDouble();
}

/// Height of the rest header: vertical padding, the tallest of the 48dp
/// button and the date line, the gap and the tab title. The list's top
/// padding uses the same value so content starts exactly below the header.
double _restHeaderHeight(BuildContext context) {
  final space = context.orbitSpace;
  final text = context.orbitText;
  final row = math.max(
    OrbitHeaderButton.size,
    _lineHeight(context, text.labelS),
  );
  return space.space4 +
      row +
      space.space2 +
      _lineHeight(context, text.tabTitle) +
      space.space4;
}

/// The rest header: date line on the left with the settings button on the
/// right, "Today" (`tabTitle`) below.
class _RestHeader extends StatelessWidget {
  const _RestHeader({required this.today});

  /// Kathmandu day key shown in the date line.
  final String today;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        space.space5,
        space.space4,
        space.space5,
        space.space4,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _dateLine(today),
                  style: text.labelS.copyWith(color: colors.text2),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              SizedBox(width: space.space2),
              OrbitHeaderButton(
                key: const Key('today-settings'),
                icon: LucideIcons.settings,
                label: 'Settings',
                onTap: () => context.push('/settings'),
              ),
            ],
          ),
          SizedBox(height: space.space2),
          Text('Today', style: text.tabTitle.copyWith(color: colors.ink)),
        ],
      ),
    );
  }
}

/// Height of the collapsed header: vertical padding and the tallest of the
/// 48dp button and the compact title.
double _compactHeaderHeight(BuildContext context) {
  final space = context.orbitSpace;
  final text = context.orbitText;
  final row = math.max(
    OrbitHeaderButton.size,
    _lineHeight(context, text.compactTitle),
  );
  return space.space4 + row + space.space3;
}

/// The sticky Today header. Crossfades between the rest layout (date +
/// title) and the collapsed one-row layout as [orbitCollapse] animates;
/// the box keeps the rest height so nothing below it moves.
class _TodayHeader extends StatelessWidget {
  const _TodayHeader({required this.today});

  /// Kathmandu day key shown in the rest layout's date line.
  final String today;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    return ValueListenableBuilder<double>(
      valueListenable: orbitCollapse,
      builder: (context, collapse, _) {
        return TweenAnimationBuilder<double>(
          tween: Tween<double>(end: collapse > 0.5 ? 1 : 0),
          duration: OrbitMotion.of(context),
          curve: OrbitMotion.curve,
          builder: (context, t, _) {
            return SizedBox(
              height: _restHeaderHeight(context),
              child: Stack(
                children: [
                  // Opaque ground at rest; fades out so the blur shows.
                  Positioned.fill(
                    child: IgnorePointer(
                      child: ColoredBox(
                        color: colors.ground.withValues(alpha: 1 - t),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: Opacity(
                      opacity: 1 - t,
                      child: IgnorePointer(
                        ignoring: t > 0.5,
                        child: ExcludeSemantics(
                          excluding: t > 0.5,
                          child: _RestHeader(today: today),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: Opacity(
                      opacity: t,
                      child: IgnorePointer(
                        ignoring: t < 0.5,
                        child: ExcludeSemantics(
                          excluding: t < 0.5,
                          child: _CompactHeader(),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

/// The collapsed header: "Today" (`compactTitle`) with the same buttons.
class _CompactHeader extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        space.space5,
        space.space4,
        space.space5,
        space.space3,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Today',
              style: text.compactTitle.copyWith(color: colors.ink),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          SizedBox(width: space.space2),
          OrbitHeaderButton(
            key: const Key('today-settings-compact'),
            icon: LucideIcons.settings,
            label: 'Settings',
            onTap: () => context.push('/settings'),
          ),
        ],
      ),
    );
  }
}

/// Floating blur + ground fade shown only while the header is collapsed:
/// `BackdropFilter` masked by a gradient that runs from `ground` to
/// transparent over the header height plus a short tail below it.
class _HeaderFade extends StatelessWidget {
  const _HeaderFade();

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    return ValueListenableBuilder<double>(
      valueListenable: orbitCollapse,
      builder: (context, collapse, _) {
        return AnimatedOpacity(
          opacity: collapse,
          duration: OrbitMotion.of(context),
          curve: OrbitMotion.curve,
          child: IgnorePointer(
            child: SizedBox(
              height: _compactHeaderHeight(context) + 36,
              width: double.infinity,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            colors.ground.withValues(alpha: 0.92),
                            colors.ground.withValues(alpha: 0.7),
                            colors.ground.withValues(alpha: 0),
                          ],
                          stops: const [0, 0.55, 1],
                        ),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: ShaderMask(
                      blendMode: BlendMode.dstIn,
                      shaderCallback: (bounds) => const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.white,
                          Colors.white,
                          Colors.transparent,
                        ],
                        stops: [0, 0.55, 1],
                      ).createShader(bounds),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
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
