import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../appearance/providers/appearance_providers.dart'
    show settingsRepositoryProvider;
import '../../plan/data/plan_repository.dart';
import '../data/calendar_sync_service.dart';
import '../data/sync_state.dart';

/// What the Calendar sync section renders, derived from `app_settings`.
class CalendarSyncUi {
  const CalendarSyncUi({
    required this.enabled,
    this.calendarId,
    this.direction,
    this.lastResult,
    this.lastSyncMs,
  });

  final bool enabled;
  final int? calendarId;

  /// Raw `calendarSync.direction` value ('both'|'send'|'fetch', null = both).
  final String? direction;
  final String? lastResult;
  final int? lastSyncMs;
}

/// Live view of the sync settings rows.
final calendarSyncUiProvider = StreamProvider<CalendarSyncUi>((ref) {
  return ref.watch(settingsRepositoryProvider).watchAll().map((values) {
    final rawId = values[calendarSyncCalendarIdKey];
    final rawSync = values[calendarSyncLastSyncKey];
    return CalendarSyncUi(
      enabled: values[calendarSyncEnabledKey] == '1',
      calendarId: rawId == null ? null : int.tryParse(rawId),
      direction: values[calendarSyncDirectionKey],
      lastResult: values[calendarSyncLastResultKey],
      lastSyncMs: rawSync == null ? null : int.tryParse(rawSync),
    );
  });
});

/// App-start / resume / plan-edit triggers (spec PART 4). Watched once
/// from `OrbitApp`; keeps a debounced listener on the plan tables and an
/// [AppLifecycleListener] for resume. Every path funnels into
/// [CalendarSyncService.syncIfEnabled], which no-ops while disabled.
final calendarSyncAutoProvider = Provider<void>((ref) {
  final service = ref.watch(calendarSyncServiceProvider);
  final repo = ref.watch(planRepositoryProvider);

  Timer? debounce;
  void schedule() {
    debounce?.cancel();
    debounce = Timer(const Duration(seconds: 5), () {
      unawaited(service.syncIfEnabled());
    });
  }

  // skip(1): the first emission is the current state, not an edit — the
  // explicit start sync below covers it.
  final subItems = repo
      .watchItems(includeArchived: true)
      .skip(1)
      .listen((_) => schedule());
  final subEvents = repo.watchEvents().skip(1).listen((_) => schedule());
  final lifecycle = AppLifecycleListener(
    onResume: () => unawaited(service.syncIfEnabled()),
  );

  // App start.
  unawaited(service.syncIfEnabled());

  ref.onDispose(() {
    debounce?.cancel();
    subItems.cancel();
    subEvents.cancel();
    lifecycle.dispose();
  });
});

