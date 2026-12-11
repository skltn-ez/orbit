import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart'
    show OpeningDetails, QueryExecutor, QueryExecutorUser;
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;

import '../../../core/db/app_database.dart';

/// Thrown when a picked file fails backup validation. [message] is safe to
/// show to the user verbatim.
class BackupValidationException implements Exception {
  const BackupValidationException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Tables that must exist in any backup we accept. All of them exist since
/// schema v2; tables added later are created by the normal drift migration
/// when the restored file is reopened, so an older file does not have to
/// carry them.
const requiredBackupTables = [
  'app_meta',
  'habits',
  'habit_logs',
  'profile',
  'weight_entries',
  'food_entries',
  'money_categories',
  'transactions',
  'monthly_budgets',
];

/// Tables added by schema v5 — a file that CLAIMS to be v5 must already have
/// them, otherwise it is a truncated/corrupt backup and restoring it would
/// silently drop to-dos and habit steps. A v2..v4 file is still accepted: the
/// migration creates these tables on reopen.
const _v5Tables = ['todos', 'habit_steps', 'habit_step_logs'];

/// Tables added by schema v6 — the user's Appearance theme lives here, so a
/// file that CLAIMS to be v6 must carry them. Older files are migrated on
/// reopen, which creates the table.
const _v6Tables = ['app_settings'];

/// Tables added by schema v8 — notes and focus sessions. A file that CLAIMS
/// to be v8 must carry them; a v7 file is still accepted and the migration
/// creates the tables (empty) on reopen.
const _v8Tables = ['notes', 'focus_sessions'];

/// Every table a backup at [userVersion] must contain. Version-aware on
/// purpose: requiring the newer tables unconditionally would reject the
/// older backups we explicitly support restoring (and migrating) from.
List<String> requiredTablesForVersion(int userVersion) => [
  ...requiredBackupTables,
  if (userVersion >= 5) ..._v5Tables,
  if (userVersion >= 6) ..._v6Tables,
  if (userVersion >= 8) ..._v8Tables,
];

/// The 16-byte magic every SQLite 3 file starts with.
final _sqliteHeader = Uint8List.fromList(
  'SQLite format 3\u0000'.codeUnits,
);

bool _headerMatches(List<int> bytes) {
  if (bytes.length < _sqliteHeader.length) return false;
  for (var i = 0; i < _sqliteHeader.length; i++) {
    if (bytes[i] != _sqliteHeader[i]) return false;
  }
  return true;
}

/// Writes a consistent snapshot of [db] to [targetPath] using SQLite
/// `VACUUM INTO` — never copy the live database file while it is open.
/// Single quotes in the path are escaped for the SQL string literal.
Future<void> snapshotDatabase(AppDatabase db, String targetPath) {
  final escaped = targetPath.replaceAll("'", "''");
  return db.customStatement("VACUUM INTO '$escaped'");
}

/// Validates that the file at [path] is a restorable Orbit backup BEFORE
/// anything touches the live database. Throws [BackupValidationException]
/// with a user-safe message on any failure.
Future<void> validateBackupFile(
  String path, {
  required int currentSchemaVersion,
}) async {
  final file = File(path);
  if (!await file.exists()) {
    throw const BackupValidationException('That file could not be found.');
  }

  final raf = await file.open(mode: FileMode.read);
  final Uint8List header;
  try {
    header = await raf.read(_sqliteHeader.length);
  } finally {
    await raf.close();
  }
  if (!_headerMatches(header)) {
    throw const BackupValidationException(
      'That file is not an Orbit backup.',
    );
  }

  // Probe the file with a plain sqlite connection. Migrations are disabled
  // so an old backup is inspected exactly as it was written.
  final executor = NativeDatabase(File(path), enableMigrations: false);
  try {
    try {
      await executor.ensureOpen(_ProbeUser());
      await _checkIntegrityAndSchema(
        executor,
        currentSchemaVersion: currentSchemaVersion,
      );
    } on BackupValidationException {
      rethrow;
    } catch (_) {
      // A file that passes the header check but cannot be read as sqlite
      // (truncated, wrong page size, ...) lands here.
      throw const BackupValidationException(
        'That file could not be read as a database.',
      );
    }
  } finally {
    await executor.close();
  }
}

/// Minimal [QueryExecutorUser] that opens the probe connection without
/// running migrations or touching `user_version` — validation must never
/// modify the file it inspects.
class _ProbeUser implements QueryExecutorUser {
  @override
  int get schemaVersion => 0;

  @override
  Future<void> beforeOpen(
    QueryExecutor executor,
    OpeningDetails details,
  ) async {}
}

Future<void> _checkIntegrityAndSchema(
  QueryExecutor executor, {
  required int currentSchemaVersion,
}) async {
  final integrity = await executor.runSelect(
    'PRAGMA integrity_check',
    const [],
  );
  final integrityValue = integrity.isEmpty
      ? null
      : integrity.first.values.first;
  if (integrityValue != 'ok') {
    throw const BackupValidationException(
      'That backup failed its integrity check.',
    );
  }

  final userVersionRows = await executor.runSelect(
    'PRAGMA user_version',
    const [],
  );
  final userVersion =
      (userVersionRows.first.values.first as num?)?.toInt() ?? 0;
  if (userVersion > currentSchemaVersion) {
    throw BackupValidationException(
      'That backup is from a newer version of Orbit '
      '(schema $userVersion, this app knows $currentSchemaVersion). '
      'Update the app first.',
    );
  }
  if (userVersion < 2) {
    throw const BackupValidationException(
      'That backup is too old to restore.',
    );
  }

  final tableRows = await executor.runSelect(
    "SELECT name FROM sqlite_master WHERE type = 'table'",
    const [],
  );
  final names = {for (final row in tableRows) row.values.first as String};
  final missing = [
    for (final table in requiredTablesForVersion(userVersion))
      if (!names.contains(table)) table,
  ];
  if (missing.isNotEmpty) {
    throw BackupValidationException(
      'That file is not an Orbit backup '
      '(missing tables: ${missing.join(', ')}).',
    );
  }
}

/// `VACUUM INTO` a safety snapshot of the live database inside [safetyDir],
/// then prune the directory to the newest [keep] safety files. Returns the
/// path of the snapshot just written.
Future<String> createSafetyCopy(
  AppDatabase db,
  Directory safetyDir, {
  required int nowMs,
  int keep = 3,
}) async {
  await safetyDir.create(recursive: true);
  final target = p.join(
    safetyDir.path,
    'orbit-before-restore-$nowMs.db',
  );
  await snapshotDatabase(db, target);
  await _pruneSafetyCopies(safetyDir, keep: keep);
  return target;
}

Future<void> _pruneSafetyCopies(Directory dir, {required int keep}) async {
  final candidates = <File>[];
  await for (final entity in dir.list()) {
    if (entity is File &&
        p.basename(entity.path).startsWith('orbit-before-restore-')) {
      candidates.add(entity);
    }
  }
  final stamped = <MapEntry<File, DateTime>>[];
  for (final file in candidates) {
    stamped.add(MapEntry(file, await file.lastModified()));
  }
  stamped.sort((a, b) => b.value.compareTo(a.value));
  for (final entry in stamped.skip(keep)) {
    try {
      await entry.key.delete();
    } on FileSystemException {
      // A file we cannot delete is not worth failing the restore over.
    }
  }
}

/// Copies [sourcePath] over the live database file at [dbPath].
Future<void> replaceDatabaseFile(String sourcePath, String dbPath) async {
  final source = File(sourcePath);
  if (!await source.exists()) {
    throw FileSystemException('Backup file not found', sourcePath);
  }
  await source.copy(dbPath);
}

/// Suggested export filename: `orbit-backup-YYYY-MM-DD-HHMM.db` where the
/// timestamp is Kathmandu wall-clock time (pass `orbitNow(clock())`).
String backupFileName(DateTime kathmanduNow) {
  String two(int v) => v.toString().padLeft(2, '0');
  return 'orbit-backup-'
      '${kathmanduNow.year}-'
      '${two(kathmanduNow.month)}-'
      '${two(kathmanduNow.day)}-'
      '${two(kathmanduNow.hour)}'
      '${two(kathmanduNow.minute)}.db';
}

/// Records when the last successful backup was written (UTC ms since epoch)
/// in [lastBackupFile].
Future<void> writeLastBackup(Directory documentsDir, int utcMs) {
  return File(
    p.join(documentsDir.path, 'last-backup.txt'),
  ).writeAsString('$utcMs');
}

/// Reads the last-backup timestamp, or null when never backed up / unreadable.
Future<int?> readLastBackup(Directory documentsDir) async {
  try {
    final raw = await File(
      p.join(documentsDir.path, 'last-backup.txt'),
    ).readAsString();
    return int.tryParse(raw.trim());
  } on FileSystemException {
    return null;
  }
}
