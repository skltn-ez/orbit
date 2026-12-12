import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/time/clock.dart';
import '../../../core/time/kathmandu_day.dart';
import '../../../core/utils/local_clock.dart';
import '../../appearance/providers/appearance_providers.dart'
    show settingsRepositoryProvider;
import '../../habits/engine/habit_engine.dart' show addDays;
import '../../plan/data/plan_repository.dart';
import '../../settings/data/settings_repository.dart';
import 'calendar_bridge.dart';
import 'sync_state.dart';
import '../engine/sync_engine.dart';

/// What one sync run produced, for the UI's result line.
class SyncSummary {
  const SyncSummary({
    required this.counts,
    required this.resultLine,
    this.permissionDenied = false,
  });

  final SyncCounts counts;
  final String resultLine;

  /// True when the run stopped because calendar permission is missing.
  final bool permissionDenied;
}

/// Why [CalendarSyncService.setEnabled] refused to turn sync on.
enum EnableFailure { permissionDenied, noCalendar }

class EnableResult {
  const EnableResult._(this.failure);

  const EnableResult.ok() : failure = null;

  final EnableFailure? failure;

  bool get ok => failure == null;
}

/// Drives the two-way Plan <-> calendar sync: loads Orbit rows and the
/// stored state, runs the pure [computeSync] engine, applies the
/// mutations to drift and the pushes through [CalendarBridge], then
/// persists the next [CalendarSyncState]. Never throws — failures come
/// back as a [SyncSummary] with zero counts or an [EnableResult].
class CalendarSyncService {
  CalendarSyncService({
    required SettingsRepository settings,
    required PlanRepository plan,
    required CalendarBridge bridge,
    required Clock clock,
  }) : _settings = settings,
       _plan = plan,
       _bridge = bridge,
       _clock = clock;

  final SettingsRepository _settings;
  final PlanRepository _plan;
  final CalendarBridge _bridge;
  final Clock _clock;

  /// Serializes sync runs: triggers (resume, post-edit, Sync now, the
  /// background job) can overlap, and each run must see a consistent
  /// snapshot of Orbit rows, calendar events and stored state.
  Future<void> _tail = Future.value();

  Future<T> _enqueue<T>(Future<T> Function() run) {
    final result = _tail.then((_) => run());
    _tail = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<bool> _enabled() async =>
      await _settings.get(calendarSyncEnabledKey) == '1';

  Future<int?> _calendarId() async {
    final raw = await _settings.get(calendarSyncCalendarIdKey);
    return raw == null ? null : int.tryParse(raw);
  }

  Future<CalendarSyncState> _loadState() async =>
      CalendarSyncState.decode(await _settings.get(calendarSyncStateKey));

  /// The stored direction; anything but 'send'/'fetch' means two-way.
  Future<SyncDirection> _direction() async {
    return switch (await _settings.get(calendarSyncDirectionKey)) {
      'send' => SyncDirection.send,
      'fetch' => SyncDirection.fetch,
      _ => SyncDirection.both,
    };
  }

  /// Stores the direction picked in the sync section and re-syncs.
  Future<void> setDirection(SyncDirection direction) async {
    await _settings.set(calendarSyncDirectionKey, direction.name);
    unawaited(syncIfEnabled());
  }

  Future<void> _saveState(CalendarSyncState state) =>
      _settings.set(calendarSyncStateKey, state.encode());

  /// Writable calendars for the picker.
  Future<List<CalCalendar>> calendars() => _bridge.listCalendars();

  /// Turns sync on or off. Enabling requests the calendar permissions
  /// first and needs a chosen calendar; disabling always succeeds and
  /// cancels the background job (pairs are kept for re-enable).
  Future<EnableResult> setEnabled(bool enabled) async {
    if (!enabled) {
      await _settings.set(calendarSyncEnabledKey, '0');
      await _bridge.setSyncJob(false);
      return const EnableResult.ok();
    }
    if (!await _bridge.hasPermissions()) {
      final granted = await _bridge.requestPermissions();
      if (!granted || !await _bridge.hasPermissions()) {
        return const EnableResult._(EnableFailure.permissionDenied);
      }
    }
    if (await _calendarId() == null) {
      // Enabled flag stays off until the user picks a calendar —
      // selectCalendar() turns it on.
      return const EnableResult._(EnableFailure.noCalendar);
    }
    await _settings.set(calendarSyncEnabledKey, '1');
    await _bridge.setSyncJob(true);
    unawaited(syncIfEnabled());
    return const EnableResult.ok();
  }

  /// Stores the chosen calendar and turns sync on (the picker is only
  /// reachable from the sync section, so picking always enables).
  Future<void> selectCalendar(int calendarId) async {
    await _settings.set(calendarSyncCalendarIdKey, '$calendarId');
    await _settings.set(calendarSyncEnabledKey, '1');
    await _bridge.setSyncJob(true);
    unawaited(syncIfEnabled());
  }

  /// Runs a sync when enabled with a calendar chosen and permission
  /// granted. Safe to call from every trigger; runs are serialized.
  Future<void> syncIfEnabled() async {
    if (!await _enabled()) return;
    if (await _calendarId() == null) return;
    if (!await _bridge.hasPermissions()) return;
    await _enqueue(_runSync);
  }

  /// The "Sync now" button: runs regardless of the enabled flag being
  /// mirrored (the section only shows it while enabled).
  Future<SyncSummary?> syncNow() async {
    if (!await _enabled() || await _calendarId() == null) return null;
    if (!await _bridge.hasPermissions()) {
      return const SyncSummary(
        counts: SyncCounts(),
        resultLine: '',
        permissionDenied: true,
      );
    }
    return _enqueue(_runSync);
  }

  Future<SyncSummary> _runSync() async {
    _pendingPairs.clear();
    _pendingManaged.clear();
    final calendarId = await _calendarId();
    if (calendarId == null) {
      return const SyncSummary(counts: SyncCounts(), resultLine: '');
    }
    await _bridge.setSyncJob(true);

    // Fail-safe: a missing/unreadable calendar must abort BEFORE any
    // mutation — an empty read would look like "every paired event was
    // deleted" and archive the whole plan (spec PART 5 / restore).
    final calendars = await _bridge.listCalendars();
    if (!calendars.any((c) => c.id == calendarId)) {
      return const SyncSummary(
        counts: SyncCounts(),
        resultLine: 'Calendar unavailable',
      );
    }

    final state = await _loadState();
    final items = await _orbitItems();
    final events = await _orbitEvents();
    final today = KathmanduDay.dayKey(_clock());
    final windowStart = kathmanduWallToUtcMs(addDays(today, -7), 0);
    final windowEnd = kathmanduWallToUtcMs(addDays(today, 91), 0);
    final calEvents = await _bridge.readEvents(
      calendarId: calendarId,
      windowStartUtcMs: windowStart,
      windowEndUtcMs: windowEnd,
    );
    if (calEvents == null) {
      return const SyncSummary(
        counts: SyncCounts(),
        resultLine: 'Calendar read failed',
      );
    }
    // Expanded instances feed the repeat-import path; a failed read
    // must abort like a failed events read — an empty list would look
    // like "every series lost its occurrences" and delete the rows.
    final instances = await _bridge.readInstances(
      calendarId: calendarId,
      windowStartUtcMs: windowStart,
      windowEndUtcMs: windowEnd,
    );
    if (instances == null) {
      return const SyncSummary(
        counts: SyncCounts(),
        resultLine: 'Calendar read failed',
      );
    }

    final direction = await _direction();
    final outcome = computeSync(
      SyncInput(
        items: items,
        events: events,
        calendarEvents: calEvents,
        pairs: state.pairs,
        today: today,
        direction: direction,
        instances: instances,
        managed: state.managed,
        calDeleted: state.calDeleted,
      ),
    );

    await _applyMutations(outcome.mutations);
    final pairs = await _executePushes(
      outcome.pushes,
      outcome.pairs,
      state.pairs,
      calendarId,
    );

    // One-time repair: pairs written before the DURATION fix hold
    // calendar rows that never expand, and nothing on either side
    // changed so the engine pushes no update. Re-push every pair once;
    // the flag is set only when all of them succeeded so a failure
    // retries on the next run. Fetch mode never pushes, so the repair
    // does not run there — and must not set its flag either.
    if (direction != SyncDirection.fetch &&
        await _settings.get(calendarSyncRepairKey) != '1' &&
        await _repairPairs(pairs, calendarId)) {
      await _settings.set(calendarSyncRepairKey, '1');
    }

    final nowMs = _clock().millisecondsSinceEpoch;
    var resultLine = _resultLine(outcome.counts);
    // "0 sent" reads as broken when everything is already linked; say
    // how many plans the calendar holds in sync.
    final linked = pairs.values.where((p) => p.eventId > 0).length;
    if (linked > 0) resultLine = '$linked in sync · $resultLine';
    final managed = <String, Map<String, int>>{
      for (final e in outcome.managed.entries)
        e.key: Map.of(e.value),
    };
    for (final e in _pendingManaged.entries) {
      managed.putIfAbsent(e.key, () => {}).addAll(e.value);
    }
    _pendingManaged.clear();
    await _saveState(
      CalendarSyncState(
        pairs: pairs,
        managed: managed,
        calDeleted: outcome.calDeleted,
        lastSyncMs: nowMs,
      ),
    );
    await _settings.set(calendarSyncLastResultKey, resultLine);
    await _settings.set(calendarSyncLastSyncKey, '$nowMs');
    return SyncSummary(counts: outcome.counts, resultLine: resultLine);
  }

  /// Pushes a normal update for every paired Orbit row. Returns true
  /// when every attempted write succeeded (or there was nothing to
  /// repair). Orbit rows are re-read because [_applyMutations] may have
  /// changed them since the engine's snapshot.
  Future<bool> _repairPairs(
    Map<String, SyncPair> pairs,
    int calendarId,
  ) async {
    final items = await _orbitItems();
    final events = await _orbitEvents();
    final itemById = {for (final i in items) i.id: i};
    final eventById = {for (final e in events) e.id: e};
    final today = KathmanduDay.dayKey(_clock());
    var allOk = true;
    for (final pair in pairs.values) {
      if (pair.eventId <= 0) continue;
      final CalEventWrite? write;
      if (pair.orbitKey.startsWith('item:')) {
        final item = itemById[int.tryParse(pair.orbitKey.substring(5)) ?? -1];
        if (item == null || item.archived || item.weekdayMask == 0) continue;
        write = writeForItem(item, today);
      } else if (pair.orbitKey.startsWith('event:')) {
        final e = eventById[int.tryParse(pair.orbitKey.substring(6)) ?? -1];
        if (e == null) continue;
        write = writeForEvent(e);
      } else {
        continue;
      }
      if (write == null) continue;
      final id = await _bridge.upsertEvent(
        id: pair.eventId,
        calendarId: calendarId,
        write: write,
      );
      if (id < 0) allOk = false;
    }
    return allOk;
  }

  /// "12 sent, 3 imported, 1 skipped (4 all-day, 2 repeat rules)" +
  /// optional conflict/removed tails. At most two skip reasons are
  /// named, biggest first, then "+N other" for the rest.
  static String _resultLine(SyncCounts c) {
    var base =
        '${c.sent} sent, ${c.imported} imported, '
        '${c.skipped} skipped';
    if (c.skipped > 0 && c.skipReasons.isNotEmpty) {
      final reasons =
          c.skipReasons.entries.toList()
            ..sort(
              (a, b) =>
                  b.value != a.value ? b.value - a.value : a.key.compareTo(b.key),
            );
      final shown = reasons.take(2).toList();
      final rest = c.skipped - shown.fold<int>(0, (s, e) => s + e.value);
      final parts = [
        for (final e in shown) _skipLabel(e.key, e.value),
        if (rest > 0) '+$rest other',
      ];
      base += ' (${parts.join(', ')})';
    }
    final parts = [base];
    if (c.conflicts > 0) {
      parts.add(
        '${c.conflicts} conflict${c.conflicts == 1 ? '' : 's'}, kept Orbit',
      );
    }
    if (c.removed > 0) {
      parts.add('${c.removed} removed');
    }
    return parts.join(', ');
  }

  /// "12 all-day" / "1 repeat rule" for one skip bucket.
  static String _skipLabel(String key, int n) {
    final label = switch (key) {
      kSkipAllDay => 'all-day',
      kSkipRepeat => n == 1 ? 'repeat rule' : 'repeat rules',
      kSkipOccurrence =>
        n == 1 ? 'changed occurrence' : 'changed occurrences',
      kSkipMidnight => n == 1 ? 'crosses midnight' : 'cross midnight',
      kSkipWindow => 'outside window',
      _ => 'unmappable',
    };
    return '$n $label';
  }

  Future<List<OrbitPlanItem>> _orbitItems() async {
    final rows = await _plan.getItems(includeArchived: true);
    return [
      for (final i in rows)
        OrbitPlanItem(
          id: i.id,
          name: i.name,
          kind: i.kind,
          weekdayMask: i.weekdayMask,
          startMinute: i.startMinute,
          endMinute: i.endMinute,
          location: i.location,
          note: i.note,
          validFrom: i.validFrom,
          validUntil: i.validUntil,
          archived: i.archivedAt != null,
          createdDay: KathmanduDay.dayKey(
            orbitNow(
              DateTime.fromMillisecondsSinceEpoch(i.createdAt, isUtc: true),
            ),
          ),
        ),
    ];
  }

  Future<List<OrbitPlanEvent>> _orbitEvents() async {
    final rows = await _plan.getEvents();
    return [
      for (final e in rows)
        OrbitPlanEvent(
          id: e.id,
          name: e.name,
          kind: e.kind,
          day: e.day,
          startMinute: e.startMinute,
          endMinute: e.endMinute,
          location: e.location,
          note: e.note,
        ),
    ];
  }

  Future<void> _applyMutations(List<OrbitMutation> mutations) async {
    for (final m in mutations) {
      switch (m) {
        case MutArchiveItem(:final id):
          await _plan.archiveItem(id);
        case MutDeleteEventRow(:final id):
          await _plan.deleteEvent(id);
        case MutUpdateItem():
          await _plan.updateItem(
            m.id,
            name: m.name,
            weekdayMask: m.weekdayMask,
            startMinute: m.startMinute,
            endMinute: m.endMinute,
            location: m.location == null
                ? const Value(null)
                : Value(m.location),
            validUntil: m.clearValidUntil
                ? const Value(null)
                : (m.validUntil == null
                      ? const Value.absent()
                      : Value(m.validUntil)),
          );
        case MutUpdateEventRow():
          await _plan.updateEvent(
            m.id,
            name: m.name,
            day: m.day,
            startMinute: m.startMinute,
            endMinute: m.endMinute,
            location: m.location == null
                ? const Value(null)
                : Value(m.location),
          );
        case MutCreateItem():
          final id = await _plan.addItem(
            name: m.name,
            kind: 'other',
            weekdayMask: m.weekdayMask,
            startMinute: m.startMinute,
            endMinute: m.endMinute,
            location: m.location,
            validUntil: m.validUntil,
          );
          _pendingPairs['item:$id'] = SyncPair(
            orbitKey: 'item:$id',
            eventId: m.calendarEventId,
            os: m.importOs,
            cs: m.importCs,
            imported: true,
          );
        case MutCreateEventRow():
          final id = await _plan.addEvent(
            name: m.name,
            kind: 'other',
            day: m.day,
            startMinute: m.startMinute,
            endMinute: m.endMinute,
            location: m.location,
          );
          _pendingPairs['event:$id'] = SyncPair(
            orbitKey: 'event:$id',
            eventId: m.calendarEventId,
            os: m.importOs,
            cs: m.importCs,
            imported: true,
          );
        case MutCreateManagedEvent():
          final id = await _plan.addEvent(
            name: m.name,
            kind: 'other',
            day: m.day,
            startMinute: m.startMinute,
            endMinute: m.endMinute,
            location: m.location,
          );
          _pendingManaged.putIfAbsent(m.seriesKey, () => {})[m.occKey] = id;
      }
    }
  }

  /// Pairs registered by import mutations during [_applyMutations];
  /// merged into the outcome pairs by [_executePushes].
  final Map<String, SyncPair> _pendingPairs = {};

  /// Managed rows registered by [MutCreateManagedEvent] during
  /// [_applyMutations]; merged into the outcome managed map on save.
  final Map<String, Map<String, int>> _pendingManaged = {};

  /// Executes the push ops and returns the pair map to persist.
  /// Failed ops revert their pair to the pre-sync snapshot so the next
  /// run retries the change.
  Future<Map<String, SyncPair>> _executePushes(
    List<PushOp> pushes,
    Map<String, SyncPair> outcomePairs,
    Map<String, SyncPair> originalPairs,
    int calendarId,
  ) async {
    final pairs = Map<String, SyncPair>.of(outcomePairs);
    for (final entry in _pendingPairs.entries) {
      pairs[entry.key] = entry.value;
    }
    _pendingPairs.clear();

    void revert(String orbitKey) {
      final before = originalPairs[orbitKey];
      if (before == null) {
        pairs.remove(orbitKey);
      } else {
        pairs[orbitKey] = before;
      }
    }

    for (final op in pushes) {
      switch (op) {
        case PushCreate(:final orbitKey, :final write):
          final id = await _bridge.upsertEvent(
            calendarId: calendarId,
            write: write,
          );
          if (id < 0) {
            revert(orbitKey);
          } else {
            final pair = pairs[orbitKey];
            if (pair != null) pairs[orbitKey] = pair.copyWith(eventId: id);
          }
        case PushUpdate(:final orbitKey, :final eventId, :final write):
          final id = await _bridge.upsertEvent(
            id: eventId,
            calendarId: calendarId,
            write: write,
          );
          if (id < 0) revert(orbitKey);
        case PushDelete(:final orbitKey, :final eventId):
          final ok = await _bridge.deleteEvent(eventId);
          // The engine already dropped paired deletes; orphan deletes
          // ('cal:' keys) have no pair entry. A failed delete keeps the
          // pair so the next run retries.
          if (ok) {
            if (pairs.containsKey(orbitKey)) pairs.remove(orbitKey);
          } else {
            revert(orbitKey);
          }
        case PushReplace(:final orbitKey, :final oldEventId, :final write):
          await _bridge.deleteEvent(oldEventId);
          final id = await _bridge.upsertEvent(
            calendarId: calendarId,
            write: write,
          );
          if (id < 0) {
            // Old event is gone and the new one failed: drop the pair so
            // the next run creates fresh instead of archiving Orbit.
            pairs.remove(orbitKey);
          } else {
            final pair = pairs[orbitKey];
            if (pair != null) pairs[orbitKey] = pair.copyWith(eventId: id);
          }
      }
    }
    return pairs;
  }
}

final calendarSyncServiceProvider = Provider<CalendarSyncService>(
  (ref) => CalendarSyncService(
    settings: ref.watch(settingsRepositoryProvider),
    plan: ref.watch(planRepositoryProvider),
    bridge: ref.watch(calendarBridgeProvider),
    clock: ref.watch(clockProvider),
  ),
);
