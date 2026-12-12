import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Schedules "Focus done" / "Break over" notifications through the native
/// `orbit/focus_alarm` MethodChannel so they still fire while the app is in
/// the background or killed. Every method returns false instead of throwing
/// when the platform refuses or is unavailable.
abstract class FocusAlarm {
  const FocusAlarm();

  /// Schedules a notification for [at] (an instant; sent to native as UTC
  /// epoch milliseconds) with [title] and [body]. The caller picks a
  /// stable [id] so one alarm can be re-scheduled or cancelled later.
  Future<bool> schedule({
    required int id,
    required DateTime at,
    required String title,
    required String body,
  });

  /// Cancels the alarm for [id]. Missing alarms are not an error.
  Future<bool> cancel(int id);

  /// Cancels every alarm this app scheduled.
  Future<bool> cancelAll();

  /// Shows the Android 13+ POST_NOTIFICATIONS runtime prompt when needed.
  /// Returns true when notifications are allowed or the prompt was shown.
  Future<bool> requestNotificationPermission();

  /// True when exact alarms may be scheduled. When false the native side
  /// falls back to inexact alarms, which can fire late under Doze.
  Future<bool> canScheduleExact();
}

/// The real [FocusAlarm] backed by the `orbit/focus_alarm` MethodChannel.
class ChannelFocusAlarm extends FocusAlarm {
  const ChannelFocusAlarm();

  static const MethodChannel _channel = MethodChannel('orbit/focus_alarm');

  Future<bool> _call(String method, [Object? arguments]) async {
    try {
      final ok = await _channel.invokeMethod<bool>(method, arguments);
      return ok ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<bool> schedule({
    required int id,
    required DateTime at,
    required String title,
    required String body,
  }) {
    return _call('schedule', {
      'id': id,
      'at': at.millisecondsSinceEpoch,
      'title': title,
      'body': body,
    });
  }

  @override
  Future<bool> cancel(int id) => _call('cancel', id);

  @override
  Future<bool> cancelAll() => _call('cancelAll');

  @override
  Future<bool> requestNotificationPermission() =>
      _call('requestNotificationPermission');

  @override
  Future<bool> canScheduleExact() => _call('canScheduleExact');
}

/// In-memory [FocusAlarm] for tests. Records every call and returns
/// configurable results.
class FakeFocusAlarm extends FocusAlarm {
  FakeFocusAlarm({
    this.scheduleResult = true,
    this.cancelResult = true,
    this.cancelAllResult = true,
    this.permissionResult = true,
    this.exactResult = true,
  });

  bool scheduleResult;
  bool cancelResult;
  bool cancelAllResult;
  bool permissionResult;
  bool exactResult;

  final List<({int id, DateTime at, String title, String body})> scheduled =
      [];
  final List<int> cancelled = [];
  int cancelAllCalls = 0;
  int permissionCalls = 0;
  int exactCalls = 0;

  @override
  Future<bool> schedule({
    required int id,
    required DateTime at,
    required String title,
    required String body,
  }) async {
    scheduled.add((id: id, at: at, title: title, body: body));
    return scheduleResult;
  }

  @override
  Future<bool> cancel(int id) async {
    cancelled.add(id);
    return cancelResult;
  }

  @override
  Future<bool> cancelAll() async {
    cancelAllCalls++;
    cancelled.clear();
    return cancelAllResult;
  }

  @override
  Future<bool> requestNotificationPermission() async {
    permissionCalls++;
    return permissionResult;
  }

  @override
  Future<bool> canScheduleExact() async {
    exactCalls++;
    return exactResult;
  }
}

/// The app-wide focus alarm. Tests override this with a [FakeFocusAlarm].
final focusAlarmProvider = Provider<FocusAlarm>(
  (ref) => const ChannelFocusAlarm(),
);
