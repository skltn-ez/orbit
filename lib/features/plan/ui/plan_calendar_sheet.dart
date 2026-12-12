import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/haptics.dart';
import '../../../core/prefs/prefs_providers.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/theme/orbit_sizes.dart';
import '../../../core/widgets/orbit_glyph.dart';
import '../../../core/widgets/orbit_sheet.dart';
import '../providers/plan_providers.dart';
import 'plan_format.dart';

/// Month calendar sheet for the Plan tab: month arrows, a dot on days that
/// have items, an ink ring on today, a preview card for the tapped date
/// with "Open this day", and "Jump to today".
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

  /// The date whose preview card is showing; null until a cell is tapped.
  String? _picked;

  void _shiftMonth(int delta) {
    unawaited(orbitHaptic(ref, HapticFeedback.selectionClick));
    setState(() => _month = planShiftMonthKey(_month, delta));
  }

  void _pickDate(String day) {
    unawaited(orbitHaptic(ref, HapticFeedback.selectionClick));
    setState(() => _picked = day);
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
                      picked: cells[row * 7 + col] == _picked,
                      isToday: cells[row * 7 + col] == widget.today,
                      today: widget.today,
                      hasItems:
                          (byDay?[cells[row * 7 + col]] ?? const [])
                              .isNotEmpty,
                      onTap: cells[row * 7 + col] == null
                          ? null
                          : () => _pickDate(cells[row * 7 + col]!),
                    ),
                  ),
              ],
            ),
            SizedBox(height: space.space1),
          ],
          if (_picked != null) ...[
            SizedBox(height: space.space2),
            _DayPreview(day: _picked!, today: widget.today),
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
/// the tapped date = muted ring, today = ink ring. Null [day] is
/// out-of-month padding.
class _CalCell extends StatelessWidget {
  const _CalCell({
    required this.day,
    required this.selected,
    required this.picked,
    required this.isToday,
    required this.today,
    required this.hasItems,
    required this.onTap,
  });

  final String? day;
  final bool selected;
  final bool picked;
  final bool isToday;
  final String today;
  final bool hasItems;
  final VoidCallback? onTap;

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
    final BorderSide? ring = selected
        ? null
        : picked
        ? BorderSide(color: colors.muted, width: _pickedBorder)
        : isToday
        ? BorderSide(color: colors.ink, width: _todayBorder)
        : null;
    final shape = orbitShape(radius.card, side: ring);

    return Padding(
      padding: padding,
      child: Semantics(
        button: true,
        selected: selected,
        label: planLongDate(day!, today),
        child: Material(
          key: Key('plan-cal-day-$day'),
          color: selected ? colors.accent : Colors.transparent,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              height: OrbitSizes.planCalendarCellHeight,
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
                    key: Key('plan-cal-dot-$day'),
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
          ),
        ),
      ),
    );
  }
}

const double _todayBorder = 1.5;
const double _pickedBorder = 2;

/// The preview card under the grid for the tapped date: day title, item
/// count, each item's time / title / kind / place — or the free-day line.
/// "Open this day" pops with the day key so the screen can select it.
class _DayPreview extends ConsumerWidget {
  const _DayPreview({required this.day, required this.today});

  final String day;
  final String today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final dayAsync = ref.watch(dayPlanProvider(day));

    return Container(
      key: const Key('plan-cal-preview'),
      padding: EdgeInsets.symmetric(
        horizontal: space.space4 - space.space1 / 2,
        vertical: space.space3 + space.space1 / 2,
      ),
      decoration: ShapeDecoration(
        color: colors.surface,
        shape: orbitShape(radius.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  planLongDate(day, today),
                  style: text.rowTitle.copyWith(
                    color: colors.ink,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              dayAsync.maybeWhen(
                data: (plan) => Text(
                  planItemCount(plan.occurrences.length),
                  style: text.labelS.copyWith(color: colors.muted),
                ),
                orElse: () => const SizedBox.shrink(),
              ),
            ],
          ),
          SizedBox(height: space.space2),
          dayAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(OrbitSizes.loadingInset / 2),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (e, _) => Text(
              '$e',
              style: text.caption.copyWith(color: colors.muted),
            ),
            data: (plan) {
              final occurrences = plan.occurrences;
              if (occurrences.isEmpty) {
                return Text(
                  'Nothing planned. A free day.',
                  key: const Key('plan-cal-free'),
                  style: text.label.copyWith(
                    color: colors.text3,
                    fontWeight: FontWeight.w600,
                  ),
                );
              }
              return Column(
                children: [
                  for (final occurrence in occurrences) ...[
                    _PreviewItem(occurrence: occurrence),
                    SizedBox(height: space.space2),
                  ],
                ],
              );
            },
          ),
          SizedBox(height: space.space2),
          Material(
            color: colors.accent,
            shape: orbitShape(radius.segTrack),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: const Key('plan-cal-open'),
              onTap: () => Navigator.of(context).pop(day),
              child: SizedBox(
                height: OrbitSizes.controlSmall,
                child: Center(
                  child: Text(
                    'Open this day',
                    style: text.label.copyWith(
                      color: colors.onAccent,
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

/// One occurrence inside the preview: start time, a divider bar, then the
/// name over "Kind · place".
class _PreviewItem extends ConsumerWidget {
  const _PreviewItem({required this.occurrence});

  final PlanOccurrence occurrence;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final place = occurrence.location;
    final emoji = ref.watch(
      planKindEmojiForProvider(planKindKeyOf(occurrence.kind)),
    );
    final sub = place == null || place.isEmpty
        ? planKindLabel(occurrence.kind)
        : '${planKindLabel(occurrence.kind)} · $place';

    return Row(
      children: [
        SizedBox(
          width: OrbitSizes.planPreviewTimeWidth,
          child: Text(
            formatMinutes(occurrence.startMinute),
            style: text.labelS.copyWith(
              color: colors.muted,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        SizedBox(width: space.space2 + space.space1 / 2),
        Container(
          width: OrbitSizes.planPreviewDividerWidth,
          height: OrbitSizes.planPreviewDividerHeight,
          decoration: BoxDecoration(
            color: colors.line,
            borderRadius: BorderRadius.circular(
              OrbitSizes.planPreviewDividerWidth,
            ),
          ),
        ),
        SizedBox(width: space.space2 + space.space1 / 2),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  if (emoji != null) ...[
                    OrbitGlyph(
                      icon: emoji,
                      fallback: LucideIcons.square,
                      size: 12,
                    ),
                    SizedBox(width: space.space1),
                  ],
                  Expanded(
                    child: Text(
                      occurrence.name,
                      style: text.bodyStrong.copyWith(
                        color: colors.ink,
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              Text(
                sub,
                style: text.small.copyWith(
                  color: colors.text3,
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
