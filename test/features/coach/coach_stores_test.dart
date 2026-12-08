import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/features/backup/data/backup_service.dart';
import 'package:orbit/features/coach/data/coach_key_store.dart';
import 'package:orbit/features/coach/data/coach_settings.dart';
import 'package:orbit/features/insights/engine/insights_engine.dart';
import 'package:path/path.dart' as p;

import 'coach_fakes.dart';

void main() {
  group('CoachKeyStore contract', () {
    test('save, read, mask, remove', () async {
      final store = FakeCoachKeyStore();
      expect(await store.readKey(), isNull);

      const key = 'sk-or-v1-abcdef1234567890';
      await store.writeKey(key);
      expect(await store.readKey(), key);
      expect(maskCoachKey(key), 'sk-or-…7890');

      await store.deleteKey();
      expect(await store.readKey(), isNull);
    });

    test('maskCoachKey never shows more than the last 4 chars', () {
      expect(maskCoachKey('abc'), '…abc');
      expect(maskCoachKey('sk-or-abc'), endsWith('abc'));
      expect(maskCoachKey('sk-or-abc'), isNot(contains('sk-or-abc')));
    });
  });

  group('CoachSettingsStore', () {
    late Directory dir;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('orbit_coach_settings');
    });

    tearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    test('defaults when no file exists', () async {
      final settings = await CoachSettingsStore(dir).read();
      expect(settings.model, defaultCoachModel);
      expect(settings.period, InsightsPeriod.week);
      expect(settings.noticeSeen, isFalse);
    });

    test('round-trips model, period and noticeSeen', () async {
      final store = CoachSettingsStore(dir);
      await store.write(
        const CoachSettings(
          model: 'free/model:free',
          period: InsightsPeriod.thirtyDays,
          noticeSeen: true,
        ),
      );
      final settings = await store.read();
      expect(settings.model, 'free/model:free');
      expect(settings.period, InsightsPeriod.thirtyDays);
      expect(settings.noticeSeen, isTrue);
    });

    test('corrupt file falls back to defaults', () async {
      await dir.create(recursive: true);
      await File(p.join(dir.path, 'coach-settings.json'))
          .writeAsString('not json{{{');
      final settings = await CoachSettingsStore(dir).read();
      expect(settings.model, defaultCoachModel);
    });
  });

  group('backup excludes the coach key', () {
    test('exported snapshot contains no key material', () async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      final dir = await Directory.systemTemp.createTemp('orbit_coach_bk');
      AppDatabase? db;
      try {
        final key = 'sk-or-v1-SECRETKEYDO-NOT-BACKUP-0123456789';
        final store = FakeCoachKeyStore()..value = key;
        // The key lives ONLY in the fake secure store — the drift DB
        // knows nothing about it.
        db = AppDatabase.test(
          NativeDatabase(File(p.join(dir.path, 'orbit.sqlite'))),
        );
        await db.customSelect('SELECT 1').get();

        final service = BackupService(
          documentsDirectory: dir,
          databaseFileName: 'orbit.sqlite',
          schemaVersion: 4,
          reopenDatabase: () async {},
        );
        final snapshot = await service.createSnapshotFile(db);

        final bytes = await snapshot.readAsBytes();
        final asText = latin1.decode(bytes, allowInvalid: true);
        expect(asText, isNot(contains(key)));
        expect(asText, isNot(contains('SECRETKEYDO')));

        // No file in the documents dir may contain the key either.
        await for (final entity in dir.list(recursive: true)) {
          if (entity is File) {
            final content = await entity.readAsBytes();
            expect(
              latin1.decode(content, allowInvalid: true),
              isNot(contains(key)),
              reason: 'key found in ${entity.path}',
            );
          }
        }
        expect(await store.readKey(), key);
      } finally {
        await db?.close();
        if (await dir.exists()) await dir.delete(recursive: true);
      }
    });
  });
}
