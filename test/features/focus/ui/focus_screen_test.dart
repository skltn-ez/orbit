import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/alarm/focus_alarm.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/prefs/prefs_repository.dart';
import 'package:orbit/core/theme/orbit_colors.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/features/focus/domain/focus_engine.dart';
import 'package:orbit/features/focus/ui/focus_screen.dart';
import '../../../helpers/orbit_test_harness.dart';

/// Focus setup/running tests: start/pause/resume/stop, restore, the custom
/// length sheet, Pomodoro rounds and the narrow 1.3x layout.
void main() {
  setUp(useOrbitReducedMotion);

  late AppDatabase db;
  late DateTime now;
  late FakeFocusAlarm alarm;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
    now = DateTime.utc(2026, 3, 11, 2, 15);
    alarm = FakeFocusAlarm();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null),
  );

  Future<void> disposeFocus(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await tester.runAsync(() => db.close());
  }

  Future<int> addHabit(String name, {int? focusMinutes}) {
    return db
        .into(db.habits)
        .insert(
          HabitsCompanion.insert(
            name: name,
            kind: 'check',
            createdAt: now.millisecondsSinceEpoch,
            focusMinutes: focusMinutes == null
                ? const Value.absent()
                : Value(focusMinutes),
          ),
        );
  }

  Future<void> seedActive(ActiveFocusSession session) {
    return db
        .into(db.appSettings)
        .insert(
          AppSettingsCompanion.insert(
            key: 'focus.active',
            value: jsonEncode(session.toJson()),
          ),
        );
  }

  Future<void> pumpFocus(
    WidgetTester tester, {
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => now),
          nowTickProvider.overrideWith((ref) => Stream.value(now)),
          focusAlarmProvider.overrideWithValue(alarm),
        ],
        child: orbitTestFrame(child: const FocusScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> startSession(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('focus-start')));
    await tester.pumpAndSettle();
  }

  List<MethodCall> mockHaptics() {
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          calls.add(call);
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );
    return calls;
  }

  Future<void> tick(WidgetTester tester, Duration elapsed) async {
    now = now.add(elapsed);
    await tester.pump(elapsed);
    await tester.pump();
  }

  testWidgets('start, pause, resume and stop with a fake clock and alarm',
      (tester) async {
    await pumpFocus(tester);

    expect(find.text('POMODORO'), findsOneWidget);
    expect(find.text('25:00'), findsOneWidget);
    expect(find.text('Start session · 25 min'), findsOneWidget);

    await startSession(tester);
    expect(find.text('FOCUS · ROUND 1 OF 4'), findsOneWidget);
    expect(find.text('Free session'), findsOneWidget);
    expect(alarm.scheduled, isNotEmpty);
    expect(alarm.scheduled.last.title, 'Focus done');
    expect(
      alarm.scheduled.last.at,
      now.add(const Duration(minutes: 25)),
    );

    await tick(tester, const Duration(seconds: 1));
    expect(find.text('24:59'), findsOneWidget);

    final cancelledBeforePause = alarm.cancelled.length;
    await tester.tap(find.byKey(const Key('focus-pause')));
    await tester.pumpAndSettle();
    expect(find.text('PAUSED'), findsOneWidget);
    expect(find.text('Resume'), findsOneWidget);
    expect(alarm.cancelled.length, greaterThan(cancelledBeforePause));

    await tick(tester, const Duration(seconds: 60));
    expect(find.text('24:59'), findsOneWidget);

    final scheduledBeforeResume = alarm.scheduled.length;
    await tester.tap(find.byKey(const Key('focus-pause')));
    await tester.pumpAndSettle();
    expect(find.text('Pause'), findsOneWidget);
    expect(alarm.scheduled.length, greaterThan(scheduledBeforeResume));

    await tester.tap(find.byKey(const Key('focus-stop')));
    await tester.pumpAndSettle();
    expect(find.text('Start session · 25 min'), findsOneWidget);

    await disposeFocus(tester);
  });

  testWidgets('focus selections and controls use the expected haptics', (
    tester,
  ) async {
    final calls = mockHaptics();
    await pumpFocus(tester);

    await tester.tap(find.text('Timer'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('focus-preset-45')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('focus-start')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('focus-pause')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('focus-pause')));
    await tester.pumpAndSettle();
    await tick(tester, const Duration(minutes: 2));
    await tester.tap(find.byKey(const Key('focus-stop')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('orbit-confirm-action')));
    await tester.pumpAndSettle();

    final haptics = calls
        .where((call) => call.method == 'HapticFeedback.vibrate')
        .map((call) => call.arguments as String)
        .toList();
    expect(
      haptics.where((type) => type == 'HapticFeedbackType.selectionClick'),
      hasLength(2),
    );
    expect(
      haptics.where((type) => type == 'HapticFeedbackType.mediumImpact'),
      hasLength(4),
    );

    await disposeFocus(tester);
  });

  testWidgets('Haptics Off silences Focus Start and block completion', (
    tester,
  ) async {
    final calls = mockHaptics();
    await db
        .into(db.appSettings)
        .insert(AppSettingsCompanion.insert(key: prefsHapticsKey, value: '0'));
    await pumpFocus(tester);

    await tester.tap(find.byKey(const Key('focus-start')));
    await tester.pumpAndSettle();
    now = now.add(const Duration(minutes: 25));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(
      calls.where((call) => call.method == 'HapticFeedback.vibrate'),
      isEmpty,
    );
    await disposeFocus(tester);
  });

  testWidgets('a completed focus block uses a heavy impact', (tester) async {
    final calls = mockHaptics();
    await pumpFocus(tester);
    await startSession(tester);

    now = now.add(const Duration(minutes: 25));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(
      calls
          .where((call) => call.method == 'HapticFeedback.vibrate')
          .where(
            (call) =>
                call.arguments == 'HapticFeedbackType.heavyImpact',
          ),
      hasLength(1),
    );
    await disposeFocus(tester);
  });

  testWidgets('stop asks for confirmation after a minute of focus',
      (tester) async {
    await pumpFocus(tester);
    await startSession(tester);

    await tick(tester, const Duration(minutes: 2));
    await tester.tap(find.byKey(const Key('focus-stop')));
    await tester.pumpAndSettle();
    expect(find.text('Stop session?'), findsOneWidget);

    await tester.tap(find.text('Keep going'));
    await tester.pumpAndSettle();
    expect(find.text('Pause'), findsOneWidget);

    await tester.tap(find.byKey(const Key('focus-stop')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('orbit-confirm-action')));
    await tester.pumpAndSettle();
    expect(find.text('Start session · 25 min'), findsOneWidget);

    await disposeFocus(tester);
  });

  testWidgets('restores an active session and re-arms its alarm',
      (tester) async {
    await seedActive(
      ActiveFocusSession(
        mode: FocusMode.pomodoro,
        plannedMin: 25,
        startedAt: now.subtract(const Duration(minutes: 10))
            .millisecondsSinceEpoch,
      ),
    );

    await pumpFocus(tester);

    expect(find.text('FOCUS · ROUND 1 OF 4'), findsOneWidget);
    expect(find.text('Free session'), findsOneWidget);
    expect(find.text('15:00'), findsOneWidget);
    expect(find.text('Start session · 25 min'), findsNothing);
    expect(alarm.scheduled, isNotEmpty);
    expect(
      alarm.scheduled.last.at,
      now.add(const Duration(minutes: 15)),
    );

    await disposeFocus(tester);
  });

  testWidgets('custom length sheet sets the Timer preset', (tester) async {
    await pumpFocus(tester);

    await tester.tap(find.text('Timer'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('focus-custom')), findsOneWidget);

    await tester.tap(find.byKey(const Key('focus-custom')));
    await tester.pumpAndSettle();
    expect(find.text('Custom length'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('focus-custom-value'))).data,
      '25 min',
    );

    await tester.tap(find.byKey(const Key('focus-custom-plus')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('focus-custom-plus')));
    await tester.pump();
    expect(find.text('35 min'), findsOneWidget);

    await tester.tap(find.byKey(const Key('focus-custom-set')));
    await tester.pumpAndSettle();
    expect(find.text('Start session · 35 min'), findsOneWidget);

    await disposeFocus(tester);
  });

  testWidgets('Pomodoro running shows four round bars', (tester) async {
    await pumpFocus(tester);
    await startSession(tester);

    for (var i = 1; i <= 4; i++) {
      expect(find.byKey(Key('focus-round-bar-$i')), findsOneWidget);
    }
    final first = tester.widget<Container>(
      find.byKey(const Key('focus-round-bar-1')),
    );
    expect(
      (first.decoration! as BoxDecoration).color,
      OrbitColors.dark.text2,
    );

    await disposeFocus(tester);
  });

  testWidgets('fits 320 px at 1.3x text with a habit tick row',
      (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final habitId = await addHabit('Study', focusMinutes: 25);

    await pumpFocus(tester, size: const Size(320, 640));

    await tester.ensureVisible(find.byKey(Key('focus-habit-$habitId')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('focus-habit-$habitId')));
    await tester.pumpAndSettle();
    expect(find.text('Tick Study when done'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await startSession(tester);
    expect(find.text('Study'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await disposeFocus(tester);
  });
}
