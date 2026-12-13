import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../../core/db/app_database.dart';
import '../../../core/time/clock.dart';
import '../../../core/utils/local_clock.dart';
import '../../backup/data/backup_files.dart';
import '../../settings/data/settings_repository.dart';
import '../data/auto_backup_bridge.dart';

/// `app_settings` keys for automatic backups (schema v6 table — no
/// migration needed).
const backupAutoEnabledKey = 'backup.auto.enabled';
const backupAutoTreeUriKey = 'backup.auto.treeUri';
const backupAutoFolderNameKey = 'backup.auto.folderName';
const backupAutoLastMsKey = 'backup.auto.lastMs';
const backupAutoLastResultKey = 'backup.auto.lastResult';

/// Newest auto backups kept in the picked folder.
const autoBackupKeep = 7;

/// A backup younger than this counts as "already done" — the daily job
/// and resume triggers can fire more often without duplicating work.
const autoBackupMinIntervalMs = 20 * 60 * 60 * 1000;

/// `orbit-auto-YYYY-MM-DD-HHMM.db` where the timestamp is Kathmandu
/// wall-clock time (pass `orbitNow(clock())`).
String autoBackupFileName(DateTime kathmanduNow) {
  String two(int v) => v.toString().padLeft(2, '0');
  return 'orbit-auto-'
      '${kathmanduNow.year}-'
      '${two(kathmanduNow.month)}-'
      '${two(kathmanduNow.day)}-'
      '${two(kathmanduNow.hour)}'
      '${two(kathmanduNow.minute)}.db';
}

/// What one [AutoBackupService.runIfDue] call produced.
class AutoBackupResult {
  const AutoBackupResult({
    required this.attempted,
    required this.ok,
    this.message = '',
    this.fileName,
    this.kept = 0,
  });

  /// False when a guard skipped the run (disabled, no folder, not due,
  /// another run in flight). True when a snapshot was attempted.
  final bool attempted;

  /// True only when the file landed in the folder and state was saved.
  final bool ok;

  /// User-safe failure reason, empty on success/skip.
  final String message;
  final String? fileName;
  final int kept;
}

/// Daily automatic backups into the owner-picked SAF folder. Snapshots
/// are the same `VACUUM INTO` drift images manual export writes — the
/// coach key is never inside them. Never throws: every failure is
/// recorded in `backup.auto.lastResult` and retried on the next
/// trigger. Runs are serialized through [_enqueue] (same pattern as the
/// calendar sync) plus a lock file so the headless job and the
/// foreground can never write at once.
class AutoBackupService {
  AutoBackupService({
    required AppDatabase db,
    required Directory documentsDirectory,
    required SettingsRepository settings,
    required AutoBackupBridge bridge,
    required Clock clock,
    int Function()? nowMs,
  }) : _db = db,
       _documents = documentsDirectory,
       _settings = settings,
       _bridge = bridge,
       _clock = clock,
       _nowMs = nowMs ?? (() => DateTime.now().millisecondsSinceEpoch);

  final AppDatabase _db;
  final Directory _documents;
  final SettingsRepository _settings;
  final AutoBackupBridge _bridge;
  final Clock _clock;
  final int Function() _nowMs;

  /// Serializes runs inside this isolate; the lock file covers the
  /// headless job running in a separate engine at the same time.
  Future<void> _tail = Future.value();

  Future<T> _enqueue<T>(Future<T> Function() run) {
    final result = _tail.then((_) => run());
    _tail = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<bool> _enabled() async =>
      await _settings.get(backupAutoEnabledKey) == '1';

  Future<String?> _treeUri() async {
    final raw = await _settings.get(backupAutoTreeUriKey);
    return raw == null || raw.isEmpty ? null : raw;
  }

  /// Opens the SAF folder picker and stores the pick. Returns the
  /// folder, or null when the user cancels (nothing is stored).
  Future<AutoBackupFolder?> chooseFolder() async {
    final folder = await _bridge.pickFolder();
    if (folder == null) return null;
    await _settings.set(backupAutoTreeUriKey, folder.uri);
    await _settings.set(backupAutoFolderNameKey, folder.name);
    return folder;
  }

  /// Turns automatic backup on or off. Enabling mirrors the flag to the
  /// native daily job and kicks a due-check; disabling cancels the job.
  Future<void> setEnabled(bool enabled) async {
    await _settings.set(backupAutoEnabledKey, enabled ? '1' : '0');
    await _bridge.setBackupJob(enabled);
    if (enabled) unawaited(runIfDue());
  }

  /// Runs a backup when enabled, a folder is stored and the last one is
  /// at least 20 h old — or unconditionally with [force]. Safe to call
  /// from every trigger; runs are serialized and never throw.
  Future<AutoBackupResult> runIfDue({bool force = false}) {
    return _enqueue(() => _runIfDue(force: force));
  }

  Future<AutoBackupResult> _runIfDue({required bool force}) async {
    try {
      if (!await _enabled()) {
        return const AutoBackupResult(attempted: false, ok: false);
      }
      final treeUri = await _treeUri();
      if (treeUri == null) {
        return const AutoBackupResult(attempted: false, ok: false);
      }
      final nowMs = _nowMs();
      final lastRaw = await _settings.get(backupAutoLastMsKey);
      final lastMs = lastRaw == null ? null : int.tryParse(lastRaw);
      if (!force &&
          lastMs != null &&
          nowMs - lastMs < autoBackupMinIntervalMs) {
        return const AutoBackupResult(attempted: false, ok: false);
      }
      return await _run(treeUri, nowMs);
    } catch (_) {
      return const AutoBackupResult(
        attempted: true,
        ok: false,
        message: 'Backup failed',
      );
    }
  }

  Future<AutoBackupResult> _run(String treeUri, int nowMs) async {
    final lock = File(p.join(_documents.path, '.auto-backup.lock'));
    if (!await _acquireLock(lock, nowMs)) {
      return const AutoBackupResult(
        attempted: true,
        ok: false,
        message: 'Another backup is already running',
      );
    }
    try {
      if (!await _bridge.folderWritable(treeUri)) {
        return _fail('Folder unavailable: pick it again');
      }
      await _documents.create(recursive: true);
      final temp = File(
        p.join(_documents.path, '.auto-backup-tmp-$nowMs.db'),
      );
      try {
        await snapshotDatabase(_db, temp.path);
        final name = autoBackupFileName(orbitNow(_clock()));
        final wrote = await _bridge.writeFile(
          treeUri: treeUri,
          fileName: name,
          localPath: temp.path,
        );
        if (!wrote) {
          return _fail('The backup could not be written to the folder');
        }
        final kept = await _prune(treeUri);
        await _settings.set(backupAutoLastMsKey, '$nowMs');
        await _settings.set(
          backupAutoLastResultKey,
          jsonEncode({'ok': true, 'kept': kept}),
        );
        return AutoBackupResult(
          attempted: true,
          ok: true,
          fileName: name,
          kept: kept,
        );
      } finally {
        try {
          await temp.delete();
        } on FileSystemException {
          // Temp cleanup is best effort.
        }
      }
    } catch (_) {
      return _fail('Backup failed');
    } finally {
      try {
        await lock.delete();
      } on FileSystemException {
        // Lock cleanup is best effort.
      }
    }
  }

  /// Records a failure in `backup.auto.lastResult` and returns it.
  /// Reasons stay short and user-safe — raw exceptions can carry paths.
  Future<AutoBackupResult> _fail(String message) async {
    try {
      await _settings.set(
        backupAutoLastResultKey,
        jsonEncode({'ok': false, 'error': message}),
      );
    } catch (_) {
      // Recording the failure must never mask the failure itself.
    }
    return AutoBackupResult(attempted: true, ok: false, message: message);
  }

  /// Deletes `orbit-auto-*.db` files beyond the newest [autoBackupKeep].
  /// Names sort chronologically (`orbit-auto-YYYY-MM-DD-HHMM.db`), so a
  /// descending name sort IS newest-first. Anything without the prefix
  /// is never listed by the bridge and never deleted here.
  Future<int> _prune(String treeUri) async {
    final files = await _bridge.listAutoFiles(treeUri);
    final autos =
        files.where((f) => _isAutoName(f.name)).toList()
          ..sort((a, b) => b.name.compareTo(a.name));
    var kept = 0;
    for (final file in autos) {
      if (kept < autoBackupKeep) {
        kept++;
        continue;
      }
      await _bridge.deleteFile(treeUri: treeUri, name: file.name);
    }
    return kept;
  }

  static bool _isAutoName(String name) =>
      name.startsWith('orbit-auto-') && name.endsWith('.db');

  /// Creates the cross-isolate lock file, or steals a stale one (older
  /// than 15 min — a crashed run must not block backups forever).
  Future<bool> _acquireLock(File lock, int nowMs) async {
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        await lock.create(exclusive: true);
        return true;
      } on FileSystemException {
        try {
          final modified = await lock.lastModified();
          if (nowMs - modified.millisecondsSinceEpoch >
              15 * 60 * 1000) {
            await lock.delete();
            continue;
          }
        } on FileSystemException {
          // Raced away — treat as busy.
        }
        return false;
      }
    }
    return false;
  }
}
