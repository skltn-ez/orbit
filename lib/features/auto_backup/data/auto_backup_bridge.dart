import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

/// The SAF folder the owner picked for automatic backups.
class AutoBackupFolder {
  const AutoBackupFolder({required this.uri, required this.name});

  /// Persisted tree uri (`content://...`) — safe to store, grants read+write.
  final String uri;

  /// Display name for the settings folder row.
  final String name;
}

/// One `orbit-auto-*.db` file inside the picked folder.
class AutoBackupFile {
  const AutoBackupFile({required this.name, required this.sizeBytes});

  final String name;
  final int sizeBytes;
}

/// Native SAF access through the `orbit/auto_backup` MethodChannel.
/// Every method fails soft (null / false / empty) like the other Orbit
/// channels — the runner records the failure, never crashes.
abstract interface class AutoBackupBridge {
  const AutoBackupBridge();

  /// Opens the system folder picker. Returns the picked folder (with a
  /// persisted read+write grant taken natively), or null on cancel.
  Future<AutoBackupFolder?> pickFolder();

  /// True when the stored tree uri still has read+write permission and
  /// accepts writes.
  Future<bool> folderWritable(String treeUri);

  /// Copies the local file at [localPath] into the tree as [fileName].
  Future<bool> writeFile({
    required String treeUri,
    required String fileName,
    required String localPath,
  });

  /// Names and sizes of the `orbit-auto-*.db` files in the tree root.
  /// Other files are never listed.
  Future<List<AutoBackupFile>> listAutoFiles(String treeUri);

  /// Deletes one `orbit-auto-*.db` file by name; refuses any other name.
  Future<bool> deleteFile({required String treeUri, required String name});

  /// Mirrors the enabled flag to the native daily JobScheduler job.
  Future<bool> setBackupJob(bool enabled);
}

/// The real [AutoBackupBridge] backed by the `orbit/auto_backup` channel.
class ChannelAutoBackupBridge extends AutoBackupBridge {
  const ChannelAutoBackupBridge();

  static const MethodChannel _channel = MethodChannel('orbit/auto_backup');

  Future<T?> _call<T>(String method, [Object? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<AutoBackupFolder?> pickFolder() async {
    final raw = await _call<Map<dynamic, dynamic>>('pickFolder');
    final uri = raw?['uri'] as String?;
    if (uri == null) return null;
    return AutoBackupFolder(
      uri: uri,
      name: raw?['name'] as String? ?? 'Folder',
    );
  }

  @override
  Future<bool> folderWritable(String treeUri) async =>
      await _call<bool>('folderWritable', treeUri) ?? false;

  @override
  Future<bool> writeFile({
    required String treeUri,
    required String fileName,
    required String localPath,
  }) async =>
      await _call<bool>('writeFile', {
            'treeUri': treeUri,
            'fileName': fileName,
            'localPath': localPath,
          }) ??
          false;

  @override
  Future<List<AutoBackupFile>> listAutoFiles(String treeUri) async {
    final raw = await _call<List<dynamic>>('listAutoFiles', treeUri);
    if (raw == null) return const [];
    return [
      for (final e in raw)
        if (e is Map)
          AutoBackupFile(
            name: e['name'] as String? ?? '',
            sizeBytes: (e['size'] as num?)?.toInt() ?? 0,
          ),
    ];
  }

  @override
  Future<bool> deleteFile({
    required String treeUri,
    required String name,
  }) async =>
      await _call<bool>('deleteFile', {
            'treeUri': treeUri,
            'name': name,
          }) ??
          false;

  @override
  Future<bool> setBackupJob(bool enabled) async =>
      await _call<bool>('setBackupJob', enabled) ?? false;
}

/// In-memory [AutoBackupBridge] for tests: [treeRoot] plays the picked
/// SAF folder — writes copy real files into it so validation tests see
/// genuine snapshots.
class FakeAutoBackupBridge extends AutoBackupBridge {
  FakeAutoBackupBridge({
    required this.treeRoot,
    this.pickResult,
    this.writable = true,
    this.writeResult = true,
  });

  /// Directory standing in for the SAF tree root.
  final Directory treeRoot;

  /// What `pickFolder` returns; null simulates a cancelled picker.
  AutoBackupFolder? pickResult;

  /// `folderWritable` answer.
  bool writable;

  /// `writeFile` answer when true it also copies the file into
  /// [treeRoot]; when false nothing is written.
  bool writeResult;

  int pickCalls = 0;
  int writableCalls = 0;
  final List<String> writes = [];
  final List<String> deletes = [];
  final List<bool> jobCalls = [];

  static bool isAutoName(String name) =>
      name.startsWith('orbit-auto-') && name.endsWith('.db');

  @override
  Future<AutoBackupFolder?> pickFolder() async {
    pickCalls++;
    return pickResult;
  }

  @override
  Future<bool> folderWritable(String treeUri) async {
    writableCalls++;
    return writable;
  }

  @override
  Future<bool> writeFile({
    required String treeUri,
    required String fileName,
    required String localPath,
  }) async {
    writes.add(fileName);
    if (!writeResult) return false;
    await File(localPath).copy(p.join(treeRoot.path, fileName));
    return true;
  }

  @override
  Future<List<AutoBackupFile>> listAutoFiles(String treeUri) async {
    if (!await treeRoot.exists()) return const [];
    final out = <AutoBackupFile>[];
    await for (final entity in treeRoot.list()) {
      if (entity is File && isAutoName(p.basename(entity.path))) {
        out.add(
          AutoBackupFile(
            name: p.basename(entity.path),
            sizeBytes: await entity.length(),
          ),
        );
      }
    }
    return out;
  }

  @override
  Future<bool> deleteFile({
    required String treeUri,
    required String name,
  }) async {
    if (!isAutoName(name)) return false;
    final file = File(p.join(treeRoot.path, name));
    if (!await file.exists()) return false;
    await file.delete();
    deletes.add(name);
    return true;
  }

  @override
  Future<bool> setBackupJob(bool enabled) async {
    jobCalls.add(enabled);
    return true;
  }
}

/// The app-wide auto-backup bridge. Tests override with a fake.
final autoBackupBridgeProvider = Provider<AutoBackupBridge>(
  (ref) => const ChannelAutoBackupBridge(),
);
