import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/db/providers.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/kathmandu_day.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/utils/local_clock.dart';
import '../../../core/widgets/orbit_card.dart';
import '../../backup/data/backup_files.dart';
import '../../backup/data/backup_service.dart';
import '../../backup/providers/backup_providers.dart';
import '../../fuel/providers/fuel_providers.dart';
import '../../fuel/ui/kcal_target_sheet.dart';
import 'about_section.dart';

/// Settings — reached from the gear on the Today tab only.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _backupBusy = false;
  bool _restoreBusy = false;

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
        kathmanduNow: () =>
            orbitNow(ref.read(clockProvider)()),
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

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final profile = ref.watch(profileProvider).value;
    final kcalTarget = profile?.kcalTarget;
    final service = ref.watch(backupServiceProvider);
    final lastBackupMs = ref.watch(lastBackupProvider).value;
    final busy = _backupBusy || _restoreBusy;

    return Scaffold(
      backgroundColor: colors.ground,
      appBar: AppBar(
        backgroundColor: colors.ground,
        foregroundColor: colors.ink,
        title: Text(
          'Settings',
          style: text.screenTitle.copyWith(color: colors.ink),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.symmetric(
            horizontal: space.space5,
            vertical: space.space4,
          ),
          children: [
            const AboutSection(),
            SizedBox(height: space.space4),
            OrbitCard(
              onTap: () => KcalTargetSheet.show(context),
              child: Row(
                children: [
                  Icon(LucideIcons.flame, color: colors.food, size: 22),
                  SizedBox(width: space.space3),
                  Expanded(
                    child: Text(
                      'Daily calorie target',
                      style: text.rowTitle.copyWith(color: colors.ink),
                    ),
                  ),
                  Text(
                    kcalTarget == null ? 'Not set' : '$kcalTarget kcal',
                    style: text.caption.copyWith(color: colors.muted),
                  ),
                  SizedBox(width: space.space2),
                  Icon(
                    LucideIcons.chevronRight,
                    color: colors.muted,
                    size: 18,
                  ),
                ],
              ),
            ),
            SizedBox(height: space.space3),
            OrbitCard(
              onTap: busy || service == null ? null : _runBackup,
              child: Row(
                children: [
                  Icon(
                    LucideIcons.databaseBackup,
                    color: colors.habit,
                    size: 22,
                  ),
                  SizedBox(width: space.space3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Back up now',
                          style: text.rowTitle.copyWith(color: colors.ink),
                        ),
                        Text(
                          _backupBusy
                              ? 'Working…'
                              : 'Last backup: ${_lastBackupLabel(lastBackupMs)}',
                          style: text.caption.copyWith(color: colors.muted),
                        ),
                      ],
                    ),
                  ),
                  if (_backupBusy)
                    SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colors.habit,
                      ),
                    )
                  else
                    Icon(
                      LucideIcons.chevronRight,
                      color: colors.muted,
                      size: 18,
                    ),
                ],
              ),
            ),
            SizedBox(height: space.space3),
            OrbitCard(
              onTap: busy || service == null ? null : _runRestore,
              child: Row(
                children: [
                  Icon(
                    LucideIcons.archiveRestore,
                    color: colors.alert,
                    size: 22,
                  ),
                  SizedBox(width: space.space3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Restore from backup',
                          style: text.rowTitle.copyWith(color: colors.ink),
                        ),
                        Text(
                          _restoreBusy ? 'Working…' : 'Replace all data',
                          style: text.caption.copyWith(color: colors.muted),
                        ),
                      ],
                    ),
                  ),
                  if (_restoreBusy)
                    SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colors.alert,
                      ),
                    )
                  else
                    Icon(
                      LucideIcons.chevronRight,
                      color: colors.muted,
                      size: 18,
                    ),
                ],
              ),
            ),
            SizedBox(height: space.space3),
            OrbitCard(
              onTap: () => context.push('/settings/appearance'),
              child: Row(
                children: [
                  Icon(LucideIcons.palette, color: colors.habit, size: 22),
                  SizedBox(width: space.space3),
                  Expanded(
                    child: Text(
                      'Appearance',
                      style: text.rowTitle.copyWith(color: colors.ink),
                    ),
                  ),
                  Icon(
                    LucideIcons.chevronRight,
                    color: colors.muted,
                    size: 18,
                  ),
                ],
              ),
            ),
            SizedBox(height: space.space3),
            OrbitCard(
              onTap: () => context.push('/settings/coach'),
              child: Row(
                children: [
                  Icon(LucideIcons.sparkles, color: colors.habit, size: 22),
                  SizedBox(width: space.space3),
                  Expanded(
                    child: Text(
                      'Coach',
                      style: text.rowTitle.copyWith(color: colors.ink),
                    ),
                  ),
                  Icon(
                    LucideIcons.chevronRight,
                    color: colors.muted,
                    size: 18,
                  ),
                ],
              ),
            ),
            SizedBox(height: space.space3),
            OrbitCard(
              onTap: () => context.push('/about'),
              child: Row(
                children: [
                  Icon(LucideIcons.info, color: colors.muted, size: 22),
                  SizedBox(width: space.space3),
                  Expanded(
                    child: Text(
                      'About',
                      style: text.rowTitle.copyWith(color: colors.ink),
                    ),
                  ),
                  Icon(
                    LucideIcons.chevronRight,
                    color: colors.muted,
                    size: 18,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// "today" / "yesterday" / "N days ago" / "never", in Kathmandu days.
  String _lastBackupLabel(int? utcMs) {
    if (utcMs == null) return 'never';
    final instant = DateTime.fromMillisecondsSinceEpoch(utcMs, isUtc: true);
    final backupDay = KathmanduDay.fromDayKey(KathmanduDay.dayKey(instant));
    final today = KathmanduDay.fromDayKey(KathmanduDay.dayKey(
      ref.read(clockProvider)(),
    ));
    if (backupDay == null || today == null) return 'unknown';
    final days = today.difference(backupDay).inDays;
    if (days <= 0) return 'today';
    if (days == 1) return 'yesterday';
    return '$days days ago';
  }
}
