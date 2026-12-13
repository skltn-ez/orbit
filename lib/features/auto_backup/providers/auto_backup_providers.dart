import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/providers.dart';
import '../../../core/time/clock.dart';
import '../../appearance/providers/appearance_providers.dart'
    show settingsRepositoryProvider;
import '../../backup/providers/backup_providers.dart'
    show appDocumentsDirProvider;
import '../../settings/data/settings_repository.dart';
import '../data/auto_backup_bridge.dart';
import '../data/auto_backup_service.dart';

/// The backup service for the live app database, or null while the
/// documents directory is still resolving.
final autoBackupServiceProvider = Provider<AutoBackupService?>((ref) {
  final documentsDir = ref.watch(appDocumentsDirProvider).value;
  if (documentsDir == null) return null;
  return AutoBackupService(
    db: ref.watch(appDatabaseProvider),
    documentsDirectory: documentsDir,
    settings: ref.watch(settingsRepositoryProvider),
    bridge: ref.watch(autoBackupBridgeProvider),
    clock: ref.watch(clockProvider),
  );
});

/// What the backup sheet's auto-backup rows render, decoded from
/// `app_settings`.
class AutoBackupUi {
  const AutoBackupUi({
    required this.enabled,
    this.treeUri,
    this.folderName,
    this.lastMs,
    this.lastOk = false,
    this.lastError,
    this.kept,
  });

  final bool enabled;
  final String? treeUri;
  final String? folderName;
  final int? lastMs;

  /// Decoded `backup.auto.lastResult`: true on the last successful run.
  final bool lastOk;

  /// User-safe failure reason from the last run, when it failed.
  final String? lastError;

  /// How many `orbit-auto-*.db` files the folder keeps after a success.
  final int? kept;
}

/// Live view of the `backup.auto.*` settings rows.
final autoBackupUiProvider = StreamProvider<AutoBackupUi>((ref) {
  return ref.watch(settingsRepositoryProvider).watchAll().map((values) {
    var lastOk = false;
    String? lastError;
    int? kept;
    final raw = values[backupAutoLastResultKey];
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          lastOk = decoded['ok'] == true;
          kept = (decoded['kept'] as num?)?.toInt();
          lastError = decoded['error'] as String?;
        }
      } catch (_) {
        lastError = raw;
      }
    }
    final rawMs = values[backupAutoLastMsKey];
    return AutoBackupUi(
      enabled: values[backupAutoEnabledKey] == '1',
      treeUri: values[backupAutoTreeUriKey],
      folderName: values[backupAutoFolderNameKey],
      lastMs: rawMs == null ? null : int.tryParse(rawMs),
      lastOk: lastOk,
      lastError: lastError,
      kept: kept,
    );
  });
});

/// App-start / resume triggers. Watched once from `OrbitApp`; every
/// path funnels into [AutoBackupService.runIfDue], which no-ops while
/// disabled, folderless or not yet due. The daily JobScheduler job
/// covers the closed-app case.
final autoBackupAutoProvider = Provider<void>((ref) {
  final service = ref.watch(autoBackupServiceProvider);
  if (service == null) return;

  final lifecycle = AppLifecycleListener(
    onResume: () => unawaited(service.runIfDue()),
  );

  // App start.
  unawaited(service.runIfDue());

  ref.onDispose(lifecycle.dispose);
});
