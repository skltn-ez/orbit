import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../engine/sync_engine.dart';

/// One writable calendar as the picker shows it.
class CalCalendar {
  const CalCalendar({
    required this.id,
    required this.accountName,
    required this.displayName,
    required this.color,
    this.isPrimary = false,
  });

  /// `Calendars._id`.
  final int id;
  final String accountName;
  final String displayName;

  /// ARGB colour int; 0 when the provider gives none.
  final int color;
  final bool isPrimary;
}

/// Native calendar access through the `orbit/calendar` MethodChannel.
/// Every method fails soft (false / empty / -1) like the other Orbit
/// channels — the UI turns failures into messages, never crashes.
abstract class CalendarBridge {
  const CalendarBridge();

  /// True when READ_CALENDAR + WRITE_CALENDAR are granted.
  Future<bool> hasPermissions();

  /// Shows the runtime permission prompt when needed. True when both
  /// permissions are granted afterwards (or were already).
  Future<bool> requestPermissions();

  /// Writable calendars only (owner decision: the user picks one).
  Future<List<CalCalendar>> listCalendars();

  /// Events overlapping the UTC-ms window in [calendarId]. Null means
  /// the read failed (channel error / permission lost) — an empty list
  /// is a real "no events" and must not be confused with it.
  Future<List<CalEvent>?> readEvents({
    required int calendarId,
    required int windowStartUtcMs,
    required int windowEndUtcMs,
  });

  /// Provider-expanded instances of recurring events overlapping the
  /// UTC-ms window in [calendarId] (EXDATE/RDATE/moved occurrences
  /// already applied). Null means the read failed — same contract as
  /// [readEvents].
  Future<List<CalInstance>?> readInstances({
    required int calendarId,
    required int windowStartUtcMs,
    required int windowEndUtcMs,
  });

  /// Inserts (no [CalEventWrite.customAppUri] match needed) or updates
  /// the event [id] when non-null. Returns the event `_id`, or -1 on
  /// failure.
  Future<int> upsertEvent({
    int? id,
    required int calendarId,
    required CalEventWrite write,
  });

  /// Deletes the event and any of its exception instances.
  Future<bool> deleteEvent(int eventId);

  /// Mirrors the enabled flag to the native content-URI JobScheduler
  /// job (runs a sync while the app is closed).
  Future<bool> setSyncJob(bool enabled);
}

/// The real [CalendarBridge] backed by the `orbit/calendar` channel.
class ChannelCalendarBridge extends CalendarBridge {
  const ChannelCalendarBridge();

  static const MethodChannel _channel = MethodChannel('orbit/calendar');

  Future<T?> _call<T>(String method, [Object? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<bool> hasPermissions() async =>
      await _call<bool>('hasPermissions') ?? false;

  @override
  Future<bool> requestPermissions() async =>
      await _call<bool>('requestPermissions') ?? false;

  @override
  Future<List<CalCalendar>> listCalendars() async {
    final raw = await _call<List<dynamic>>('listCalendars');
    if (raw == null) return const [];
    return [
      for (final e in raw)
        if (e is Map)
          CalCalendar(
            id: (e['id'] as num?)?.toInt() ?? 0,
            accountName: e['account'] as String? ?? '',
            displayName: e['name'] as String? ?? '',
            color: (e['color'] as num?)?.toInt() ?? 0,
            isPrimary: e['primary'] as bool? ?? false,
          ),
    ];
  }

  @override
  Future<List<CalEvent>?> readEvents({
    required int calendarId,
    required int windowStartUtcMs,
    required int windowEndUtcMs,
  }) async {
    final raw = await _call<List<dynamic>>('readEvents', {
      'calendarId': calendarId,
      'startUtcMs': windowStartUtcMs,
      'endUtcMs': windowEndUtcMs,
    });
    if (raw == null) return null;
    return [
      for (final e in raw)
        if (e is Map) _calEventFromMap(e),
    ];
  }

  static CalEvent _calEventFromMap(Map<dynamic, dynamic> e) => CalEvent(
    id: (e['id'] as num?)?.toInt() ?? 0,
    title: e['title'] as String? ?? '',
    dtstartUtcMs: (e['dtstart'] as num?)?.toInt() ?? 0,
    dtendUtcMs: (e['dtend'] as num?)?.toInt(),
    durationMinutes: (e['durationMinutes'] as num?)?.toInt(),
    allDay: e['allDay'] as bool? ?? false,
    location: e['location'] as String?,
    timeZone: e['timeZone'] as String?,
    rrule: e['rrule'] as String?,
    hasExdate: e['hasExdate'] as bool? ?? false,
    hasRdate: e['hasRdate'] as bool? ?? false,
    recurrenceId: e['recurrenceId'] as String?,
    originalId: (e['originalId'] as num?)?.toInt(),
    customAppPackage: e['customAppPackage'] as String?,
    customAppUri: e['customAppUri'] as String?,
  );

  @override
  Future<List<CalInstance>?> readInstances({
    required int calendarId,
    required int windowStartUtcMs,
    required int windowEndUtcMs,
  }) async {
    final raw = await _call<List<dynamic>>('readInstances', {
      'calendarId': calendarId,
      'startUtcMs': windowStartUtcMs,
      'endUtcMs': windowEndUtcMs,
    });
    if (raw == null) return null;
    return [
      for (final e in raw)
        if (e is Map)
          CalInstance(
            eventId: (e['eventId'] as num?)?.toInt() ?? 0,
            beginUtcMs: (e['begin'] as num?)?.toInt() ?? 0,
            endUtcMs: (e['end'] as num?)?.toInt(),
            title: e['title'] as String? ?? '',
            allDay: e['allDay'] as bool? ?? false,
            location: e['location'] as String?,
          ),
    ];
  }

  @override
  Future<int> upsertEvent({
    int? id,
    required int calendarId,
    required CalEventWrite write,
  }) async {
    final raw = await _call<int>('upsertEvent', {
      'id': id,
      'calendarId': calendarId,
      'title': write.title,
      'dtstartUtcMs': write.dtstartUtcMs,
      'durationMinutes': write.durationMinutes,
      'location': write.location,
      'rrule': write.rrule,
      'customAppPackage': kOrbitCalendarPackage,
      'customAppUri': write.customAppUri,
      'timeZone': kOrbitCalendarTimeZone,
      'allDay': write.allDay,
    });
    return raw ?? -1;
  }

  @override
  Future<bool> deleteEvent(int eventId) async =>
      await _call<bool>('deleteEvent', eventId) ?? false;

  @override
  Future<bool> setSyncJob(bool enabled) async =>
      await _call<bool>('setSyncJob', enabled) ?? false;
}

/// In-memory [CalendarBridge] for tests: records calls, returns
/// configurable data.
class FakeCalendarBridge extends CalendarBridge {
  FakeCalendarBridge({
    this.permissions = true,
    this.requestResult = true,
    List<CalCalendar>? calendars,
    List<CalEvent>? events,
    List<CalInstance>? instances,
  }) : calendars = calendars ?? [],
       events = events ?? [],
       instances = instances ?? [];

  bool permissions;
  bool requestResult;
  List<CalCalendar> calendars;
  List<CalEvent> events;
  List<CalInstance> instances;

  int permissionCalls = 0;
  int listCalls = 0;
  int readCalls = 0;
  int instanceReadCalls = 0;
  int nextEventId = 900000;
  final List<({int? id, int calendarId, CalEventWrite write})> upserts = [];
  final List<int> deletes = [];
  final List<bool> jobCalls = [];

  /// When true, upsertEvent returns -1 (failure).
  bool failUpserts = false;

  /// When true, readEvents returns null (channel failure).
  bool readFails = false;

  @override
  Future<bool> hasPermissions() async => permissions;

  @override
  Future<bool> requestPermissions() async {
    permissionCalls++;
    permissions = requestResult;
    return requestResult;
  }

  @override
  Future<List<CalCalendar>> listCalendars() async {
    listCalls++;
    return calendars;
  }

  @override
  Future<List<CalEvent>?> readEvents({
    required int calendarId,
    required int windowStartUtcMs,
    required int windowEndUtcMs,
  }) async {
    readCalls++;
    return readFails ? null : events;
  }

  @override
  Future<List<CalInstance>?> readInstances({
    required int calendarId,
    required int windowStartUtcMs,
    required int windowEndUtcMs,
  }) async {
    instanceReadCalls++;
    return readFails ? null : instances;
  }

  @override
  Future<int> upsertEvent({
    int? id,
    required int calendarId,
    required CalEventWrite write,
  }) async {
    upserts.add((id: id, calendarId: calendarId, write: write));
    if (failUpserts) return -1;
    final eventId = id ?? nextEventId++;
    // Keep [events] realistic: the read side sees what was written.
    events.removeWhere((e) => e.id == eventId);
    events.add(
      CalEvent(
        id: eventId,
        title: write.title,
        dtstartUtcMs: write.dtstartUtcMs,
        dtendUtcMs: write.dtstartUtcMs + write.durationMinutes * 60000,
        durationMinutes: write.durationMinutes,
        allDay: write.allDay,
        location: write.location,
        timeZone: kOrbitCalendarTimeZone,
        rrule: write.rrule,
        customAppPackage: kOrbitCalendarPackage,
        customAppUri: write.customAppUri,
      ),
    );
    return eventId;
  }

  @override
  Future<bool> deleteEvent(int eventId) async {
    deletes.add(eventId);
    events.removeWhere((e) => e.id == eventId);
    return true;
  }

  @override
  Future<bool> setSyncJob(bool enabled) async {
    jobCalls.add(enabled);
    return true;
  }
}

/// The app-wide calendar bridge. Tests override with a fake.
final calendarBridgeProvider = Provider<CalendarBridge>(
  (ref) => const ChannelCalendarBridge(),
);
