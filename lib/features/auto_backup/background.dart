import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../backup/providers/backup_providers.dart'
    show appDocumentsDirProvider;
import 'providers/auto_backup_providers.dart';

/// Headless entry point for the native auto-backup JobScheduler job
/// (`AutoBackupJobService`). Runs while the app is closed: one due-check
/// through the same service, then reports 'finished' so Kotlin can
/// dispose the engine and end the job. Annotated for AOT so the
/// snapshot keeps the symbol.
@pragma('vm:entry-point')
Future<void> autoBackupEntry() async {
  WidgetsFlutterBinding.ensureInitialized();
  final container = ProviderContainer();
  const channel = MethodChannel('orbit/auto_backup_bg');
  try {
    // The service provider is null until the documents directory
    // resolves; await it so the headless run is never a silent no-op.
    await container.read(appDocumentsDirProvider.future);
    await container.read(autoBackupServiceProvider)?.runIfDue();
  } catch (_) {
    // A failed background backup simply retries on the next trigger.
  } finally {
    container.dispose();
    try {
      await channel.invokeMethod<void>('finished');
    } catch (_) {
      // Channel gone (engine already destroyed): nothing to do.
    }
  }
}
