import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/db/app_database.dart';
import '../../../core/prefs/prefs_providers.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/theme/orbit_sizes.dart';
import '../../../core/time/week_start.dart';
import '../../../core/widgets/add_fab.dart';
import '../../../core/widgets/segmented_selector.dart';
import '../../shell/empty_tab_scaffold.dart';
import '../providers/plan_providers.dart';
import 'plan_calendar_sheet.dart';
import 'plan_day_strip.dart';
import 'plan_format.dart';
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

/// Days shown on either side of the strip anchor (43 chips, ~6 weeks).
const int _stripRadius = 21;

class _PlanScreenState extends ConsumerState<PlanScreen> {
  /// Selected day key; null = today (so it follows the clock).
  String? _day;

  /// Day the strip window is centred on; null = today. Only moves when the
  /// selection lands outside the current window, so scrolling through the
  /// strip never shifts the chips under the finger.
  String? _stripAnchor;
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

  /// Whether [day] sits outside the +/-[_stripRadius] window around [anchor].
  static bool _outsideWindow(String day, String anchor) =>
      day.compareTo(addDays(anchor, -_stripRadius)) < 0 ||
      day.compareTo(addDays(anchor, _stripRadius)) > 0;

  /// Sets the selected day and shows Day view (week card or sheet result).
  void _openDay(String day) {
    final today = ref.read(planTodayProvider);
    final anchor = _stripAnchor ?? today;
    setState(() {
      _day = day;
      _segment = 0;
      if (_outsideWindow(day, anchor)) _stripAnchor = day;
    });
    if (_pages.hasClients) _pages.jumpToPage(0);
  }

  /// Strip chip tap: selects the day without leaving the current segment
  /// (Day or Week). A second tap on the already-selected chip opens the
  /// month calendar instead.
  void _stripTap(String day) {
    final today = ref.read(planTodayProvider);
    if (day == (_day ?? today)) {
      _openCalendar();
      return;
    }
    final anchor = _stripAnchor ?? today;
    setState(() {
      _day = day;
      if (_outsideWindow(day, anchor)) _stripAnchor = day;
    });
  }

  /// The month calendar sheet for the selected day's month. "Jump to
  /// today" and "Open this day" come back as a day key to select.
  Future<void> _openCalendar() async {
    final today = ref.read(planTodayProvider);
    final selected = _day ?? today;
    final day = await PlanCalendarSheet.show(
      context,
      selectedDay: selected,
      today: today,
    );
    if (day != null && mounted) _openDay(day);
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
    final space = context.orbitSpace;
    final today = ref.watch(planTodayProvider);
    final day = _day ?? today;
    final firstWeekday = ref.watch(weekStartWeekdayProvider);
    // The week's first day anchors week view and its provider — it sits
    // inside the week for every Week starts choice.
    final weekAnchor = startOfWeekKey(day, firstWeekday);
    // The strip window centres on _stripAnchor (default today) and recentres
    // only when the selection lands outside it.
    var anchor = _stripAnchor ?? today;
    if (_outsideWindow(day, anchor)) anchor = day;
    final stripDays = [
      for (var i = -_stripRadius; i <= _stripRadius; i++) addDays(anchor, i),
    ];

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
                  segment: _segment,
                  position: _pages.hasClients ? _pages.page : null,
                  onOpenCalendar: _openCalendar,
                  onSegment: _selectSegment,
                ),
                SizedBox(height: space.space3),
                PlanDayStrip(
                  days: stripDays,
                  selected: day,
                  today: today,
                  onSelect: _stripTap,
                ),
                SizedBox(height: space.space3),
                Expanded(
                  child: PageView(
                    controller: _pages,
                    onPageChanged: (index) => setState(() => _segment = index),
                    children: [
                      PlanDayView(
                        day: day,
                        today: today,
                        onEdit: (occurrence) => _edit(occurrence, day),
                      ),
                      PlanWeekView(
                        weekAnchor: weekAnchor,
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

/// Month label (opens the month calendar) and "Plan" title on the left,
/// Day/Week toggle on the right.
class _PlanHeader extends StatelessWidget {
  const _PlanHeader({
    required this.day,
    required this.segment,
    required this.position,
    required this.onOpenCalendar,
    required this.onSegment,
  });

  final String day;
  final int segment;
  final double? position;
  final VoidCallback onOpenCalendar;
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
              InkWell(
                key: const Key('plan-month'),
                onTap: onOpenCalendar,
                borderRadius: BorderRadius.circular(context.orbitRadius.card),
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: space.space1),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          planMonthYear(day),
                          style: text.bodyStrong.copyWith(
                            color: colors.muted,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      SizedBox(width: space.space1),
                      Icon(
                        LucideIcons.chevronDown,
                        size: OrbitSizes.iconSmall,
                        color: colors.muted,
                      ),
                    ],
                  ),
                ),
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
