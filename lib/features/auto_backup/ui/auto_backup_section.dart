import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/theme/orbit_theme.dart';
import '../../../core/time/day_key.dart';
import '../../../core/time/kathmandu_day.dart';
import '../../../core/utils/local_clock.dart';
import '../../../core/widgets/orbit_snackbar.dart';
import '../../plan/ui/plan_format.dart';
import '../providers/auto_backup_providers.dart';

/// Backup sheet -> "Automatic backup" section (task 53): the on/off
/// switch, the picked-folder row and the last-run status line. All
/// state lives in `app_settings`; turning the switch on with no folder
/// opens the SAF picker first and a cancel leaves it off.
class AutoBackupSection extends ConsumerWidget {
  const AutoBackupSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final ui = ref.watch(autoBackupUiProvider).value;
    final enabled = ui?.enabled ?? false;
    final serviceReady = ref.watch(autoBackupServiceProvider) != null;
    final hasFolder = (ui?.treeUri ?? '').isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(bottom: space.space2, top: space.space2),
          child: Text(
            'Automatic backup',
            style: text.caption.copyWith(color: colors.muted),
          ),
        ),
        Material(
          color: colors.surface,
          borderRadius: BorderRadius.circular(context.orbitRadius.radiusMd),
          child: Column(
            children: [
              _AutoSwitchRow(
                enabled: enabled,
                serviceReady: serviceReady,
              ),
              Container(height: 1, color: colors.line),
              _FolderRow(hasFolder: hasFolder, folderName: ui?.folderName),
              Container(height: 1, color: colors.line),
              _StatusRow(ui: ui),
            ],
          ),
        ),
      ],
    );
  }
}

class _AutoSwitchRow extends ConsumerWidget {
  const _AutoSwitchRow({required this.enabled, required this.serviceReady});

  final bool enabled;
  final bool serviceReady;

  Future<void> _toggle(BuildContext context, WidgetRef ref, bool on) async {
    final service = ref.read(autoBackupServiceProvider);
    if (service == null) return;
    if (!on) {
      await service.setEnabled(false);
      return;
    }
    final ui = ref.read(autoBackupUiProvider).value;
    if ((ui?.treeUri ?? '').isEmpty) {
      // No folder yet: pick first; a cancelled picker leaves it off.
      final folder = await service.chooseFolder();
      if (folder == null || !context.mounted) return;
    }
    await service.setEnabled(true);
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
                  'Automatic backup',
                  style: text.rowTitle.copyWith(color: colors.ink),
                ),
                SizedBox(height: space.space1 / 2),
                Text(
                  'Daily copy to a folder you pick',
                  style: text.caption.copyWith(color: colors.muted),
                ),
              ],
            ),
          ),
          Switch(
            key: const Key('auto-backup-switch'),
            value: enabled,
            onChanged: serviceReady
                ? (v) => _toggle(context, ref, v)
                : null,
          ),
        ],
      ),
    );
  }
}

class _FolderRow extends ConsumerWidget {
  const _FolderRow({required this.hasFolder, this.folderName});

  final bool hasFolder;
  final String? folderName;

  Future<void> _pick(BuildContext context, WidgetRef ref) async {
    final service = ref.read(autoBackupServiceProvider);
    if (service == null) return;
    final folder = await service.chooseFolder();
    if (folder == null || !context.mounted) return;
    final ui = ref.read(autoBackupUiProvider).value;
    if (ui?.enabled ?? false) {
      // A new folder is due immediately — the 20 h rule still applies,
      // so a recent backup in the old folder does not force a rewrite.
      unawaited(service.runIfDue());
    }
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    showOrbitSnackBar(context, 'Backup folder updated');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    return InkWell(
      key: const Key('auto-backup-folder'),
      onTap: () => _pick(context, ref),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: space.space4,
          vertical: space.space3,
        ),
        child: Row(
          children: [
            Icon(LucideIcons.folder, size: 18, color: colors.muted),
            SizedBox(width: space.space3),
            Expanded(
              child: Text(
                hasFolder ? (folderName ?? 'Picked folder') : 'No folder picked',
                style: text.rowTitle.copyWith(
                  color: hasFolder ? colors.ink : colors.muted,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Icon(
              LucideIcons.chevronRight,
              size: 16,
              color: colors.muted,
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusRow extends ConsumerWidget {
  const _StatusRow({required this.ui});

  final AutoBackupUi? ui;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final todayKey = ref.watch(dayKeyProvider);

    final error = ui?.lastError;
    final failed = error != null && error.isNotEmpty;
    final lastMs = ui?.lastMs;
    final status = failed
        ? error
        : lastMs != null
        ? _successLabel(lastMs, ui?.kept, todayKey)
        : 'No backup yet';

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: space.space4,
        vertical: space.space2,
      ),
      child: Text(
        status,
        key: const Key('auto-backup-status'),
        style: text.caption.copyWith(
          color: failed ? colors.alert : colors.muted,
        ),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  /// "Last auto backup today 09:12 · 7 kept".
  static String _successLabel(int utcMs, int? kept, String todayKey) {
    final instant = DateTime.fromMillisecondsSinceEpoch(utcMs, isUtc: true);
    final wall = orbitNow(instant);
    final hm =
        '${wall.hour.toString().padLeft(2, '0')}:'
        '${wall.minute.toString().padLeft(2, '0')}';
    final day = KathmanduDay.dayKey(instant);
    var when = '${planShortDate(day, todayKey)} $hm';
    final backupDay = KathmanduDay.fromDayKey(day);
    final today = KathmanduDay.fromDayKey(todayKey);
    if (backupDay != null && today != null) {
      final days = today.difference(backupDay).inDays;
      if (days <= 0) {
        when = 'today $hm';
      } else if (days == 1) {
        when = 'yesterday $hm';
      }
    }
    return 'Last auto backup $when'
        '${kept != null ? ' · $kept kept' : ''}';
  }
}
