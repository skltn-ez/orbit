import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:orbit/app/orbit_app.dart';
import 'package:orbit/app/router.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/core/update/update_checker.dart';
import 'package:orbit/core/update/update_installer.dart';
import 'package:orbit/core/update/update_providers.dart';
import 'package:orbit/features/calendar_sync/data/calendar_bridge.dart';
import 'package:orbit/features/calendar_sync/data/sync_state.dart';
import 'package:orbit/features/plan/data/plan_repository.dart';
import 'package:orbit/features/settings/data/settings_repository.dart';

import '../../helpers/orbit_test_harness.dart';

/// Settings -> Plan -> Calendar sync section (task 45).
void main() {
  setUp(useOrbitReducedMotion);

  final fixedInstant = DateTime.utc(2026, 3, 10, 18, 15);

  late AppDatabase db;
  late GoRouter router;
  late FakeCalendarBridge bridge;
  late SettingsRepository settings;
  late PlanRepository plan;

  const calendar = CalCalendar(
    id: 11,
    accountName: 'me@gmail.com',
    displayName: 'Orbit',
    color: 0xFF4285F4,
    isPrimary: true,
  );

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
    bridge = FakeCalendarBridge(calendars: const [calendar]);
    settings = SettingsRepository(db);
  });

  tearDown(() => db.close());

  Future<void> pumpManage(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    router = buildOrbitRouter();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => fixedInstant),
          nowTickProvider.overrideWith((ref) => Stream.value(fixedInstant)),
          updateCheckerProvider.overrideWithValue(_FakeChecker()),
          updateInstallerProvider.overrideWithValue(FakeUpdateInstaller()),
          calendarBridgeProvider.overrideWithValue(bridge),
        ],
        child: OrbitApp(router: router),
      ),
    );
    await tester.pumpAndSettle();
    router.push('/plan/manage');
    await tester.pumpAndSettle();
  }

  Future<void> disposeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    await tester.pump(Duration.zero);
    await tester.runAsync(() => db.close());
  }

  Finder switchFinder() => find.byKey(const Key('calendar-sync-switch'));

  testWidgets('switch off by default; enabling opens the calendar picker', (
    tester,
  ) async {
    await pumpManage(tester);

    expect(switchFinder(), findsOneWidget);
    expect(find.text('Sync your plan with a Google calendar'), findsOneWidget);
    expect(find.byKey(const Key('calendar-sync-now')), findsNothing);

    await tester.tap(switchFinder());
    await tester.pumpAndSettle();

    // No calendar chosen yet -> picker sheet.
    expect(find.text('Sync to calendar'), findsOneWidget);
    expect(find.byKey(const Key('calendar-option-11')), findsOneWidget);

    await tester.tap(find.byKey(const Key('calendar-option-11')));
    await tester.pumpAndSettle();

    // Enabled: picker row + Sync now visible, settings written.
    expect(await settings.get(calendarSyncEnabledKey), '1');
    expect(await settings.get(calendarSyncCalendarIdKey), '11');
    expect(bridge.jobCalls, contains(true));
    expect(find.byKey(const Key('calendar-sync-now')), findsOneWidget);
    expect(find.text('Orbit'), findsWidgets);

    await disposeApp(tester);
  });

  testWidgets('permission denied shows a snackbar and stays off', (
    tester,
  ) async {
    bridge.permissions = false;
    bridge.requestResult = false;
    await pumpManage(tester);

    await tester.tap(switchFinder());
    await tester.pumpAndSettle();

    expect(find.text('Calendar permission needed to sync'), findsOneWidget);
    expect(bridge.permissionCalls, 1);
    expect(await settings.get(calendarSyncEnabledKey), isNot('1'));

    await disposeApp(tester);
  });

  testWidgets('sync now pushes plan items and shows the result line', (
    tester,
  ) async {
    plan = PlanRepository(db, () => fixedInstant);
    await plan.addItem(
      name: 'DBMS',
      kind: 'class',
      weekdayMask: 2,
      startMinute: 600,
      endMinute: 690,
    );
    await settings.set(calendarSyncEnabledKey, '1');
    await settings.set(calendarSyncCalendarIdKey, '11');
    // The one-time DURATION repair has its own service tests.
    await settings.set(calendarSyncRepairKey, '1');

    await pumpManage(tester);

    expect(find.byKey(const Key('calendar-sync-now')), findsOneWidget);
    await tester.tap(find.byKey(const Key('calendar-sync-now')));
    await tester.pumpAndSettle();

    expect(bridge.upserts, hasLength(1));
    expect(bridge.upserts.single.write.title, 'DBMS');
    // The app-start auto sync may already have pushed; either way the
    // last-sync line carries a "… sent …" result.
    expect(await settings.get(calendarSyncLastResultKey), contains('sent'));

    await disposeApp(tester);
  });

  testWidgets('direction selector stores the picked mode', (tester) async {
    await settings.set(calendarSyncEnabledKey, '1');
    await settings.set(calendarSyncCalendarIdKey, '11');
    await settings.set(calendarSyncRepairKey, '1');

    await pumpManage(tester);

    expect(find.text('Two-way'), findsOneWidget);
    expect(find.text('Send only'), findsOneWidget);
    expect(find.text('Fetch only'), findsOneWidget);

    await tester.tap(find.text('Send only'));
    await tester.pumpAndSettle();
    expect(await settings.get(calendarSyncDirectionKey), 'send');

    await tester.tap(find.text('Fetch only'));
    await tester.pumpAndSettle();
    expect(await settings.get(calendarSyncDirectionKey), 'fetch');

    await disposeApp(tester);
  });
}

class _FakeChecker extends UpdateChecker {
  _FakeChecker() : super(fetch: (_, _) async => throw StateError('no network'));
}
