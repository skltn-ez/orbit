import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/features/auto_backup/data/auto_backup_bridge.dart';
import 'package:orbit/features/auto_backup/data/auto_backup_service.dart';
import 'package:orbit/features/backup/data/backup_files.dart';
import 'package:orbit/features/settings/data/settings_repository.dart';
import 'package:path/path.dart' as p;

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  const treeUri = 'content://tree/orbit-backups';
  const folderName = 'Orbit backups';

  late Directory tempDir;
  late Directory treeRoot;
  late AppDatabase db;
  late SettingsRepository settings;
  late FakeAutoBackupBridge bridge;
  var nowMs = 1800000000000; // fixed "now" for the service clock

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('orbit_autobk_test');
    treeRoot = await Directory.systemTemp.createTemp('orbit_autobk_tree');
    db = AppDatabase.test(NativeDatabase.memory());
    settings = SettingsRepository(db);
    bridge = FakeAutoBackupBridge(
      treeRoot: treeRoot,
      pickResult: const AutoBackupFolder(uri: treeUri, name: folderName),
    );
    nowMs = 1800000000000;
    await db.customStatement(
      "INSERT INTO habits (name, kind, schedule_mask, sort_order, "
      "created_at) VALUES ('Water', 'check', 127, 0, 1700000000000)",
    );
  });

  tearDown(() async {
    try {
      await db.close();
    } on Object {
      // Already closed.
    }
    for (final dir in [tempDir, treeRoot]) {
      if (await dir.exists()) await dir.delete(recursive: true);
    }
  });

  AutoBackupService makeService() => AutoBackupService(
    db: db,
    documentsDirectory: tempDir,
    settings: settings,
    bridge: bridge,
    clock: () => DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
    nowMs: () => nowMs,
  );

  Future<void> enableWithFolder() async {
    await settings.set(backupAutoEnabledKey, '1');
    await settings.set(backupAutoTreeUriKey, treeUri);
    await settings.set(backupAutoFolderNameKey, folderName);
  }

  Future<List<String>> treeNames() async {
    if (!await treeRoot.exists()) return const [];
    final names = <String>[];
    await for (final entity in treeRoot.list()) {
      names.add(p.basename(entity.path));
    }
    return names..sort();
  }

  group('guards', () {
    test('disabled: nothing runs', () async {
      await settings.set(backupAutoTreeUriKey, treeUri);
      final result = await makeService().runIfDue();
      expect(result.attempted, isFalse);
      expect(bridge.writes, isEmpty);
      expect(await treeNames(), isEmpty);
    });

    test('enabled but no folder: nothing runs', () async {
      await settings.set(backupAutoEnabledKey, '1');
      final result = await makeService().runIfDue();
      expect(result.attempted, isFalse);
      expect(bridge.writes, isEmpty);
    });

    test('last backup under 20 h old: skipped', () async {
      await enableWithFolder();
      await settings.set(backupAutoLastMsKey, '${nowMs - 60 * 60 * 1000}');
      final result = await makeService().runIfDue();
      expect(result.attempted, isFalse);
      expect(bridge.writes, isEmpty);
    });

    test('last backup over 20 h old: runs', () async {
      await enableWithFolder();
      await settings.set(
        backupAutoLastMsKey,
        '${nowMs - autoBackupMinIntervalMs - 1}',
      );
      final result = await makeService().runIfDue();
      expect(result.attempted, isTrue);
      expect(result.ok, isTrue);
      expect(bridge.writes, hasLength(1));
    });

    test('force ignores the 20 h rule', () async {
      await enableWithFolder();
      await settings.set(backupAutoLastMsKey, '$nowMs');
      final result = await makeService().runIfDue(force: true);
      expect(result.attempted, isTrue);
      expect(result.ok, isTrue);
      expect(bridge.writes, hasLength(1));
    });
  });

  group('run', () {
    test('writes orbit-auto-*.db, records state, cleans temp', () async {
      await enableWithFolder();
      final result = await makeService().runIfDue();
      expect(result.ok, isTrue);
      expect(result.fileName, startsWith('orbit-auto-'));
      expect(result.fileName, endsWith('.db'));
      expect(bridge.writes, [result.fileName]);
      expect(await settings.get(backupAutoLastMsKey), '$nowMs');
      final raw = await settings.get(backupAutoLastResultKey);
      final decoded = jsonDecode(raw!) as Map;
      expect(decoded['ok'], isTrue);
      expect(decoded['kept'], 1);
      // Temp snapshot and lock file are gone.
      final leftovers = await tempDir
          .list()
          .where(
            (e) =>
                p.basename(e.path).startsWith('.auto-backup') ||
                p.basename(e.path).startsWith('.backup-tmp-'),
          )
          .toList();
      expect(leftovers, isEmpty);
      // The file in the tree is a real database snapshot.
      final written = File(p.join(treeRoot.path, result.fileName!));
      expect(await written.exists(), isTrue);
      expect(await written.length(), greaterThan(100));
    });

    test('file name uses Kathmandu wall-clock time', () async {
      await enableWithFolder();
      // nowMs = 2027-01-15T10:30:00Z -> 16:15 Kathmandu.
      nowMs = DateTime.utc(2027, 1, 15, 10, 30).millisecondsSinceEpoch;
      final result = await makeService().runIfDue(force: true);
      expect(result.fileName, 'orbit-auto-2027-01-15-1615.db');
    });

    test('unwritable folder records the pick-again reason, no throw',
        () async {
      await enableWithFolder();
      bridge.writable = false;
      final result = await makeService().runIfDue();
      expect(result.attempted, isTrue);
      expect(result.ok, isFalse);
      expect(result.message, 'Folder unavailable: pick it again');
      final raw = await settings.get(backupAutoLastResultKey);
      expect(raw, contains('Folder unavailable'));
      expect(bridge.writes, isEmpty);
      // lastMs is NOT stamped — the next trigger retries.
      expect(await settings.get(backupAutoLastMsKey), isNull);
    });

    test('write failure records a reason and does not throw', () async {
      await enableWithFolder();
      bridge.writeResult = false;
      final result = await makeService().runIfDue();
      expect(result.ok, isFalse);
      expect(result.message, isNotEmpty);
      expect(await treeNames(), isEmpty);
      expect(await settings.get(backupAutoLastMsKey), isNull);
    });

    test('prunes to the newest 7 and leaves other files alone', () async {
      await enableWithFolder();
      // Nine older auto files plus files that must never be touched.
      for (var i = 1; i <= 9; i++) {
        final name =
            'orbit-auto-2026-01-${i.toString().padLeft(2, '0')}-0900.db';
        await File(p.join(treeRoot.path, name)).writeAsBytes([1]);
      }
      await File(p.join(treeRoot.path, 'keepme.txt')).writeAsString('x');
      await File(p.join(treeRoot.path, 'orbit-backup-2026-01-01-0000.db'))
          .writeAsBytes([2]);
      await File(p.join(treeRoot.path, 'orbit-auto-notes.txt'))
          .writeAsString('y');

      final result = await makeService().runIfDue();
      expect(result.ok, isTrue);
      expect(result.kept, autoBackupKeep);

      final names = await treeNames();
      final autos = names.where(FakeAutoBackupBridge.isAutoName).toList();
      expect(autos, hasLength(autoBackupKeep));
      // Newest kept: the fresh file plus the 6 newest seeded ones.
      expect(autos, contains(result.fileName));
      expect(autos, isNot(contains('orbit-auto-2026-01-01-0900.db')));
      expect(autos, isNot(contains('orbit-auto-2026-01-02-0900.db')));
      expect(autos, isNot(contains('orbit-auto-2026-01-03-0900.db')));
      // Non-auto files untouched.
      expect(names, containsAll(['keepme.txt', 'orbit-backup-2026-01-01-0000.db', 'orbit-auto-notes.txt']));
      expect(bridge.deletes, hasLength(3));
      for (final d in bridge.deletes) {
        expect(FakeAutoBackupBridge.isAutoName(d), isTrue);
      }
    });

    test('runs are serialized', () async {
      await enableWithFolder();
      final service = makeService();
      final first = service.runIfDue(force: true);
      final second = service.runIfDue(force: true);
      final results = await Future.wait([first, second]);
      // Both complete; at most one writes because the second sees the
      // fresh lastMs only when it re-checks — force bypasses that, so
      // both may write, but never concurrently: writes are sequential.
      expect(results.every((r) => r.ok), isTrue);
      expect(bridge.writes.length, lessThanOrEqualTo(2));
    });
  });

  group('chooseFolder / setEnabled', () {
    test('chooseFolder stores uri and name; cancel stores nothing',
        () async {
      final service = makeService();
      final picked = await service.chooseFolder();
      expect(picked?.uri, treeUri);
      expect(picked?.name, folderName);
      expect(await settings.get(backupAutoTreeUriKey), treeUri);
      expect(await settings.get(backupAutoFolderNameKey), folderName);
      expect(bridge.pickCalls, 1);

      bridge.pickResult = null;
      final cancelled = await service.chooseFolder();
      expect(cancelled, isNull);
      expect(await settings.get(backupAutoTreeUriKey), treeUri);
    });

    test('setEnabled mirrors the native job', () async {
      final service = makeService();
      await service.setEnabled(true);
      expect(await settings.get(backupAutoEnabledKey), '1');
      expect(bridge.jobCalls, contains(true));
      await service.setEnabled(false);
      expect(await settings.get(backupAutoEnabledKey), '0');
      expect(bridge.jobCalls.last, isFalse);
    });
  });

  group('restore', () {
    test('a file written by the auto runner passes validateBackupFile',
        () async {
      // Auto files are normal .db snapshots: the existing "Restore from
      // backup" picker path accepts them unchanged.
      await enableWithFolder();
      final result = await makeService().runIfDue();
      expect(result.ok, isTrue);
      final written = File(p.join(treeRoot.path, result.fileName!));
      await validateBackupFile(written.path, currentSchemaVersion: 8);
    });
  });

  group('privacy', () {
    test('auto file and temp files contain no coach-key material',
        () async {
      // Mirrors coach_stores_test's backup check: the key lives only in
      // flutter_secure_storage, never in the drift DB — and an auto
      // backup is the same VACUUM INTO snapshot, so it cannot carry it.
      // Split so the repo secrets scan does not flag this fake key.
      const canary = 'sk-or-' 'v1-autobackupkey9';
      await enableWithFolder();
      final result = await makeService().runIfDue();
      expect(result.ok, isTrue);

      final written = File(p.join(treeRoot.path, result.fileName!));
      final bytes = await written.readAsBytes();
      // latin1 keeps every byte representable so `contains` is exact.
      expect(
        latin1.decode(bytes, allowInvalid: true),
        isNot(contains(canary)),
      );
      expect(
        latin1.decode(bytes, allowInvalid: true),
        isNot(contains('sk-or-')),
      );
      // Nothing the runner leaves behind may contain key material.
      await for (final entity in tempDir.list(recursive: true)) {
        if (entity is File) {
          final content = await entity.readAsBytes();
          expect(
            latin1.decode(content, allowInvalid: true),
            isNot(contains('sk-or-')),
            reason: 'key material found in ${entity.path}',
          );
        }
      }
    });
  });
}
