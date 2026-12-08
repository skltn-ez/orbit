import 'dart:io';

import 'package:path/path.dart' as p;

import '../../../core/db/app_database.dart';
import 'backup_files.dart';

/// Thrown when a restore fails after the safety copy was taken. The live
/// database has already been rolled back to the safety copy (or the safety
/// copy is still on disk if the rollback itself failed).
class BackupRestoreException implements Exception {
  const BackupRestoreException(this.message, {this.safetyCopyPath});

  /// User-safe explanation of what went wrong.
  final String message;

  /// Where the pre-restore safety copy lives, when one was written.
  final String? safetyCopyPath;

  @override
  String toString() => message;
}

/// File-level backup/restore orchestration. Knows where the live database
/// file and the safety copies live; the caller supplies [reopenDatabase] so
/// the Riverpod layer can invalidate providers and verify the new file
/// opens (running drift migrations for older backups).
class BackupService {
  BackupService({
    required this.documentsDirectory,
    required this.databaseFileName,
    required this.schemaVersion,
    required this.reopenDatabase,
    this.nowMs,
  });

  /// App documents directory — holds `orbit.sqlite`, `safety/` and
  /// `last-backup.txt`.
  final Directory documentsDirectory;

  /// File name of the live database inside [documentsDirectory]
  /// (`orbit.sqlite` — must match `driftDatabase(name: 'orbit')`).
  final String databaseFileName;

  /// The app's current drift `schemaVersion`.
  final int schemaVersion;

  /// Closes the current provider state and reopens the database at
  /// [databasePath], running any pending migrations. Called after the file
  /// swap AND again by the rollback path.
  final Future<void> Function() reopenDatabase;

  /// Injectable clock for safety-copy filenames (UTC ms). Defaults to the
  /// real clock; tests pass a fixed value.
  final int Function()? nowMs;

  String get databasePath =>
      p.join(documentsDirectory.path, databaseFileName);

  Directory get safetyDirectory =>
      Directory(p.join(documentsDirectory.path, 'safety'));

  /// Writes a consistent snapshot of [db] to a temp file inside the
  /// documents directory and returns it. Caller reads the bytes for the
  /// save dialog and deletes the file afterwards.
  Future<File> createSnapshotFile(AppDatabase db) async {
    await documentsDirectory.create(recursive: true);
    final temp = File(
      p.join(
        documentsDirectory.path,
        '.backup-tmp-${nowMs?.call() ?? DateTime.now().millisecondsSinceEpoch}.db',
      ),
    );
    try {
      await snapshotDatabase(db, temp.path);
    } catch (_) {
      try {
        await temp.delete();
      } on FileSystemException {
        // Best effort — the temp file may never have been created.
      }
      rethrow;
    }
    return temp;
  }

  /// Records a successful export in `last-backup.txt`.
  Future<void> markBackupDone() => writeLastBackup(
    documentsDirectory,
    nowMs?.call() ?? DateTime.now().millisecondsSinceEpoch,
  );

  /// Validates [backupFile], takes a safety copy of the live database,
  /// swaps the file and reopens (migrations run). On any failure after the
  /// safety copy, the safety copy is restored automatically.
  ///
  /// Returns the path of the safety copy that was kept.
  Future<String> restoreFromFile({
    required File backupFile,
    required AppDatabase db,
  }) async {
    // Validate BEFORE anything touches the live database.
    await validateBackupFile(
      backupFile.path,
      currentSchemaVersion: schemaVersion,
    );

    final stamp = nowMs?.call() ?? DateTime.now().millisecondsSinceEpoch;
    final safetyPath = await createSafetyCopy(
      db,
      safetyDirectory,
      nowMs: stamp,
    );

    var closed = false;
    try {
      await db.close();
      closed = true;
      await replaceDatabaseFile(backupFile.path, databasePath);
      await reopenDatabase();
    } catch (error) {
      if (closed) {
        await _rollback(safetyPath);
      }
      throw BackupRestoreException(
        'The restore failed. '
        '${closed ? 'Your previous data was restored automatically. ' : ''}'
        'A safety copy is kept at $safetyPath.',
        safetyCopyPath: safetyPath,
      );
    }
    return safetyPath;
  }

  /// Puts the safety snapshot back over the database file and reopens.
  /// Best effort: if even this fails the safety file is still on disk.
  Future<void> _rollback(String safetyPath) async {
    try {
      await replaceDatabaseFile(safetyPath, databasePath);
      await reopenDatabase();
    } catch (_) {
      // Nothing more we can do here — the safety copy remains in
      // documents/safety/ for manual recovery.
    }
  }
}
