import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/theme/orbit_sizes.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/time/day_key.dart';
import '../../../core/time/kathmandu_day.dart';
import '../../../core/utils/local_clock.dart';
import '../../../core/widgets/orbit_sheet.dart';
import '../../../core/widgets/orbit_snackbar.dart';
import '../../../core/widgets/segmented_selector.dart';
import '../../plan/ui/plan_format.dart';
import '../data/calendar_bridge.dart';
import '../data/calendar_sync_service.dart';
import '../engine/sync_engine.dart' show SyncDirection;
import '../providers/calendar_sync_providers.dart';

/// Settings -> Plan -> "Calendar sync" section (task 45): the on/off
/// switch, the writable-calendar picker, "Sync now" and the last-sync
/// line. All state lives in `app_settings`; the switch requests the
/// calendar permissions only when the user turns sync on.
class CalendarSyncSection extends ConsumerWidget {
  const CalendarSyncSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final ui = ref.watch(calendarSyncUiProvider).value;
    final enabled = ui?.enabled ?? false;
    final calendarId = ui?.calendarId;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(bottom: space.space2, top: space.space2),
          child: Text(
            'Calendar sync',
            style: text.caption.copyWith(color: colors.muted),
          ),
        ),
        Material(
          color: colors.surface,
          borderRadius: BorderRadius.circular(context.orbitRadius.radiusMd),
          child: Column(
            children: [
              _SyncSwitchRow(enabled: enabled),
              if (enabled) ...[
                Container(height: OrbitSizes.hairline, color: colors.line),
                _CalendarPickerRow(calendarId: calendarId),
                Container(height: OrbitSizes.hairline, color: colors.line),
                _DirectionRow(direction: ui?.direction),
                Container(height: OrbitSizes.hairline, color: colors.line),
                _SyncNowRow(ui: ui),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _SyncSwitchRow extends ConsumerWidget {
  const _SyncSwitchRow({required this.enabled});

  final bool enabled;

  Future<void> _toggle(BuildContext context, WidgetRef ref, bool on) async {
    final service = ref.read(calendarSyncServiceProvider);
    if (!on) {
      await service.setEnabled(false);
      return;
    }
    final result = await service.setEnabled(true);
    if (!context.mounted) return;
    if (!result.ok) {
      if (result.failure == EnableFailure.noCalendar) {
        await _pickCalendar(context, ref);
      } else {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        showOrbitSnackBar(
          context,
          'Calendar permission needed to sync',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: space.space4,
        vertical: space.space3,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Calendar sync',
                  style: text.rowTitle.copyWith(color: colors.ink),
                ),
                SizedBox(height: space.space1 / 2),
                Text(
                  'Sync your plan with a Google calendar',
                  style: text.caption.copyWith(color: colors.muted),
                ),
              ],
            ),
          ),
          Switch(
            key: const Key('calendar-sync-switch'),
            value: enabled,
            onChanged: (v) => _toggle(context, ref, v),
          ),
        ],
      ),
    );
  }
}

class _CalendarPickerRow extends ConsumerWidget {
  const _CalendarPickerRow({required this.calendarId});

  final int? calendarId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    return InkWell(
      key: const Key('calendar-sync-pick'),
      onTap: () => _pickCalendar(context, ref),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: space.space4,
          vertical: space.space3,
        ),
        child: Row(
          children: [
            Icon(
              LucideIcons.calendar,
              size: OrbitSizes.iconMedium,
              color: colors.train,
            ),
            SizedBox(width: space.space3),
            Expanded(
              child: FutureBuilder<List<CalCalendar>>(
                future: ref.read(calendarSyncServiceProvider).calendars(),
                builder: (context, snap) {
                  final calendars = snap.data ?? const <CalCalendar>[];
                  final selected = calendars
                      .where((c) => c.id == calendarId)
                      .firstOrNull;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        selected == null
                            ? 'Choose a calendar'
                            : selected.displayName,
                        style: text.rowTitle.copyWith(color: colors.ink),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (selected != null)
                        Text(
                          selected.accountName,
                          style: text.caption.copyWith(color: colors.muted),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  );
                },
              ),
            ),
            Icon(
              LucideIcons.chevronRight,
              size: OrbitSizes.iconSmall,
              color: colors.muted,
            ),
          ],
        ),
      ),
    );
  }
}

/// Direction picker under the calendar row: Two-way (default),
/// Send only, Fetch only. Stored as `calendarSync.direction`.
class _DirectionRow extends ConsumerWidget {
  const _DirectionRow({required this.direction});

  /// Raw setting value; null/unknown selects Two-way.
  final String? direction;

  static const _directions = [
    SyncDirection.both,
    SyncDirection.send,
    SyncDirection.fetch,
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final space = context.orbitSpace;
    final selectedIndex = switch (direction) {
      'send' => 1,
      'fetch' => 2,
      _ => 0,
    };
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: space.space4,
        vertical: space.space3,
      ),
      child: SegmentedSelector(
        key: const Key('calendar-sync-direction'),
        segments: const [
          OrbitSegment(label: 'Two-way'),
          OrbitSegment(label: 'Send only'),
          OrbitSegment(label: 'Fetch only'),
        ],
        selectedIndex: selectedIndex,
        accentColor: colors.train,
        onSelected: (i) => ref
            .read(calendarSyncServiceProvider)
            .setDirection(_directions[i]),
      ),
    );
  }
}

class _SyncNowRow extends ConsumerWidget {
  const _SyncNowRow({required this.ui});

  final CalendarSyncUi? ui;

  Future<void> _syncNow(BuildContext context, WidgetRef ref) async {
    final summary = await ref.read(calendarSyncServiceProvider).syncNow();
    if (!context.mounted || summary == null) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    showOrbitSnackBar(
      context,
      summary.permissionDenied
          ? 'Calendar permission needed to sync'
          : summary.resultLine,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final lastSyncMs = ui?.lastSyncMs;
    final lastResult = ui?.lastResult;

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: space.space4,
        vertical: space.space3,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            key: const Key('calendar-sync-now'),
            onTap: () => _syncNow(context, ref),
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: space.space1),
              child: Row(
                children: [
                  Icon(
                    LucideIcons.refreshCw,
                    size: OrbitSizes.iconMedium,
                    color: colors.train,
                  ),
                  SizedBox(width: space.space3),
                  Text(
                    'Sync now',
                    style: text.rowTitle.copyWith(color: colors.ink),
                  ),
                ],
              ),
            ),
          ),
          if (lastSyncMs != null || (lastResult != null && lastResult.isNotEmpty))
            Padding(
              padding: EdgeInsets.only(
                top: space.space1,
                left: space.space6 + space.space3,
              ),
              child: Text(
                [
                  if (lastSyncMs != null)
                    _lastSyncLabel(lastSyncMs, ref.watch(dayKeyProvider)),
                  if (lastResult != null && lastResult.isNotEmpty) lastResult,
                ].join(' · '),
                style: text.caption.copyWith(color: colors.muted),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
      ),
    );
  }

  /// "Today 14:32" / "12 Dec 09:05" in Kathmandu time.
  static String _lastSyncLabel(int utcMs, String todayKey) {
    final instant = DateTime.fromMillisecondsSinceEpoch(utcMs, isUtc: true);
    final wall = orbitNow(instant);
    final hm =
        '${wall.hour.toString().padLeft(2, '0')}:'
        '${wall.minute.toString().padLeft(2, '0')}';
    final day = KathmanduDay.dayKey(instant);
    if (day == todayKey) return 'Today $hm';
    return '${planShortDate(day, todayKey)} $hm';
  }
}

/// The writable-calendar picker sheet.
Future<void> _pickCalendar(BuildContext context, WidgetRef ref) async {
  final service = ref.read(calendarSyncServiceProvider);
  final calendars = await service.calendars();
  if (!context.mounted) return;
  if (calendars.isEmpty) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    showOrbitSnackBar(context, 'No writable calendars found');
    return;
  }
  final picked = await showOrbitSheet<int>(
    context,
    builder: (sheetContext) {
      final colors = sheetContext.orbitColors;
      final text = sheetContext.orbitText;
      final space = sheetContext.orbitSpace;
      return SafeArea(
        child: Padding(
          padding: EdgeInsets.all(space.space5),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Sync to calendar',
                style: text.screenTitle.copyWith(color: colors.ink),
              ),
              SizedBox(height: space.space3),
              for (final cal in calendars)
                InkWell(
                  key: Key('calendar-option-${cal.id}'),
                  onTap: () => Navigator.of(sheetContext).pop(cal.id),
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: space.space2),
                    child: Row(
                      children: [
                        Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            color: Color(
                              cal.color == 0 ? 0xFF888888 : cal.color,
                            ),
                            shape: BoxShape.circle,
                          ),
                        ),
                        SizedBox(width: space.space3),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                cal.displayName,
                                style: text.rowTitle.copyWith(color: colors.ink),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                cal.accountName,
                                style: text.caption.copyWith(color: colors.muted),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
  if (picked == null || !context.mounted) return;
  await service.selectCalendar(picked);
}
