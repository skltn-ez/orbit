import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/theme/orbit_theme.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/features/backup/data/backup_files.dart';
import 'package:orbit/features/backup/data/backup_service.dart';
import 'package:orbit/features/backup/providers/backup_providers.dart';
import 'package:orbit/features/settings/ui/backup_sheet.dart';
import 'package:path/path.dart' as p;

import '../../helpers/orbit_test_harness.dart';

class FakeGateway implements BackupFileGateway {
  PlatformFile? picked;
  String? savedName;
  Uint8List? savedBytes;

  @override
  Future<PlatformFile?> pickBackupFile() async => picked;

  @override
  Future<Uri?> saveBackupFile({
    required String fileName,
    required Uint8List bytes,
  }) async {
    savedName = fileName;
    savedBytes = bytes;
    return Uri.file('C:/fake/$fileName');
  }
}

class FakeService extends BackupService {
  FakeService(Directory documentsDirectory)
    : super(
        documentsDirectory: documentsDirectory,
        databaseFileName: 'orbit.sqlite',
        schemaVersion: 8,
        reopenDatabase: () async {},
      );

  final Completer<void> backupDone = Completer<void>();
  File? snapshot;
  bool marked = false;
  Object? restoreError;
  String? restoredFrom;

  @override
  Future<File> createSnapshotFile(AppDatabase db) async => snapshot!;

  @override
  Future<void> markBackupDone() async {
    marked = true;
    if (!backupDone.isCompleted) backupDone.complete();
  }

  @override
  Future<String> restoreFromFile({
    required File backupFile,
    required AppDatabase db,
  }) async {
    final error = restoreError;
    if (error != null) throw error;
    restoredFrom = backupFile.path;
    return 'C:/fake/safety.db';
  }
}

base class PickedFile extends PlatformFile {
  PickedFile(this.file);

  final File file;

  @override
  String get name => p.basename(file.path);

  @override
  Uri get uri => file.uri;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(useOrbitReducedMotion);

  final fixedInstant = DateTime.utc(2026, 3, 11, 2, 15);

  late AppDatabase db;
  late Directory tempDir;
  late File snapshot;
  late File pickedBackup;
  late FakeService service;
  late FakeGateway gateway;

  setUp(() async {
    db = AppDatabase.test(NativeDatabase.memory());
    tempDir = await Directory.systemTemp.createTemp('orbit_backup_sheet');
    snapshot = File(p.join(tempDir.path, 'snapshot.db'))
      ..writeAsBytesSync(Uint8List.fromList([1, 2, 3, 4]));
    pickedBackup = File(p.join(tempDir.path, 'picked.db'))
      ..writeAsBytesSync(Uint8List.fromList([9, 8, 7]));
    service = FakeService(tempDir)..snapshot = snapshot;
    gateway = FakeGateway();
  });

  tearDown(() async {
    try {
      await db.close();
    } on Object {
      // Already closed by disposeApp.
    }
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  Future<void> pumpSheet(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => fixedInstant),
          nowTickProvider.overrideWith((ref) => Stream.value(fixedInstant)),
          appDocumentsDirProvider.overrideWith((ref) async => tempDir),
          backupServiceProvider.overrideWithValue(service),
          backupGatewayProvider.overrideWithValue(gateway),
          lastBackupProvider.overrideWith((ref) async => null),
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

  testWidgets('opens with both actions and the last-backup line', (
    tester,
  ) async {
    await pumpSheet(tester);

    expect(find.text('Backup and restore'), findsOneWidget);
    expect(find.text('Back up now'), findsOneWidget);
    expect(find.text('Restore from backup'), findsOneWidget);
    expect(find.text('Last backup: never'), findsOneWidget);
    expect(find.text('Replace all data'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('Back up now exports and confirms', (tester) async {
    await pumpSheet(tester);

    await tester.runAsync(() async {
      await tester.tap(find.text('Back up now'));
      await service.backupDone.future;
      for (var i = 0; i < 100 && snapshot.existsSync(); i++) {
        await Future<void>.delayed(Duration.zero);
      }
      for (var i = 0; i < 5; i++) {
        await Future<void>.delayed(Duration.zero);
      }
    });
    await tester.pumpAndSettle();

    expect(service.marked, isTrue);
    expect(gateway.savedBytes, isNotNull);
    expect(gateway.savedName, isNotNull);
    expect(find.text('Backup saved.'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('Restore asks for confirmation and Cancel leaves data alone', (
    tester,
  ) async {
    gateway.picked = PickedFile(pickedBackup);
    await pumpSheet(tester);

    await tester.tap(find.text('Restore from backup'));
    await tester.pumpAndSettle();
    expect(find.text('Restore from backup?'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(find.text('Restore from backup?'), findsNothing);
    expect(service.restoredFrom, isNull);

    await disposeApp(tester);
  });

  testWidgets('Restore confirms and reports success', (tester) async {
    gateway.picked = PickedFile(pickedBackup);
    await pumpSheet(tester);

    await tester.tap(find.text('Restore from backup'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restore'));
    await tester.pumpAndSettle();

    expect(service.restoredFrom, pickedBackup.path);
    expect(find.text('Backup restored.'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('a cancelled picker leaves data alone', (tester) async {
    await pumpSheet(tester);

    await tester.tap(find.text('Restore from backup'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restore'));
    await tester.pumpAndSettle();

    expect(service.restoredFrom, isNull);
    expect(find.text('Backup restored.'), findsNothing);

    await disposeApp(tester);
  });

  testWidgets('a validation failure shows the safe message', (tester) async {
    service.restoreError = const BackupValidationException(
      'Not an Orbit backup.',
    );
    gateway.picked = PickedFile(pickedBackup);
    await pumpSheet(tester);

    await tester.tap(find.text('Restore from backup'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restore'));
    await tester.pumpAndSettle();

    expect(find.text('Not an Orbit backup.'), findsOneWidget);

    await disposeApp(tester);
  });
}
