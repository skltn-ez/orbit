import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/core/theme/orbit_theme.dart';
import 'package:orbit/features/auto_backup/data/auto_backup_bridge.dart';
import 'package:orbit/features/auto_backup/data/auto_backup_service.dart';
import 'package:orbit/features/auto_backup/providers/auto_backup_providers.dart';
import 'package:orbit/features/backup/data/backup_service.dart';
import 'package:orbit/features/backup/providers/backup_providers.dart';
import 'package:orbit/features/settings/data/settings_repository.dart';
import 'package:orbit/features/settings/ui/backup_sheet.dart';

import '../../helpers/orbit_test_harness.dart';

/// Deterministic service: the picker result and enabled writes are
/// recorded, settings keys are still written for real so the UI stream
/// reacts exactly like production. No snapshots, no native job.
class FakeAutoBackupService extends AutoBackupService {
  FakeAutoBackupService({
    required AppDatabase db,
    required Directory documentsDirectory,
    required SettingsRepository settings,
    required AutoBackupBridge bridge,
    required Clock clock,
  }) : _settings = settings,
       super(
         db: db,
         documentsDirectory: documentsDirectory,
         settings: settings,
         bridge: bridge,
         clock: clock,
       );

  final SettingsRepository _settings;

  AutoBackupFolder? pickResult;
  int pickCalls = 0;
  final List<bool> enabledWrites = [];
  int runCalls = 0;

  @override
  Future<AutoBackupFolder?> chooseFolder() async {
    pickCalls++;
    final folder = pickResult;
    if (folder != null) {
      await _settings.set(backupAutoTreeUriKey, folder.uri);
      await _settings.set(backupAutoFolderNameKey, folder.name);
    }
    return folder;
  }

  @override
  Future<void> setEnabled(bool enabled) async {
    enabledWrites.add(enabled);
    await _settings.set(backupAutoEnabledKey, enabled ? '1' : '0');
  }

  @override
  Future<AutoBackupResult> runIfDue({bool force = false}) async {
    runCalls++;
    return const AutoBackupResult(attempted: false, ok: false);
  }
}

class _FakeBackupGateway implements BackupFileGateway {
  @override
  Future<PlatformFile?> pickBackupFile() async => null;

  @override
  Future<Uri?> saveBackupFile({
    required String fileName,
    required Uint8List bytes,
  }) async => null;
}

void main() {
  setUp(useOrbitReducedMotion);

  final fixedInstant = DateTime.utc(2026, 3, 11, 2, 15); // 08:00 KTM

  late AppDatabase db;
  late Directory tempDir;
  late Directory treeRoot;
  late BackupService backupService;
  late FakeAutoBackupService autoService;
  late SettingsRepository settings;

  setUp(() async {
    db = AppDatabase.test(NativeDatabase.memory());
    tempDir = await Directory.systemTemp.createTemp('orbit_autobk_sheet');
    treeRoot = await Directory.systemTemp.createTemp('orbit_autobk_tree');
    settings = SettingsRepository(db);
    backupService = BackupService(
      documentsDirectory: tempDir,
      databaseFileName: 'orbit.sqlite',
      schemaVersion: 8,
      reopenDatabase: () async {},
    );
    autoService = FakeAutoBackupService(
      db: db,
      documentsDirectory: tempDir,
      settings: settings,
      bridge: FakeAutoBackupBridge(treeRoot: treeRoot),
      clock: () => fixedInstant,
    );
  });

  tearDown(() async {
    try {
      await db.close();
    } on Object {
      // Already closed by disposeApp.
    }
    for (final dir in [tempDir, treeRoot]) {
      if (await dir.exists()) await dir.delete(recursive: true);
    }
  });

  Future<void> pumpSheet(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => fixedInstant),
          nowTickProvider.overrideWith((ref) => Stream.value(fixedInstant)),
          appDocumentsDirProvider.overrideWith((ref) async => tempDir),
          backupServiceProvider.overrideWithValue(backupService),
          backupGatewayProvider.overrideWithValue(_FakeBackupGateway()),
          lastBackupProvider.overrideWith((ref) async => null),
          autoBackupServiceProvider.overrideWithValue(autoService),
        ],
        child: MaterialApp(
          theme: buildOrbitTheme(),
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  key: const Key('open-backup'),
                  onPressed: () => BackupSheet.show(context),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-backup')));
    await tester.pumpAndSettle();
  }

  Future<void> disposeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await tester.runAsync(() => db.close());
  }

  Future<void> seedSettings(
    WidgetTester tester,
    Map<String, String> values,
  ) async {
    await tester.runAsync(() async {
      for (final e in values.entries) {
        await settings.set(e.key, e.value);
      }
    });
  }

  testWidgets('switch off with no folder opens the picker; cancel keeps '
      'it off', (tester) async {
    autoService.pickResult = null;
    await pumpSheet(tester);

    expect(find.text('Automatic backup'), findsWidgets);
    expect(find.text('No folder picked'), findsOneWidget);
    expect(find.text('No backup yet'), findsOneWidget);

    await tester.tap(find.byKey(const Key('auto-backup-switch')));
    await tester.pumpAndSettle();

    expect(autoService.pickCalls, 1);
    expect(autoService.enabledWrites, isEmpty);
    expect(
      tester.widget<Switch>(find.byKey(const Key('auto-backup-switch'))).value,
      isFalse,
    );
    expect(await settings.get(backupAutoEnabledKey), isNull);

    await disposeApp(tester);
  });

  testWidgets('picking a folder turns the switch on and shows its name', (
    tester,
  ) async {
    autoService.pickResult = const AutoBackupFolder(
      uri: 'content://tree/orbit-backups',
      name: 'Orbit backups',
    );
    await pumpSheet(tester);

    await tester.tap(find.byKey(const Key('auto-backup-switch')));
    await tester.pumpAndSettle();

    expect(autoService.pickCalls, 1);
    expect(autoService.enabledWrites, [true]);
    expect(await settings.get(backupAutoEnabledKey), '1');
    expect(await settings.get(backupAutoTreeUriKey),
        'content://tree/orbit-backups');
    expect(find.text('Orbit backups'), findsOneWidget);
    expect(
      tester.widget<Switch>(find.byKey(const Key('auto-backup-switch'))).value,
      isTrue,
    );

    await disposeApp(tester);
  });

  testWidgets('folder row re-picks without touching the switch', (
    tester,
  ) async {
    await seedSettings(tester, {
      backupAutoEnabledKey: '1',
      backupAutoTreeUriKey: 'content://tree/old',
      backupAutoFolderNameKey: 'Old folder',
    });
    autoService.pickResult = const AutoBackupFolder(
      uri: 'content://tree/new',
      name: 'New folder',
    );
    await pumpSheet(tester);

    expect(find.text('Old folder'), findsOneWidget);
    await tester.tap(find.byKey(const Key('auto-backup-folder')));
    await tester.pumpAndSettle();

    expect(autoService.pickCalls, 1);
    expect(autoService.enabledWrites, isEmpty);
    expect(await settings.get(backupAutoTreeUriKey), 'content://tree/new');
    expect(find.text('New folder'), findsOneWidget);
    expect(find.text('Backup folder updated'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('status line shows the last backup and kept count', (
    tester,
  ) async {
    await seedSettings(tester, {
      backupAutoLastMsKey: '${fixedInstant.millisecondsSinceEpoch}',
      backupAutoLastResultKey: '{"ok":true,"kept":7}',
    });
    await pumpSheet(tester);

    expect(
      find.textContaining('Last auto backup today 08:00'),
      findsOneWidget,
    );
    expect(find.textContaining('7 kept'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('status line shows the failure reason', (tester) async {
    await seedSettings(tester, {
      backupAutoLastResultKey:
          '{"ok":false,"error":"Folder unavailable: pick it again"}',
    });
    await pumpSheet(tester);

    expect(
      find.text('Folder unavailable: pick it again'),
      findsOneWidget,
    );

    await disposeApp(tester);
  });
}
