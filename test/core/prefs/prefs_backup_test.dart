import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/prefs/prefs_repository.dart';
import 'package:orbit/features/backup/data/backup_service.dart';
import 'package:orbit/features/settings/data/settings_repository.dart';
import 'package:path/path.dart' as p;

/// The Preferences flags are plain `app_settings` rows, so a backup must
/// carry them untouched (docs/redesign/REDESIGN-SPEC.md §4, §8).
void main() {
  late Directory tempDir;
  late File dbFile;
  late AppDatabase db;
  AppDatabase? reopened;
  var safetyStamp = 1700000000000;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('orbit_prefs_backup');
    dbFile = File(p.join(tempDir.path, 'orbit.sqlite'));
    db = AppDatabase.test(NativeDatabase(dbFile));
    reopened = null;
    safetyStamp = 1700000000000;
  });

  tearDown(() async {
    for (final d in [db, ?reopened]) {
      try {
        await d.close();
      } on Object {
        // Already closed by the restore.
      }
    }
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  BackupService makeService() => BackupService(
    documentsDirectory: tempDir,
    databaseFileName: 'orbit.sqlite',
    schemaVersion: 8,
    nowMs: () => safetyStamp += 1000,
    reopenDatabase: () async {
      final next = AppDatabase.test(NativeDatabase(dbFile));
      await next.customSelect('SELECT 1').get();
      reopened = next;
    },
  );

  test('prefs flags survive export -> wipe -> restore', () async {
    // Every flag set to its non-default value, plus update.enabled off.
    final repo = PrefsRepository(SettingsRepository(db));
    await repo.set(prefsHapticsKey, false);
    await repo.set(prefsShrinkNavKey, false);
    await repo.set(prefsShowPausedKey, false);
    await repo.set(prefsOnlyTodayKey, true);
    await repo.set(prefsViewSwitcherKey, false);
    await repo.setValue(prefsWeekStartKey, 'sun');
    await repo.set(prefsTickEffectKey, false);
    await repo.set(prefsCompletedLastKey, true);
    await repo.set(prefsQuotesKey, false);
    await SettingsRepository(db).set('update.enabled', 'false');

    final backup = await makeService().createSnapshotFile(db);
    addTearDown(() async {
      if (await backup.exists()) await backup.delete();
    });

    await db.customStatement('DELETE FROM app_settings');
    await makeService().restoreFromFile(backupFile: backup, db: db);
    final restored = SettingsRepository(reopened!);

    for (final key in prefsFlagKeys) {
      expect(
        await restored.get(key),
        isNotNull,
        reason: '$key missing after restore',
      );
    }
    expect(
      await PrefsRepository(restored).get(prefsHapticsKey, fallback: true),
      isFalse,
    );
    expect(
      await PrefsRepository(restored).get(prefsShrinkNavKey, fallback: true),
      isFalse,
    );
    expect(
      await PrefsRepository(restored).get(prefsShowPausedKey, fallback: true),
      isFalse,
    );
    expect(
      await PrefsRepository(restored).get(prefsOnlyTodayKey, fallback: false),
      isTrue,
    );
    expect(
      await PrefsRepository(restored).get(prefsViewSwitcherKey, fallback: true),
      isFalse,
    );
    expect(await restored.get(prefsWeekStartKey), 'sun');
    expect(
      await PrefsRepository(restored).get(prefsTickEffectKey, fallback: true),
      isFalse,
    );
    expect(
      await PrefsRepository(
        restored,
      ).get(prefsCompletedLastKey, fallback: false),
      isTrue,
    );
    expect(
      await PrefsRepository(restored).get(prefsQuotesKey, fallback: true),
      isFalse,
    );
    expect(await restored.get('update.enabled'), 'false');
  });
}
