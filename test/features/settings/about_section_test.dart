import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/app_version.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/platform/open_url.dart';
import 'package:orbit/core/theme/orbit_theme.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/core/update/update_checker.dart';
import 'package:orbit/core/update/update_installer.dart';
import 'package:orbit/core/update/update_providers.dart';
import 'package:orbit/features/settings/ui/about_section.dart';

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

class FailingChecker extends UpdateChecker {
  FailingChecker()
    : super(fetch: (_, _) async => (statusCode: 404, body: 'not found'));

  var calls = 0;

  @override
  Future<UpdateCheckResult> check() async {
    calls++;
    return const UpdateCheckResult(info: null, failed: true);
  }
}

void main() {
  setUp(useOrbitReducedMotion);

  final fixedInstant = DateTime.utc(2026, 3, 11, 2, 15);

  late AppDatabase db;
  late FakeChecker fake;
  late FakeUpdateInstaller installer;
  late FakeOpener opener;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
    fake = FakeChecker(
      const UpdateInfo(
        version: kAppVersion,
        releasePageUrl:
            'https://github.com/skltn-ez/orbit/releases/tag/v$kAppVersion',
      ),
    );
    installer = FakeUpdateInstaller();
    opener = FakeOpener();
  });

  List<Override> overrides() => [
    appDatabaseProvider.overrideWithValue(db),
    clockProvider.overrideWithValue(() => fixedInstant),
    nowTickProvider.overrideWith((ref) => Stream.value(fixedInstant)),
    updateCheckerProvider.overrideWithValue(fake),
    updateInstallerProvider.overrideWithValue(installer),
    urlOpenerProvider.overrideWithValue(opener),
  ];

  Future<void> pumpAbout(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides(),
        child: MaterialApp(
          theme: buildOrbitTheme(),
          home: const Scaffold(
            body: SingleChildScrollView(child: AboutSection()),
          ),
        ),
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

  testWidgets('Orbit card shows the version line and Check now', (
    tester,
  ) async {
    await pumpAbout(tester);

    expect(find.text('Orbit'), findsOneWidget);
    expect(find.byKey(const Key('orbit-version')), findsOneWidget);
    expect(find.text('v$kAppVersion · up to date'), findsOneWidget);
    expect(find.text('Check now'), findsOneWidget);
    expect(find.textContaining('Install v'), findsNothing);

    await disposeApp(tester);
  });

  testWidgets('Check now says "You\'re up to date" when nothing is newer', (
    tester,
  ) async {
    await pumpAbout(tester);
    final callsBefore = fake.calls;

    await tester.tap(find.text('Check now'));
    await tester.pumpAndSettle();

    expect(fake.calls, greaterThan(callsBefore));
    expect(find.text("You're up to date"), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('Check now announces a newer version', (tester) async {
    fake.info = const UpdateInfo(
      version: '0.26.0',
      releasePageUrl: 'https://github.com/skltn-ez/orbit/releases/tag/v0.26.0',
    );
    await pumpAbout(tester);

    await tester.tap(find.text('Check now'));
    await tester.pumpAndSettle();

    expect(find.text('Orbit 0.26.0 is available'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('the newer-version snackbar Install starts the native flow', (
    tester,
  ) async {
    installer.installResult = true;
    fake.info = const UpdateInfo(
      version: '0.26.0',
      releasePageUrl: 'https://github.com/skltn-ez/orbit/releases/tag/v0.26.0',
    );
    await pumpAbout(tester);

    await tester.tap(find.text('Check now'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Install'));
    await tester.pumpAndSettle();

    expect(installer.installedTags, ['v0.26.0']);
    expect(opener.opened, isEmpty);

    await disposeApp(tester);
  });

  testWidgets('Install falls back to the release page when native fails', (
    tester,
  ) async {
    fake.info = const UpdateInfo(
      version: '0.26.0',
      releasePageUrl: 'https://github.com/skltn-ez/orbit/releases/tag/v0.26.0',
    );
    await pumpAbout(tester);

    await tester.tap(find.text('Check now'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Install'));
    await tester.pumpAndSettle();

    expect(installer.installedTags, ['v0.26.0']);
    expect(opener.opened, [
      'https://github.com/skltn-ez/orbit/releases/tag/v0.26.0',
    ]);

    await disposeApp(tester);
  });

  testWidgets('a known newer version shows in the version line', (
    tester,
  ) async {
    fake.info = const UpdateInfo(
      version: '0.26.0',
      releasePageUrl: 'https://github.com/skltn-ez/orbit/releases/tag/v0.26.0',
    );
    await pumpAbout(tester);

    expect(find.text('v$kAppVersion · v0.26.0 available'), findsOneWidget);
    expect(find.text('Install v0.26.0'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('the Install button starts the native install flow', (
    tester,
  ) async {
    installer.installResult = true;
    fake.info = const UpdateInfo(
      version: '0.26.0',
      releasePageUrl: 'https://github.com/skltn-ez/orbit/releases/tag/v0.26.0',
      apkUrl:
          'https://github.com/skltn-ez/orbit/releases/download/v0.26.0/'
          'app-arm64-v8a-release.apk',
    );
    await pumpAbout(tester);

    await tester.tap(find.byKey(const Key('orbit-install')));
    await tester.pumpAndSettle();

    expect(installer.installedTags, ['v0.26.0']);
    expect(opener.opened, isEmpty);

    await disposeApp(tester);
  });

  testWidgets('the Install button falls back to the release page', (
    tester,
  ) async {
    fake.info = const UpdateInfo(
      version: '0.26.0',
      releasePageUrl: 'https://github.com/skltn-ez/orbit/releases/tag/v0.26.0',
    );
    await pumpAbout(tester);

    await tester.tap(find.byKey(const Key('orbit-install')));
    await tester.pumpAndSettle();

    expect(installer.installedTags, ['v0.26.0']);
    expect(opener.opened, [
      'https://github.com/skltn-ez/orbit/releases/tag/v0.26.0',
    ]);

    await disposeApp(tester);
  });

  testWidgets('fits 320dp at 1.3x text', (tester) async {
    tester.view.physicalSize = const Size(320, 800);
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
        child: MaterialApp(
          theme: buildOrbitTheme(),
          home: const Scaffold(
            body: SingleChildScrollView(child: AboutSection()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Check now'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('Check now shows error snackbar when check fails', (tester) async {
    final failing = FailingChecker();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => fixedInstant),
          nowTickProvider.overrideWith((ref) => Stream.value(fixedInstant)),
          updateCheckerProvider.overrideWithValue(failing),
        ],
        child: MaterialApp(
          theme: buildOrbitTheme(),
          home: const Scaffold(
            body: SingleChildScrollView(child: AboutSection()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Check now'));
    await tester.pumpAndSettle();

    expect(
      find.text("Couldn't reach GitHub. Try again later."),
      findsOneWidget,
    );

    await disposeApp(tester);
  });
}
