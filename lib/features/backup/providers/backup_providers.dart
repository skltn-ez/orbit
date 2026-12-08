import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/db/app_database.dart';
import '../../../core/db/providers.dart';
import '../data/backup_files.dart';
import '../data/backup_service.dart';

/// The app documents directory (`getApplicationDocumentsDirectory`) — where
/// `orbit.sqlite`, `safety/` and `last-backup.txt` live.
final appDocumentsDirProvider = FutureProvider<Directory>(
  (ref) => getApplicationDocumentsDirectory(),
);

/// The two platform dialogs backup needs, wrapped so tests can substitute
/// fakes instead of hitting file_picker's method channels.
abstract interface class BackupFileGateway {
  /// Returns the picked backup file, or null when the user cancels.
  Future<PlatformFile?> pickBackupFile();

  /// Shows the native save dialog and writes [bytes]. Returns the saved
  /// uri, or null when the user cancels.
  Future<Uri?> saveBackupFile({
    required String fileName,
    required Uint8List bytes,
  });
}

/// Production gateway backed by `file_picker`.
class FilePickerGateway implements BackupFileGateway {
  const FilePickerGateway();

  @override
  Future<PlatformFile?> pickBackupFile() async {
    final files = await FilePicker.pickFiles(
      dialogTitle: 'Choose an Orbit backup',
      type: FileType.custom,
      allowedExtensions: const ['db', 'sqlite', 'sqlite3'],
    );
    return files.isEmpty ? null : files.first;
  }

  @override
  Future<Uri?> saveBackupFile({
    required String fileName,
    required Uint8List bytes,
  }) {
    return FilePicker.saveFile(
      fileName: fileName,
      bytes: bytes,
      mimeType: 'application/octet-stream',
      dialogTitle: 'Save Orbit backup',
    );
  }
}

final backupGatewayProvider = Provider<BackupFileGateway>(
  (ref) => const FilePickerGateway(),
);

/// The backup/restore service for the live app database. Rebuilds whenever
/// `appDatabaseProvider` is invalidated (i.e. after a restore), so callers
/// always hold a service bound to the current database instance.
final backupServiceProvider = Provider<BackupService?>((ref) {
  final documentsDir = ref.watch(appDocumentsDirProvider).value;
  if (documentsDir == null) return null;
  final db = ref.watch(appDatabaseProvider);
  return BackupService(
    documentsDirectory: documentsDir,
    databaseFileName: 'orbit.sqlite',
    schemaVersion: db.schemaVersion,
    reopenDatabase: () async {
      ref.invalidate(appDatabaseProvider);
      // Force the lazy connection open: drift runs pending migrations here,
      // so an un-migratable backup surfaces as an error we can roll back.
      await ref.read(appDatabaseProvider).customSelect('SELECT 1').get();
    },
  );
});

/// UTC ms of the last successful backup, or null when never backed up.
final lastBackupProvider = FutureProvider<int?>((ref) async {
  final documentsDir = await ref.watch(appDocumentsDirProvider.future);
  return readLastBackup(documentsDir);
});

/// Materializes a picked [PlatformFile] as a local [File] that
/// [BackupService.restoreFromFile] can validate and copy. Files picked via
/// a `content://` uri have no local path — their bytes are streamed into a
/// temp file inside the documents directory first.
Future<File> materializeBackupPick(
  PlatformFile picked,
  Directory documentsDir,
) async {
  final localPath = picked.path;
  if (localPath != null) return File(localPath);

  await documentsDir.create(recursive: true);
  final temp = File(
    p.join(
      documentsDir.path,
      '.restore-pick-${DateTime.now().millisecondsSinceEpoch}.db',
    ),
  );
  try {
    final sink = temp.openWrite();
    await for (final chunk in picked.readAsByteStream()) {
      sink.add(chunk);
    }
    await sink.flush();
    await sink.close();
  } catch (_) {
    try {
      await temp.delete();
    } on FileSystemException {
      // Best effort.
    }
    rethrow;
  }
  return temp;
}

/// Runs the full export flow: snapshot -> save dialog -> last-backup stamp.
/// Returns true when a file was actually saved; false on cancel.
Future<bool> runBackupExport({
  required BackupService service,
  required BackupFileGateway gateway,
  required AppDatabase db,
  required DateTime Function() kathmanduNow,
}) async {
  final temp = await service.createSnapshotFile(db);
  try {
    final bytes = await temp.readAsBytes();
    final saved = await gateway.saveBackupFile(
      fileName: backupFileName(kathmanduNow()),
      bytes: bytes,
    );
    if (saved == null) return false;
    await service.markBackupDone();
    return true;
  } finally {
    try {
      await temp.delete();
    } on FileSystemException {
      // Temp cleanup is best effort.
    }
  }
}
