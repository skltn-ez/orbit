import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/db/app_database.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/add_fab.dart';
import '../../../core/widgets/segmented_selector.dart';
import '../../shell/empty_tab_scaffold.dart';
import '../providers/plan_providers.dart';
import 'plan_format.dart';
import 'plan_next_up.dart';
import 'plan_sheet_actions.dart';
import 'plan_week_view.dart';
import 'plan_day_view.dart';

/// Plan — classes, training and one-off events on a real calendar. Blue
/// `train` owns the tab; coral `alert` appears only for overlap warnings and
/// delete.
class PlanScreen extends ConsumerStatefulWidget {
  const PlanScreen({super.key});

  @override
  ConsumerState<PlanScreen> createState() => _PlanScreenState();
}

const Duration _pageMotion = Duration(milliseconds: 250);
const double _toggleWidth = 176;
const double _stripHeight = 64;
const double _arrowWidth = 28;
const double _arrowIcon = 16;
const double _todayBorder = 1.5;
const double _dotSize = 4;

class _PlanScreenState extends ConsumerState<PlanScreen> {
  /// Selected day key; null = today (so it follows the clock).
  String? _day;
  int _segment = 0;
  late final PageController _pages = PageController(initialPage: _segment);

  @override
  void initState() {
    super.initState();
    // Rebuild while swiping so the toggle pill follows the page.
    _pages.addListener(_onPagesScroll);
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _onPagesScroll() {
    if (_pages.hasClients) setState(() {});
  }

  void _selectSegment(int index) {
    _pages.animateToPage(index, duration: _pageMotion, curve: Curves.easeOut);
  }

  /// Sets the selected day and shows Day view (strip cell or week card).
  void _openDay(String day) {
    setState(() {
      _day = day;
      _segment = 0;
    });
    if (_pages.hasClients) _pages.jumpToPage(0);
  }

  /// Steps the selection by one day in Day view, one week in Week view.
  void _step(String day, int direction) {
    final unit = _segment == 1 ? 7 : 1;
    setState(() => _day = addDays(day, direction * unit));
  }

  void _openSheet(String day, {PlanItem? item, PlanEvent? event}) {
    // Shared with Today's "Create new" menu so both entry points behave the
    // same (same sheet, same saved/Undo snackbar).
    openPlanSheet(context, day: day, item: item, event: event);
  }

  /// Opens the editor for a tapped row. The raw row is read from the DB
  /// stream (`future` blocks until the first emission) because a row carries
  /// fields the occurrence doesn't — the semester window, for one.
  Future<void> _edit(PlanOccurrence occurrence, String day) async {
    if (occurrence.source == PlanSource.weekly) {
      final items = await ref.read(planItemsProvider.future);
      for (final item in items) {
        if (item.id == occurrence.sourceId) {
          if (mounted) _openSheet(day, item: item);
          return;
        }
      }
      return;
    }
    final events = await ref.read(planEventsProvider.future);
    for (final event in events) {
      if (event.id == occurrence.sourceId) {
        if (mounted) _openSheet(day, event: event);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final today = ref.watch(planTodayProvider);
    final day = _day ?? today;
    final monday = mondayOfWeek(day);
    final isToday = day == today;
    final showsWeek = _segment == 1;

    return Stack(
      children: [
        SafeArea(
          child: Padding(
            padding: EdgeInsets.only(
              left: space.space5,
              right: space.space5,
              top: space.space4,
              bottom: EmptyTabScaffold.navBarReserve,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _PlanHeader(
                  day: day,
                  isToday: isToday,
                  segment: _segment,
                  position: _pages.hasClients ? _pages.page : null,
                  onToday: () => setState(() => _day = null),
                  onSegment: _selectSegment,
                ),
                SizedBox(height: space.space3),
                _WeekStrip(
                  day: day,
                  today: today,
                  monday: monday,
                  showsWeek: showsWeek,
                  onStep: (direction) => _step(day, direction),
                  onSelectDay: _openDay,
                ),
                SizedBox(height: space.space3),
                Center(
                  child: Text(
                    showsWeek
                        ? planWeekLabel(monday, today)
                        : planDayLabel(day, today),
                    key: const Key('plan-date-label'),
                    style: text.rowTitle.copyWith(color: colors.ink),
                  ),
                ),
                if (isToday) ...[
                  SizedBox(height: space.space2),
                  const PlanNextUpCard(),
                ],
                SizedBox(height: space.space3),
                Expanded(
                  child: PageView(
                    controller: _pages,
                    onPageChanged: (index) => setState(() => _segment = index),
                    children: [
                      PlanDayView(
                        day: day,
                        today: today,
                        onAdd: () => _openSheet(day),
                        onEdit: (occurrence) => _edit(occurrence, day),
                      ),
                      PlanWeekView(
                        monday: monday,
                        today: today,
                        onSelectDay: _openDay,
                        onEdit: (occurrence) => _edit(occurrence, day),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        Positioned(
          right: space.space5,
          bottom:
              EmptyTabScaffold.navBarReserve -
              OrbitNavBarReserve.inset +
              OrbitNavBarReserve.gap,
          child: AddFab(
            color: colors.train,
            label: 'Add plan entry',
            onPressed: () => _openSheet(day),
          ),
        ),
      ],
    );
  }
}

/// Month label and "Plan" title on the left, Day/Week toggle on the right.
class _PlanHeader extends StatelessWidget {
  const _PlanHeader({
    required this.day,
    required this.isToday,
    required this.segment,
    required this.position,
    required this.onToday,
    required this.onSegment,
  });

  final String day;
  final bool isToday;
  final int segment;
  final double? position;
  final VoidCallback onToday;
  final ValueChanged<int> onSegment;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      planMonthYear(day),
                      key: const Key('plan-month'),
                      style: text.bodyStrong.copyWith(color: colors.muted),
                    ),
                  ),
                  if (!isToday)
                    TextButton(
                      key: const Key('plan-today'),
                      onPressed: onToday,
                      child: const Text('Today'),
                    ),
                ],
              ),
              SizedBox(height: space.space1),
              Text('Plan', style: text.tabTitle.copyWith(color: colors.ink)),
            ],
          ),
        ),
        SizedBox(
          width: _toggleWidth,
          child: SegmentedSelector(
            segments: const [
              OrbitSegment(label: 'Day'),
              OrbitSegment(label: 'Week'),
            ],
            selectedIndex: segment,
            position: position,
            accentColor: colors.train,
            onSelected: onSegment,
          ),
        ),
      ],
    );
  }
}

/// Prev arrow | seven day cells | next arrow, for the week holding [day].
/// The arrows step a day in Day view and a week in Week view.
class _WeekStrip extends ConsumerWidget {
  const _WeekStrip({
    required this.day,
    required this.today,
    required this.monday,
    required this.showsWeek,
    required this.onStep,
    required this.onSelectDay,
  });

  final String day;
  final String today;
  final String monday;
  final bool showsWeek;
  final ValueChanged<int> onStep;
  final ValueChanged<String> onSelectDay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final space = context.orbitSpace;
    final unit = showsWeek ? 'week' : 'day';
    final busy = {
      for (final occurrence
          in ref.watch(weekPlanProvider(monday)).value ?? const [])
        occurrence.day,
    };
    final days = weekDayKeys(monday);

    return Row(
      children: [
        _StripArrow(
          key: const Key('plan-prev'),
          icon: LucideIcons.chevronLeft,
          tooltip: 'Previous $unit',
          onPressed: () => onStep(-1),
        ),
        SizedBox(width: space.space1),
        for (var i = 0; i < days.length; i++) ...[
          if (i > 0) SizedBox(width: space.space1),
          Expanded(
            child: _DayCell(
              day: days[i],
              selected: days[i] == day,
              isToday: days[i] == today,
              hasItems: busy.contains(days[i]),
              onTap: () => onSelectDay(days[i]),
            ),
          ),
        ],
        SizedBox(width: space.space1),
        _StripArrow(
          key: const Key('plan-next'),
          icon: LucideIcons.chevronRight,
          tooltip: 'Next $unit',
          onPressed: () => onStep(1),
        ),
      ],
    );
  }
}

class _StripArrow extends StatelessWidget {
  const _StripArrow({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    super.key,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;

    return IconButton(
      tooltip: tooltip,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(
        width: _arrowWidth,
        height: _stripHeight,
      ),
      icon: Icon(icon, size: _arrowIcon, color: colors.muted),
      onPressed: onPressed,
    );
  }
}

/// One day in the strip: weekday letter, number, and a dot when it has items.
/// Selected = accent fill; today (when not selected) = ink outline.
class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.selected,
    required this.isToday,
    required this.hasItems,
    required this.onTap,
  });

  final String day;
  final bool selected;
  final bool isToday;
  final bool hasItems;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    final foreground = selected ? colors.onAccent : colors.ink;
    final shape = orbitShape(
      radius.card,
      side: isToday && !selected
          ? BorderSide(color: colors.ink, width: _todayBorder)
          : null,
    );

    return Material(
      key: Key('plan-strip-$day'),
      color: selected ? colors.accent : colors.surface,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        customBorder: shape,
        onTap: onTap,
        child: SizedBox(
          height: _stripHeight,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                planWeekdayLetters[weekdayOf(day) - 1],
                style: text.small.copyWith(
                  color: selected ? colors.onAccent : colors.muted,
                ),
              ),
              SizedBox(height: space.space1),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  planDayNumber(day),
                  style: text.cardTitle.copyWith(
                    fontWeight: FontWeight.w800,
                    color: foreground,
                  ),
                ),
              ),
              SizedBox(height: space.space1),
              Container(
                width: _dotSize,
                height: _dotSize,
                decoration: BoxDecoration(
                  color: hasItems
                      ? (selected ? colors.onAccent : colors.muted)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(_dotSize / 2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
