import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter, lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart' hide Block;
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/theme/orbit_sizes.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/day_key.dart';
import '../../../core/update/update_installer.dart';
import '../../../core/update/update_providers.dart';
import '../../../core/time/kathmandu_day.dart';
import '../../../core/widgets/add_fab.dart';
import '../../../core/widgets/create_menu.dart';
import '../../../core/widgets/orbit_header_button.dart';
import '../../../app/shell_state.dart';
import '../../../core/prefs/prefs_providers.dart';
import '../../../features/shell/empty_tab_scaffold.dart';
import '../../appearance/providers/appearance_providers.dart';
import '../../fuel/ui/food_entry_sheet.dart';
import '../../fuel/ui/weight_sheet.dart';
import '../../plan/ui/plan_sheet_actions.dart';
import '../../todos/ui/todo_sheet.dart';
import '../../todos/ui/todos_section.dart';
import '../../wallet/ui/transaction_sheet.dart';
import '../providers/today_providers.dart';
import 'today_glance.dart';
import 'today_habits_section.dart';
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

  /// Last reported scroll offset, for the nav pill's hysteresis.
  double _lastPixels = 0;

  /// Highest offset reached since the nav pill compacted; scrolling back
  /// up more than 12 px from it expands the pill again.
  double _peakPixels = 0;

  /// Drives [orbitCollapse] for the nav pill only — the header itself
  /// follows the sliver's shrink offset continuously and needs no driver.
  ///
  /// Compact when the offset passes 56 px while scrolling down; expand
  /// when scrolling up more than 12 px from the peak, or back under 24 px.
  /// Only the outer list reports (`depth == 0`).
  bool _onScrollNotification(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    final pixels = notification.metrics.pixels;
    final delta = pixels - _lastPixels;
    _lastPixels = pixels;
    final collapsed = orbitCollapse.value > 0.5;
    if (!collapsed) {
      if (pixels > 56 && delta > 0) {
        orbitCollapse.value = 1;
        _peakPixels = pixels;
      }
    } else {
      _peakPixels = math.max(_peakPixels, pixels);
      if (pixels < 24 || _peakPixels - pixels > 12) {
        orbitCollapse.value = 0;
      }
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
    // If an update install parked on the "install unknown apps" screen,
    // returning here with the permission granted starts the download.
    unawaited(ref.read(updateInstallerProvider).resumePendingInstall());
  }

  @override
  Widget build(BuildContext context) {
    final space = context.orbitSpace;
    // Tick-derived: date line, hero, glance and to-dos all follow it,
    // so crossing midnight updates the whole screen without a restart.
    final today = ref.watch(dayKeyProvider);
    final heroAsync = ref.watch(todayHeroProvider);
    final menuLabelOpens = ref.watch(_menuLabelOpensProvider).value ?? 0;
    final statusBar = MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Stack(
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: _onScrollNotification,
          child: CustomScrollView(
            slivers: [
              // ---- sticky header: date + title + settings, collapsing
              // continuously with the scroll (never snaps) ----
              SliverPersistentHeader(
                pinned: true,
                delegate: _TodayHeaderDelegate(
                  today: today,
                  statusBar: statusBar,
                ),
              ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  space.space5,
                  space.space1,
                  space.space5,
                  // Clears the floating nav bar *and* the Create new
                  // button, plus the system bottom inset the old SafeArea
                  // used to absorb.
                  EmptyTabScaffold.navBarReserve +
                      AddFab.size +
                      space.space4 +
                      space.space3 +
                      bottomInset,
                ),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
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
                    SizedBox(height: space.space3),

                    // ---- habits ----
                    const TodayHabitsSection(),
                    SizedBox(height: space.space3),

                    // ---- to-dos (docs/phase8/SPEC.md) ----
                    TodosSection(today: today),
                  ]),
                ),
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
            hapticsEnabled: ref.watch(prefsProvider).value?.haptics ?? true,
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
                onTap: () => TransactionSheet.show(
                  context,
                  day: today,
                  kind: 'expense',
                ),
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
                icon: LucideIcons.stickyNote,
                label: 'Note',
                onTap: () => context.push('/notes/new'),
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

/// Pinned delegate for the Today header: `statusBar + 120` at rest down to
/// `statusBar + 64` fully collapsed. [build] receives the raw shrink offset
/// and hands the body a pure `t` in 0..1, so every visual — title size,
/// date fade, button size, padding — is a continuous function of the
/// scroll position. Nothing floats, snaps or animates on a threshold.
class _TodayHeaderDelegate extends SliverPersistentHeaderDelegate {
  const _TodayHeaderDelegate({required this.today, required this.statusBar});

  /// Kathmandu day key shown in the date line.
  final String today;

  /// `MediaQuery.padding.top`, captured by the screen.
  final double statusBar;

  /// Content height below the status bar at rest (the mockup bar).
  static const double restBody = 120;

  /// Content height below the status bar fully collapsed.
  static const double compactBody = 64;

  @override
  double get minExtent => statusBar + compactBody;

  @override
  double get maxExtent => statusBar + restBody;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final t = (shrinkOffset / (maxExtent - minExtent)).clamp(0.0, 1.0);
    // shrinkOffset runs 0 -> maxExtent (not maxExtent - minExtent), so the
    // visible height bottoms out at minExtent, never zero.
    final extent = math.max(minExtent, maxExtent - shrinkOffset);
    return _TodayHeaderBody(
      today: today,
      statusBar: statusBar,
      extent: extent,
      t: t,
    );
  }

  @override
  bool shouldRebuild(covariant _TodayHeaderDelegate oldDelegate) {
    return oldDelegate.today != today ||
        oldDelegate.statusBar != statusBar;
  }
}

/// The morphing Today header. One layout serves both ends: the date fades
/// out by `t = 0.5`, the title glides from its own row up beside the
/// buttons while shrinking 34 -> 28, the buttons shrink 48 -> 44 and the
/// top padding closes 16 -> 8 below the status bar (the mockup's 40 -> 16
/// padding already includes the inset).
class _TodayHeaderBody extends StatelessWidget {
  const _TodayHeaderBody({
    required this.today,
    required this.statusBar,
    required this.extent,
    required this.t,
  });

  /// Kathmandu day key shown in the date line.
  final String today;

  /// `MediaQuery.padding.top` — the header paints behind the status bar.
  final double statusBar;

  /// Current header height (`statusBar + 120` -> `statusBar + 64`).
  final double extent;

  /// Collapse progress, straight from the sliver's shrink offset.
  final double t;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;

    // The mockup measures padding from the screen's top edge and its 40px
    // already clears the status bar, so the content padding is relative to
    // the inset: 16 -> 8 below it.
    final topPad = statusBar + lerpDouble(16, 8, t)!;

    // Header buttons: 48 -> 44.
    final buttonSize = lerpDouble(
      OrbitHeaderButton.size,
      OrbitSizes.controlCompact,
      t,
    )!;
    final buttonGap = space.space2;
    final buttonsWidth =
        OrbitHeaderButton.size * 3 + buttonGap * 2; // rest geometry bounds
    // Right inset that keeps the title clear of the buttons once it
    // shares their row; at rest the title may use the full width.
    final textRight = lerpDouble(
      space.space5,
      space.space5 + buttonsWidth + space.space3,
      t,
    )!;

    // Title: 34 -> 28, travelling from its own row into the button row.
    final titleStyle = text.tabTitle.copyWith(
      fontSize: lerpDouble(
        text.tabTitle.fontSize!,
        text.compactTitle.fontSize!,
        t,
      ),
      color: colors.ink,
    );
    final titleLine = _lineHeight(context, titleStyle);
    // Mockup column gap is 6px; space-1 (4) is the nearest token.
    final restTitleTop = topPad + OrbitHeaderButton.size + space.space1;
    final compactTitleTop = topPad + (buttonSize - titleLine) / 2;
    var titleTop = lerpDouble(restTitleTop, compactTitleTop, t)!;
    // Never let the title dip into the bottom edge of the header.
    titleTop = math.min(titleTop, extent - titleLine - 4);

    // Date line: gone by t = 0.5.
    final dateOpacity = (1 - t / 0.5).clamp(0.0, 1.0);
    final dateTop =
        topPad + (buttonSize - _lineHeight(context, text.labelS)) / 2;

    return SizedBox(
      height: extent,
      width: double.infinity,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // ---- floating blur + ground fade, y = 0 to 36px below ----
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: extent + 36,
            child: _HeaderBlur(t: t),
          ),
          // ---- date line (fades out first) ----
          Positioned(
            left: space.space5,
            right: textRight,
            top: dateTop,
            child: Opacity(
              opacity: dateOpacity,
              child: IgnorePointer(
                ignoring: dateOpacity <= 0,
                child: ExcludeSemantics(
                  excluding: dateOpacity <= 0,
                  child: Text(
                    _dateLine(today),
                    style: text.labelS.copyWith(color: colors.text2),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),
          ),
          // ---- "Today" ----
          Positioned(
            left: space.space5,
            right: textRight,
            top: titleTop,
            child: Text(
              'Today',
              style: titleStyle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          // ---- Focus / Notes / Settings ----
          Positioned(
            right: space.space5,
            top: topPad,
            child: Row(
              children: [
                OrbitHeaderButton(
                  key: const Key('today-focus'),
                  icon: LucideIcons.timer,
                  label: 'Focus',
                  size: buttonSize,
                  onTap: () => context.push('/focus'),
                ),
                SizedBox(width: buttonGap),
                OrbitHeaderButton(
                  key: const Key('today-notes'),
                  icon: LucideIcons.stickyNote,
                  label: 'Notes',
                  size: buttonSize,
                  onTap: () => context.push('/notes'),
                ),
                SizedBox(width: buttonGap),
                OrbitHeaderButton(
                  key: const Key('today-settings'),
                  icon: LucideIcons.settings,
                  label: 'Settings',
                  size: buttonSize,
                  onTap: () => context.push('/settings'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The floating blur behind the header: `BackdropFilter` (sigma 12*t)
/// masked by a gradient that keeps the top opaque and fades out over the
/// bottom edge, over a `ground` wash at 0.92*t alpha fading to 0. No box,
/// no border; at t = 0 it is fully invisible, at t = 1 the status-bar band
/// is completely covered.
class _HeaderBlur extends StatelessWidget {
  const _HeaderBlur({required this.t});

  /// Collapse progress 0 -> 1, straight from the scroll offset.
  final double t;

  @override
  Widget build(BuildContext context) {
    if (t <= 0) return const SizedBox.shrink();
    final colors = context.orbitColors;
    return IgnorePointer(
      child: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    colors.ground.withValues(alpha: 0.92 * t),
                    colors.ground.withValues(alpha: 0.7 * t),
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
                filter: ImageFilter.blur(sigmaX: 12 * t, sigmaY: 12 * t),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
