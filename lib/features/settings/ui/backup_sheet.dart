import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/db/providers.dart';
import '../../../core/theme/orbit_sizes.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/kathmandu_day.dart';
import '../../../core/utils/local_clock.dart';
import '../../../core/widgets/orbit_card.dart';
import '../../../core/widgets/orbit_sheet.dart';
import '../../auto_backup/ui/auto_backup_section.dart';
import '../../backup/data/backup_files.dart';
import '../../backup/data/backup_service.dart';
import '../../backup/providers/backup_providers.dart';

const double _actionIconSize = 22;

/// Backup and restore, moved out of the Settings hub into its own sheet.
/// Behaviour is unchanged from the hub: the same save dialog, restore
/// confirmation, snackbars, busy state and safety-copy flow.
class BackupSheet extends ConsumerStatefulWidget {
  const BackupSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showOrbitSheet<void>(
      context,
      builder: (_) => const BackupSheet(),
    );
  }

  @override
  ConsumerState<BackupSheet> createState() => _BackupSheetState();
}

class _BackupSheetState extends ConsumerState<BackupSheet> {
  bool _backupBusy = false;
  bool _restoreBusy = false;

  bool get _busy => _backupBusy || _restoreBusy;

  Future<void> _runBackup() async {
    final service = ref.read(backupServiceProvider);
    final gateway = ref.read(backupGatewayProvider);
    final db = ref.read(appDatabaseProvider);
    if (service == null) return;
    setState(() => _backupBusy = true);
    try {
      final saved = await runBackupExport(
        service: service,
        gateway: gateway,
        db: db,
        kathmanduNow: () => orbitNow(ref.read(clockProvider)()),
      );
      ref.invalidate(lastBackupProvider);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      if (saved) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Backup saved.')),
        );
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Backup failed: $error')),
      );
    } finally {
      if (mounted) setState(() => _backupBusy = false);
    }
  }

  Future<void> _runRestore() async {
    final service = ref.read(backupServiceProvider);
    final gateway = ref.read(backupGatewayProvider);
    final db = ref.read(appDatabaseProvider);
    if (service == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        final colors = context.orbitColors;
        final text = context.orbitText;
        return AlertDialog(
          backgroundColor: colors.surface,
          title: Text(
            'Restore from backup?',
            style: text.rowTitle.copyWith(color: colors.ink),
          ),
          content: Text(
            'All current data will be replaced by the backup you pick. '
            'A safety copy of your current data is kept first.',
            style: text.body.copyWith(color: colors.muted),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(
                'Cancel',
                style: text.body.copyWith(color: colors.muted),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(
                'Restore',
                style: text.label.copyWith(color: colors.alert),
              ),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;

    final documentsDir = await ref.read(appDocumentsDirProvider.future);
    if (!mounted) return;
    final picked = await gateway.pickBackupFile();
    if (picked == null || !mounted) return;

    setState(() => _restoreBusy = true);
    File? tempPick;
    try {
      final file = await materializeBackupPick(picked, documentsDir);
      tempPick = picked.path == null ? file : null;
      await service.restoreFromFile(backupFile: file, db: db);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Backup restored.')),
      );
    } on BackupValidationException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    } on BackupRestoreException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Restore failed: $error')),
      );
    } finally {
      // A content:// pick is streamed into a temp file we own — remove it.
      final pick = tempPick;
      if (pick != null) {
        try {
          await pick.delete();
        } on FileSystemException {
          // Best effort.
        }
      }
      if (mounted) setState(() => _restoreBusy = false);
    }
  }

  /// "today" / "yesterday" / "N days ago" / "never", in Kathmandu days.
  String _lastBackupLabel(int? utcMs) {
    if (utcMs == null) return 'never';
    final instant = DateTime.fromMillisecondsSinceEpoch(utcMs, isUtc: true);
    final backupDay = KathmanduDay.fromDayKey(KathmanduDay.dayKey(instant));
    final today = KathmanduDay.fromDayKey(
      KathmanduDay.dayKey(ref.read(clockProvider)()),
    );
    if (backupDay == null || today == null) return 'unknown';
    final days = today.difference(backupDay).inDays;
    if (days <= 0) return 'today';
    if (days == 1) return 'yesterday';
    return '$days days ago';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final service = ref.watch(backupServiceProvider);
    final lastBackupMs = ref.watch(lastBackupProvider).value;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final disabled = _busy || service == null;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        space.space5,
        space.space4,
        space.space5,
        space.space4 + bottomInset,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Backup and restore',
            style: text.sheetTitle.copyWith(color: colors.ink),
          ),
          SizedBox(height: space.space4),
          _BackupAction(
            key: const Key('backup-now'),
            icon: LucideIcons.databaseBackup,
            title: 'Back up now',
            subtitle: _backupBusy
                ? 'Working…'
                : 'Last backup: ${_lastBackupLabel(lastBackupMs)}',
            busy: _backupBusy,
            busyColor: colors.ink,
            onTap: disabled ? null : _runBackup,
          ),
          SizedBox(height: space.space3),
          _BackupAction(
            key: const Key('backup-restore'),
            icon: LucideIcons.archiveRestore,
            iconColor: colors.alert,
            title: 'Restore from backup',
            subtitle: _restoreBusy ? 'Working…' : 'Replace all data',
            busy: _restoreBusy,
            busyColor: colors.alert,
            onTap: disabled ? null : _runRestore,
          ),
          SizedBox(height: space.space4),
          const AutoBackupSection(),
        ],
      ),
    );
  }
}

class _BackupAction extends StatelessWidget {
  const _BackupAction({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.busy,
    required this.busyColor,
    required this.onTap,
    this.iconColor,
    super.key,
  });

  final IconData icon;
  final Color? iconColor;
  final String title;
  final String subtitle;
  final bool busy;
  final Color busyColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return OrbitCard(
      borderRadius: radius.card,
      onTap: onTap,
      child: Row(
        children: [
          Icon(icon, color: iconColor ?? colors.ink, size: _actionIconSize),
          SizedBox(width: space.space3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: text.rowTitle.copyWith(color: colors.ink),
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.caption.copyWith(color: colors.muted),
                ),
              ],
            ),
          ),
          SizedBox(width: space.space2),
          if (busy)
            SizedBox(
              width: OrbitSizes.iconMedium,
              height: OrbitSizes.iconMedium,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: busyColor,
              ),
            )
          else
            Icon(
              LucideIcons.chevronRight,
              color: colors.muted,
              size: OrbitSizes.iconSmall,
            ),
        ],
      ),
    );
  }
}
