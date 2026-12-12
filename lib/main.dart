import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/orbit_app.dart';
import 'features/calendar_sync/background.dart' as calendar_bg;

/// Keeps the headless JobScheduler entrypoint reachable so the AOT
/// snapshot retains the `calendarSyncEntry` symbol (its `vm:entry-point`
/// pragma does the rest).
final Object calendarSyncEntrypoint = calendar_bg.calendarSyncEntry;

void main() {
  runApp(const ProviderScope(child: OrbitApp()));
}
