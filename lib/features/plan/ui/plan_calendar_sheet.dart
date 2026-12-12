import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/prefs/prefs_providers.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/theme/orbit_sizes.dart';
import '../../../core/widgets/orbit_sheet.dart';
import '../providers/plan_providers.dart';
import 'plan_format.dart';

/// Month calendar sheet for the Plan tab: month arrows, a dot on days that
/// have items, an ink ring on today, and "Jump to today". Tapping a date
/// shows a preview card with "Open this day" (PART 3 of task 41).
///
/// Pops with the day key to open ('YYYY-MM-DD'), or null when dismissed.
class PlanCalendarSheet extends ConsumerStatefulWidget {
  const PlanCalendarSheet({
    required this.selectedDay,
    required this.today,
    super.key,
  });

  /// The day the strip has selected — highlighted in the grid and used as
  /// the opening month.
  final String selectedDay;

  /// Today's day key — gets the ink ring.
  final String today;

  static Future<String?> show(
    BuildContext context, {
    required String selectedDay,
    required String today,
  }) {
    return showOrbitSheet<String>(
      context,
      builder: (_) =>
          PlanCalendarSheet(selectedDay: selectedDay, today: today),
    );
  }

  @override
  ConsumerState<PlanCalendarSheet> createState() => _PlanCalendarSheetState();
}

class _PlanCalendarSheetState extends ConsumerState<PlanCalendarSheet> {
  late String _month = planMonthKeyOfDay(widget.selectedDay);

  void _shiftMonth(int delta) {
    setState(() => _month = planShiftMonthKey(_month, delta));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final firstWeekday = ref.watch(weekStartWeekdayProvider);
    final rangeKey =
        '${planMonthStartKey(_month)}|${planMonthEndKey(_month)}';
    final byDay = ref.watch(planRangeProvider(rangeKey)).value;
    final cells = planMonthGrid(_month, firstWeekday: firstWeekday);

    return Padding(
      padding: EdgeInsets.only(
        left: space.space5,
        right: space.space5,
        bottom: MediaQuery.viewInsetsOf(context).bottom + space.space6,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Padding(
              padding: EdgeInsets.only(
                top: space.space3,
                bottom: space.space2,
              ),
              child: Container(
                width: OrbitSizes.sheetHandleWidth,
                height: OrbitSizes.sheetHandleHeight,
                decoration: BoxDecoration(
                  color: colors.line,
                  borderRadius: BorderRadius.circular(
                    OrbitSizes.sheetHandleHeight / 2,
                  ),
                ),
              ),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  planMonthTitle(_month),
                  key: const Key('plan-cal-title'),
                  style: text.sheetTitle.copyWith(color: colors.ink),
                ),
              ),
              _MonthArrow(
                key: const Key('plan-cal-prev'),
                icon: LucideIcons.chevronLeft,
                tooltip: 'Previous month',
                onPressed: () => _shiftMonth(-1),
              ),
              SizedBox(width: space.space1),
              _MonthArrow(
                key: const Key('plan-cal-next'),
                icon: LucideIcons.chevronRight,
                tooltip: 'Next month',
                onPressed: () => _shiftMonth(1),
              ),
            ],
          ),
          SizedBox(height: space.space3),
          Row(
            children: [
              for (final letter in planWeekdayLetters) ...[
                Expanded(
                  child: Center(
                    child: Text(
                      letter,
                      style: text.small.copyWith(color: colors.text3),
                    ),
                  ),
                ),
              ],
            ],
          ),
          SizedBox(height: space.space2),
          for (var row = 0; row < cells.length ~/ 7; row++) ...[
            Row(
              children: [
                for (var col = 0; col < 7; col++)
                  Expanded(
                    child: _CalCell(
                      day: cells[row * 7 + col],
                      selected: cells[row * 7 + col] == widget.selectedDay,
                      isToday: cells[row * 7 + col] == widget.today,
                      hasItems:
                          (byDay?[cells[row * 7 + col]] ?? const [])
                              .isNotEmpty,
                    ),
                  ),
              ],
            ),
            SizedBox(height: space.space1),
          ],
          SizedBox(height: space.space2),
          Material(
            color: colors.surface2,
            shape: orbitShape(radius.card),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: const Key('plan-cal-today'),
              onTap: () => Navigator.of(context).pop(widget.today),
              child: SizedBox(
                height: OrbitSizes.controlCompact,
                child: Center(
                  child: Text(
                    'Jump to today',
                    style: text.label.copyWith(
                      color: colors.ink,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MonthArrow extends StatelessWidget {
  const _MonthArrow({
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
    final radius = context.orbitRadius;

    return Material(
      color: colors.surface2,
      shape: orbitShape(radius.segTrack),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: SizedBox(
          width: OrbitSizes.controlCompact,
          height: OrbitSizes.controlCompact,
          child: Icon(icon, size: OrbitSizes.iconMedium, color: colors.ink),
        ),
      ),
    );
  }
}

/// One calendar cell: day number plus a busy dot. Selected = accent fill,
/// today = ink ring. Null [day] is out-of-month padding.
class _CalCell extends StatelessWidget {
  const _CalCell({
    required this.day,
    required this.selected,
    required this.isToday,
    required this.hasItems,
  });

  final String? day;
  final bool selected;
  final bool isToday;
  final bool hasItems;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    final padding = EdgeInsets.all(space.space1 / 2);
    if (day == null) {
      return Padding(
        padding: padding,
        child: const SizedBox(height: OrbitSizes.planCalendarCellHeight),
      );
    }

    final foreground = selected ? colors.onAccent : colors.ink;
    final shape = orbitShape(
      radius.card,
      side: isToday && !selected
          ? BorderSide(color: colors.ink, width: _todayBorder)
          : null,
    );

    return Padding(
      padding: padding,
      child: Container(
        height: OrbitSizes.planCalendarCellHeight,
        decoration: ShapeDecoration(
          color: selected ? colors.accent : Colors.transparent,
          shape: shape,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              planDayNumber(day!),
              style: text.bodyStrong.copyWith(
                fontWeight: FontWeight.w700,
                color: foreground,
              ),
            ),
            SizedBox(height: space.space1 / 2),
            Container(
              width: OrbitSizes.planDotSize,
              height: OrbitSizes.planDotSize,
              decoration: BoxDecoration(
                color: hasItems
                    ? (selected ? colors.onAccent : colors.text3)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(
                  OrbitSizes.planDotSize / 2,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

const double _todayBorder = 1.5;
