import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/calendar_sync_service.dart';

/// Headless entry point for the native calendar-sync JobScheduler job
/// (`CalendarSyncJobService`). Runs while the app is closed: one sync
/// through the same service, then reports 'finished' so Kotlin can
/// dispose the engine and end the job. Annotated for AOT so the
/// snapshot keeps the symbol.
@pragma('vm:entry-point')
Future<void> calendarSyncEntry() async {
  WidgetsFlutterBinding.ensureInitialized();
  final container = ProviderContainer();
  const channel = MethodChannel('orbit/calendar_bg');
  try {
    await container.read(calendarSyncServiceProvider).syncIfEnabled();
  } catch (_) {
    // A failed background sync simply retries on the next trigger.
  } finally {
    container.dispose();
    try {
      await channel.invokeMethod<void>('finished');
    } catch (_) {
      // Channel gone (engine already destroyed): nothing to do.
    }
  }
}
