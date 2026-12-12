import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart' hide Block;
import 'package:orbit/app/orbit_app.dart';
import 'package:orbit/app/router.dart';
import 'package:orbit/core/app_version.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/platform/open_url.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/core/update/update_checker.dart';
import 'package:orbit/core/update/update_installer.dart';
import 'package:orbit/core/update/update_providers.dart';

import '../../helpers/orbit_test_harness.dart';

class FakeChecker extends UpdateChecker {
  FakeChecker(this.info)
    : super(fetch: (_, _) async => throw StateError('no network in tests'));

  UpdateInfo? info;
  var calls = 0;

  @override
  Future<UpdateCheckResult> check() async {
    calls++;
    return UpdateCheckResult(info: info, failed: false);
  }
}

class FakeOpener extends UrlOpener {
  final opened = <String>[];

  @override
  Future<bool> open(String url) async {
    opened.add(url);
    return true;
  }
}

const apkUrl =
    'https://github.com/skltn-ez/orbit/releases/download/v0.24.0/'
    'app-arm64-v8a-release.apk';
const pageUrl =
    'https://github.com/skltn-ez/orbit/releases/tag/v0.24.0';

void main() {
  setUp(useOrbitReducedMotion);

  final fixedInstant = DateTime.utc(2026, 3, 11, 2, 15);

  late AppDatabase db;
  late FakeChecker fake;
  late FakeOpener opener;
  late FakeUpdateInstaller installer;
  late GoRouter router;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
    fake = FakeChecker(
      const UpdateInfo(
        version: '0.24.0',
        releasePageUrl: pageUrl,
        apkUrl: apkUrl,
      ),
    );
    opener = FakeOpener();
    installer = FakeUpdateInstaller();
  });

  Future<void> pumpApp(
    WidgetTester tester, {
    String? route,
    Size size = const Size(400, 1400),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    router = buildOrbitRouter();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => fixedInstant),
          nowTickProvider.overrideWith((ref) => Stream.value(fixedInstant)),
          updateCheckerProvider.overrideWithValue(fake),
          updateInstallerProvider.overrideWithValue(installer),
          urlOpenerProvider.overrideWithValue(opener),
        ],
        child: OrbitApp(router: router),
      ),
    );
    // The automatic check runs through the settings stream; pump until it
    // has run, then settle. nowTickProvider is overridden, so this ends.
    await tester.pumpAndSettle();
    for (var i = 0; i < 20 && fake.calls == 0; i++) {
      await tester.pump();
    }
    await tester.pumpAndSettle();
    if (route != null) {
      router.push(route);
      await tester.pumpAndSettle();
    }
  }

  /// Unmount + flush drift timers + close the DB for real (DECISIONS #21).
  Future<void> disposeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
    await tester.runAsync(() => db.close());
  }

  testWidgets('newer release shows the banner above the hero', (tester) async {
    await pumpApp(tester);

    expect(find.byKey(const Key('update-banner-title')), findsOneWidget);
    expect(find.text('Orbit 0.24.0 is available'), findsOneWidget);
    expect(find.text('You have $kAppVersion'), findsOneWidget);
    expect(find.text('Later'), findsOneWidget);
    expect(find.text('Update'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('equal, older, dismissed and disabled hide the banner', (
    tester,
  ) async {
    // Equal version.
    fake.info = UpdateInfo(
      version: kAppVersion,
      releasePageUrl:
          'https://github.com/skltn-ez/orbit/releases/tag/v$kAppVersion',
    );
    await pumpApp(tester);
    expect(find.byKey(const Key('update-banner-title')), findsNothing);
    await disposeApp(tester);

    // Older version.
    db = AppDatabase.test(NativeDatabase.memory());
    fake.info = const UpdateInfo(
      version: '0.15.0',
      releasePageUrl: 'https://github.com/skltn-ez/orbit/releases/tag/v0.15.0',
    );
    await pumpApp(tester);
    expect(find.byKey(const Key('update-banner-title')), findsNothing);
    await disposeApp(tester);

    // Dismissed version.
    db = AppDatabase.test(NativeDatabase.memory());
    fake.info = const UpdateInfo(
      version: '0.24.0',
      releasePageUrl: pageUrl,
      apkUrl: apkUrl,
    );
    await db
        .into(db.appSettings)
        .insertOnConflictUpdate(
          AppSettingsCompanion.insert(
            key: updateDismissedKey,
            value: '0.24.0',
          ),
        );
    await pumpApp(tester);
    expect(find.byKey(const Key('update-banner-title')), findsNothing);
    await disposeApp(tester);

    // Checks disabled.
    db = AppDatabase.test(NativeDatabase.memory());
    final callsBefore = fake.calls;
    await db
        .into(db.appSettings)
        .insertOnConflictUpdate(
          AppSettingsCompanion.insert(key: updateEnabledKey, value: 'false'),
        );
    await pumpApp(tester);
    expect(find.byKey(const Key('update-banner-title')), findsNothing);
    // No check ran in this case: earlier cases in this test used other
    // databases, so only the count from before this case counts.
    expect(fake.calls, callsBefore);
    await disposeApp(tester);
  });

  testWidgets('Later hides the banner and stores the version', (tester) async {
    await pumpApp(tester);
    expect(find.byKey(const Key('update-banner-title')), findsOneWidget);

    await tester.tap(find.byKey(const Key('update-banner-later')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('update-banner-title')), findsNothing);
    final rows = await db.select(db.appSettings).get();
    expect(
      rows.where((r) => r.key == updateDismissedKey).single.value,
      '0.24.0',
    );

    await disposeApp(tester);
  });

  testWidgets('Update opens the arm64 APK URL', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const Key('update-banner-update')));
    await tester.pumpAndSettle();

    expect(opener.opened, [apkUrl]);

    await disposeApp(tester);
  });

  testWidgets('Update installs natively and skips the browser', (
    tester,
  ) async {
    installer.installResult = true;
    await pumpApp(tester);
    await tester.tap(find.byKey(const Key('update-banner-update')));
    await tester.pumpAndSettle();

    expect(installer.installedTags, ['v0.24.0']);
    expect(opener.opened, isEmpty);

    await disposeApp(tester);
  });

  testWidgets('Update falls back to the release page without an APK', (
    tester,
  ) async {
    fake.info = const UpdateInfo(version: '0.24.0', releasePageUrl: pageUrl);
    await pumpApp(tester);
    await tester.tap(find.byKey(const Key('update-banner-update')));
    await tester.pumpAndSettle();

    expect(opener.opened, [pageUrl]);

    await disposeApp(tester);
  });

  testWidgets('the banner fits 320dp at 1.3x text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpApp(tester, size: const Size(320, 1600));

    expect(find.byKey(const Key('update-banner-title')), findsOneWidget);
    expect(find.byKey(const Key('update-banner-update')), findsOneWidget);
    expect(tester.takeException(), isNull);

    await disposeApp(tester);
  });

  testWidgets('the URL allow-list rejects other hosts', (tester) async {
    const openerUnderTest = UrlOpener();
    expect(
      UrlOpener.isAllowed(
        'https://github.com/skltn-ez/orbit/releases/download/v0.24.0/app-arm64-v8a-release.apk',
      ),
      isTrue,
    );
    expect(UrlOpener.isAllowed(pageUrl), isTrue);
    expect(UrlOpener.isAllowed('https://example.com/app.apk'), isFalse);
    expect(
      UrlOpener.isAllowed('https://github.com/skltn-ez/other/app.apk'),
      isFalse,
    );
    expect(
      UrlOpener.isAllowed('http://github.com/skltn-ez/orbit/releases'),
      isFalse,
    );
    // Lookalike hosts and paths must not pass the prefix check.
    expect(
      UrlOpener.isAllowed('https://github.com/skltn-ez/orbit.evil/x.apk'),
      isFalse,
    );
    expect(
      UrlOpener.isAllowed('https://github.com/skltn-ez/orbitx/x.apk'),
      isFalse,
    );
    expect(
      UrlOpener.isAllowed('https://github.com/skltn-ez/orbit'),
      isFalse,
    );
    expect(await openerUnderTest.open('https://example.com/app.apk'), isFalse);
  });
}
