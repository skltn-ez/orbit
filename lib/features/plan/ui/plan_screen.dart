import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/add_fab.dart';
import '../../../core/widgets/orbit_card.dart';
import '../../../core/widgets/segment_pager.dart';
import '../../../core/widgets/segmented_selector.dart';
import '../../shell/empty_tab_scaffold.dart';
import '../providers/plan_providers.dart';
import 'plan_day_view.dart';
import 'plan_format.dart';
import 'plan_item_sheet.dart';
import 'plan_week_view.dart';

/// Plan — classes, training and one-off events on a real calendar. Blue
/// `train` owns the tab; coral `alert` appears only for overlap warnings and
/// delete.
class PlanScreen extends ConsumerStatefulWidget {
  const PlanScreen({super.key});

  @override
  ConsumerState<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends ConsumerState<PlanScreen> {
  /// Selected day key; null = today (so it follows the clock).
  String? _day;
  int _segment = 0;

  /// Bumped when a day is opened programmatically, so [SegmentPager] can be
  /// recreated on the Day segment (it only takes an `initialIndex`).
  int _pagerEpoch = 0;

  void _openDay(String day) {
    setState(() {
      _day = day;
      _segment = 0;
      _pagerEpoch++;
    });
  }

  void _openSheet(String day, {PlanItem? item, PlanEvent? event}) async {
    final result = await PlanItemSheet.show(
      context,
      day: day,
      item: item,
      event: event,
    );
    if (!mounted || result == null) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(result.message),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => result.undo(),
        ),
      ),
    );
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
                Text(
                  'Plan',
                  style: text.screenTitle.copyWith(color: colors.ink),
                ),
                SizedBox(height: space.space2),
                Row(
                  children: [
                    IconButton(
                      key: const Key('plan-prev'),
                      icon: Icon(
                        Icons.chevron_left,
                        color: colors.ink,
                      ),
                      onPressed: () => setState(
                        () => _day = addDays(day, showsWeek ? -7 : -1),
                      ),
                    ),
                    Expanded(
                      child: Center(
                        child: Text(
                          showsWeek
                              ? planWeekLabel(monday, today)
                              : planDayLabel(day, today),
                          key: const Key('plan-date-label'),
                          style: text.rowTitle.copyWith(color: colors.ink),
                        ),
                      ),
                    ),
                    IconButton(
                      key: const Key('plan-next'),
                      icon: Icon(
                        Icons.chevron_right,
                        color: colors.ink,
                      ),
                      onPressed: () => setState(
                        () => _day = addDays(day, showsWeek ? 7 : 1),
                      ),
                    ),
                    if (!isToday)
                      TextButton(
                        key: const Key('plan-today'),
                        onPressed: () => setState(() => _day = null),
                        child: const Text('Today'),
                      ),
                  ],
                ),
                if (isToday) ...[
                  SizedBox(height: space.space2),
                  const _NextUpCard(),
                ],
                SizedBox(height: space.space3),
                Expanded(
                  child: SegmentPager(
                    key: ValueKey('plan-pager-$_pagerEpoch'),
                    initialIndex: _segment,
                    accentColor: colors.train,
                    segments: const [
                      OrbitSegment(label: 'Day'),
                      OrbitSegment(label: 'Week'),
                    ],
                    onPageChanged: (index) =>
                        setState(() => _segment = index),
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

/// "Next up" card — today only, above the segments.
class _NextUpCard extends ConsumerWidget {
  const _NextUpCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final nextAsync = ref.watch(nextUpProvider);

    final next = nextAsync.value;
    final label = nextAsync.hasValue
        ? (next == null
              ? 'Nothing left today'
              : 'Next up · ${next.name} ${formatMinutes(next.startMinute)}')
        : 'Next up · …';

    return OrbitCard(
      key: const Key('plan-next-up'),
      child: Row(
        children: [
          Icon(Icons.schedule, size: 18, color: colors.train),
          SizedBox(width: space.space2),
          Expanded(
            child: Text(
              label,
              style: text.body.copyWith(color: colors.ink),
            ),
          ),
        ],
      ),
    );
  }
}
