import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/alarm/focus_alarm.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('orbit/focus_alarm');
  const alarm = ChannelFocusAlarm();

  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
  });

  group('ChannelFocusAlarm', () {
    test('schedule sends id, epoch-millis at, title and body', () async {
      MethodCall? seen;
      messenger.setMockMethodCallHandler(channel, (call) async {
        seen = call;
        return true;
      });

      final at = DateTime.utc(2026, 12, 12, 10, 30);
      final ok = await alarm.schedule(
        id: 7,
        at: at,
        title: 'Focus done',
        body: 'Coding',
      );

      expect(ok, isTrue);
      expect(seen?.method, 'schedule');
      final args = seen?.arguments as Map<Object?, Object?>;
      expect(args['id'], 7);
      expect(args['at'], at.millisecondsSinceEpoch);
      expect(args['title'], 'Focus done');
      expect(args['body'], 'Coding');
    });

    test('cancel sends the id', () async {
      MethodCall? seen;
      messenger.setMockMethodCallHandler(channel, (call) async {
        seen = call;
        return true;
      });

      expect(await alarm.cancel(42), isTrue);
      expect(seen?.method, 'cancel');
      expect(seen?.arguments, 42);
    });

    test('cancelAll sends cancelAll', () async {
      final methods = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        methods.add(call.method);
        return true;
      });

      expect(await alarm.cancelAll(), isTrue);
      expect(methods, ['cancelAll']);
    });

    test('requestNotificationPermission sends the method', () async {
      final methods = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        methods.add(call.method);
        return true;
      });

      expect(await alarm.requestNotificationPermission(), isTrue);
      expect(methods, ['requestNotificationPermission']);
    });

    test('canScheduleExact sends the method', () async {
      final methods = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        methods.add(call.method);
        return false;
      });

      expect(await alarm.canScheduleExact(), isFalse);
      expect(methods, ['canScheduleExact']);
    });

    test('null result is reported as false', () async {
      messenger.setMockMethodCallHandler(channel, (call) async => null);
      expect(await alarm.cancel(1), isFalse);
    });

    test('PlatformException is swallowed and reported as false', () async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(code: 'denied');
      });
      expect(await alarm.schedule(
        id: 1,
        at: DateTime.utc(2026),
        title: 't',
        body: 'b',
      ), isFalse);
      expect(await alarm.cancel(1), isFalse);
      expect(await alarm.cancelAll(), isFalse);
      expect(await alarm.requestNotificationPermission(), isFalse);
      expect(await alarm.canScheduleExact(), isFalse);
    });

    test('MissingPluginException is swallowed and reported as false', () async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        throw MissingPluginException('no plugin');
      });
      expect(await alarm.canScheduleExact(), isFalse);
    });
  });

  group('FakeFocusAlarm', () {
    test('records calls and returns configured results', () async {
      final fake = FakeFocusAlarm(
        scheduleResult: false,
        exactResult: false,
      );
      final at = DateTime.utc(2026, 12, 12, 8);

      expect(await fake.schedule(
        id: 3,
        at: at,
        title: 'Break over',
        body: 'Pomodoro',
      ), isFalse);
      expect(fake.scheduled.single.id, 3);
      expect(fake.scheduled.single.at, at);
      expect(fake.scheduled.single.title, 'Break over');

      expect(await fake.cancel(3), isTrue);
      expect(fake.cancelled, [3]);

      expect(await fake.cancelAll(), isTrue);
      expect(fake.cancelAllCalls, 1);

      expect(await fake.requestNotificationPermission(), isTrue);
      expect(fake.permissionCalls, 1);

      expect(await fake.canScheduleExact(), isFalse);
      expect(fake.exactCalls, 1);
    });
  });
}
