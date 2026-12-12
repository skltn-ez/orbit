import 'dart:convert';

import '../engine/sync_engine.dart';

/// `app_settings` keys for calendar sync (docs/calendar-sync/SPEC.md).
/// All state is JSON inside the key/value store, so a backup carries it.
const calendarSyncEnabledKey = 'calendarSync.enabled';
const calendarSyncCalendarIdKey = 'calendarSync.calendarId';
const calendarSyncStateKey = 'calendarSync.state';
const calendarSyncLastResultKey = 'calendarSync.lastResult';
const calendarSyncLastSyncKey = 'calendarSync.lastSyncMs';

/// Sync direction: 'both' | 'send' | 'fetch'; missing means 'both'.
const calendarSyncDirectionKey = 'calendarSync.direction';

/// One-time repair flag: '1' once every pre-DURATION-fix pair has been
/// re-pushed (see CalendarSyncService._repairPairs).
const calendarSyncRepairKey = 'calendarSync.repairV1';

/// The persisted sync state: the pair map plus bookkeeping.
class CalendarSyncState {
  const CalendarSyncState({
    this.pairs = const {},
    this.lastSyncMs,
  });

  /// `orbitKey -> SyncPair`.
  final Map<String, SyncPair> pairs;

  /// UTC ms of the last completed sync (display only).
  final int? lastSyncMs;

  static const empty = CalendarSyncState();

  String encode() => jsonEncode({
    'pairs': {
      for (final e in pairs.entries)
        e.key: {
          'ev': e.value.eventId,
          'os': e.value.os,
          'cs': e.value.cs,
          if (e.value.imported) 'i': 1,
        },
    },
    if (lastSyncMs != null) 'lastSyncMs': lastSyncMs,
  });

  static CalendarSyncState decode(String? raw) {
    if (raw == null || raw.isEmpty) return empty;
    try {
      final map = jsonDecode(raw);
      if (map is! Map) return empty;
      final rawPairs = map['pairs'];
      final pairs = <String, SyncPair>{};
      if (rawPairs is Map) {
        for (final e in rawPairs.entries) {
          final key = e.key;
          final v = e.value;
          if (key is! String || v is! Map) continue;
          final ev = (v['ev'] as num?)?.toInt();
          final os = v['os'];
          final cs = v['cs'];
          if (ev == null || os is! String || cs is! String) continue;
          pairs[key] = SyncPair(
            orbitKey: key,
            eventId: ev,
            os: os,
            cs: cs,
            imported: v['i'] == 1,
          );
        }
      }
      return CalendarSyncState(
        pairs: pairs,
        lastSyncMs: (map['lastSyncMs'] as num?)?.toInt(),
      );
    } on FormatException {
      return empty;
    }
  }
}
