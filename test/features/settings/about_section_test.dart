import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/app_version.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/core/update/update_checker.dart';
import 'package:orbit/core/update/update_providers.dart';
import 'package:orbit/features/settings/ui/settings_screen.dart';

import '../../helpers/orbit_test_harness.dart';

class FakeChecker extends UpdateChecker {
  FakeChecker(this.info)
    : super(fetch: (_, _) async => throw StateError('no network in tests'));

  UpdateInfo? info;
  var calls = 0;

  @override
  Future<UpdateInfo?> check() async {
    calls++;
    return info;
  }
}

void main() {
  setUp(useOrbitReducedMotion);

  final fixedInstant = DateTime.utc(2026, 3, 11, 2, 15);

  late AppDatabase db;
  late FakeChecker fake;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
    fake = FakeChecker(
      const UpdateInfo(
        version: kAppVersion,
        releasePageUrl:
            'https://github.com/skltn-ez/orbit/releases/tag/v$kAppVersion',
      ),
    );
  });

  Future<void> pumpSettings(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => fixedInstant),
          nowTickProvider.overrideWith((ref) => Stream.value(fixedInstant)),
          updateCheckerProvider.overrideWithValue(fake),
        ],
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> disposeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
    await tester.runAsync(() => db.close());
  }

  testWidgets('About shows version, toggle and Check now', (tester) async {
    await pumpSettings(tester);

    expect(find.text('ABOUT'), findsOneWidget);
    expect(find.text('Version'), findsOneWidget);
    expect(find.byKey(const Key('about-version')), findsOneWidget);
    expect(find.text(kAppVersion), findsWidgets);
    expect(find.text('Check for updates'), findsOneWidget);
    final toggle = tester.widget<Switch>(
      find.byKey(const Key('about-update-toggle')),
    );
    expect(toggle.value, isTrue);
    expect(find.text('Check now'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('the toggle writes update.enabled', (tester) async {
    await pumpSettings(tester);

    await tester.tap(find.byKey(const Key('about-update-toggle')));
    await tester.pumpAndSettle();

    final rows = await db.select(db.appSettings).get();
    expect(
      rows.where((r) => r.key == updateEnabledKey).single.value,
      'false',
    );
    expect(
      tester
          .widget<Switch>(find.byKey(const Key('about-update-toggle')))
          .value,
      isFalse,
    );

    await disposeApp(tester);
  });

  testWidgets('Check now says "You\'re up to date" when nothing is newer', (
    tester,
  ) async {
    await pumpSettings(tester);
    final callsBefore = fake.calls;

    await tester.tap(find.text('Check now'));
    await tester.pumpAndSettle();

    expect(fake.calls, greaterThan(callsBefore));
    expect(find.text("You're up to date"), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('Check now announces a newer version', (tester) async {
    fake.info = const UpdateInfo(
      version: '0.20.0',
      releasePageUrl: 'https://github.com/skltn-ez/orbit/releases/tag/v0.20.0',
    );
    await pumpSettings(tester);

    await tester.tap(find.text('Check now'));
    await tester.pumpAndSettle();

    expect(find.text('Orbit 0.20.0 is available'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('fits 320dp at 1.3x text', (tester) async {
    tester.view.physicalSize = const Size(320, 1600);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => fixedInstant),
          nowTickProvider.overrideWith((ref) => Stream.value(fixedInstant)),
          updateCheckerProvider.overrideWithValue(fake),
        ],
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Version'), findsOneWidget);
    expect(find.text('Check now'), findsOneWidget);

    await disposeApp(tester);
  });
}
