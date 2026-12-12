import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/app_version.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/core/update/update_checker.dart';
import 'package:orbit/core/update/update_installer.dart';
import 'package:orbit/core/update/update_providers.dart';
import 'package:orbit/features/settings/data/settings_repository.dart';

class FakeChecker extends UpdateChecker {
  FakeChecker(this.info) : super(fetch: (_, _) async => throw StateError('no network in tests'));

  UpdateInfo? info;
  var calls = 0;

  @override
  Future<UpdateCheckResult> check() async {
    calls++;
    return UpdateCheckResult(info: info, failed: false);
  }
}

void main() {
  final fixedInstant = DateTime.utc(2026, 3, 11, 2, 15);

  late AppDatabase db;
  late SettingsRepository repo;
  late FakeChecker fake;
  late FakeUpdateInstaller installer;
  late ProviderContainer container;

  Future<void> pumpLoad() async {
    // Creation starts the load; read the provider so the controller exists.
    container.listen(updateProvider, (_, _) {});
    for (var i = 0; i < 100; i++) {
      await pumpEventQueue();
      if (fake.calls > 0) break;
    }
  }

  Future<void> pumpUntil(bool Function() done) async {
    for (var i = 0; i < 100; i++) {
      if (done()) return;
      await pumpEventQueue();
    }
  }

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
    repo = SettingsRepository(db);
    fake = FakeChecker(
      const UpdateInfo(
        version: '0.27.0',
        releasePageUrl: 'https://github.com/skltn-ez/orbit/releases/tag/v0.27.0',
        apkUrl:
            'https://github.com/skltn-ez/orbit/releases/download/v0.27.0/app-arm64-v8a-release.apk',
      ),
    );
    installer = FakeUpdateInstaller();
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  ProviderContainer makeContainer({DateTime? instant}) {
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(() => instant ?? fixedInstant),
        updateCheckerProvider.overrideWithValue(fake),
        updateInstallerProvider.overrideWithValue(installer),
      ],
    );
    return container;
  }

  test('a newer release shows the banner and records the check', () async {
    makeContainer();
    await pumpLoad();

    final state = container.read(updateProvider);
    expect(fake.calls, 1);
    expect(state.enabled, isTrue);
    expect(state.info?.version, '0.27.0');
    expect(state.showBanner, isTrue);
    expect(
      await repo.get(updateLastCheckKey),
      fixedInstant.toUtc().millisecondsSinceEpoch.toString(),
    );
  });

  test('equal and older versions hide the banner', () async {
    fake.info = UpdateInfo(
      version: kAppVersion,
      releasePageUrl: 'https://github.com/skltn-ez/orbit/releases/tag/v$kAppVersion',
    );
    makeContainer();
    await pumpLoad();
    expect(container.read(updateProvider).showBanner, isFalse);

    fake.info = const UpdateInfo(
      version: '0.15.0',
      releasePageUrl: 'https://github.com/skltn-ez/orbit/releases/tag/v0.15.0',
    );
    final second = makeContainer();
    await second.read(updateProvider.notifier).checkNow();
    expect(second.read(updateProvider).showBanner, isFalse);
  });

  test('dismissed is hidden until a newer one appears', () async {
    await repo.set(updateDismissedKey, '0.27.0');
    makeContainer();
    container.listen(updateProvider, (_, _) {});
    await pumpUntil(() => fake.calls > 0);
    expect(container.read(updateProvider).showBanner, isFalse);

    fake.info = const UpdateInfo(
      version: '0.28.0',
      releasePageUrl: 'https://github.com/skltn-ez/orbit/releases/tag/v0.28.0',
    );
    await container.read(updateProvider.notifier).checkNow();
    expect(container.read(updateProvider).showBanner, isTrue);
  });

  test('disabled checks never run and hide the banner', () async {
    await repo.set(updateEnabledKey, 'false');
    makeContainer();
    container.listen(updateProvider, (_, _) {});
    for (var i = 0; i < 20; i++) {
      await pumpEventQueue();
    }
    expect(fake.calls, 0);
    expect(container.read(updateProvider).enabled, isFalse);
    expect(container.read(updateProvider).showBanner, isFalse);

    // Re-enabling checks at once, and the native job is told both ways.
    await container.read(updateProvider.notifier).setEnabled(true);
    expect(fake.calls, 1);
    expect(await repo.get(updateEnabledKey), 'true');
    expect(container.read(updateProvider).showBanner, isTrue);
    expect(installer.backgroundCalls, containsAllInOrder([false, true]));
  });

  test('the 12-hour throttle blocks a second automatic check', () async {
    await repo.set(
      updateLastCheckKey,
      fixedInstant
          .subtract(const Duration(hours: 1))
          .toUtc()
          .millisecondsSinceEpoch
          .toString(),
    );
    makeContainer();
    container.listen(updateProvider, (_, _) {});
    for (var i = 0; i < 20; i++) {
      await pumpEventQueue();
    }
    expect(fake.calls, 0);

    // Manual check ignores the throttle.
    final result = await container.read(updateProvider.notifier).checkNow();
    expect(fake.calls, 1);
    expect(result?.info?.version, '0.27.0');

    // Past 12 hours, the automatic check runs again.
    final later = fixedInstant.add(const Duration(hours: 13));
    final laterContainer = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(() => later),
        updateCheckerProvider.overrideWithValue(fake),
        updateInstallerProvider.overrideWithValue(installer),
      ],
    );
    addTearDown(laterContainer.dispose);
    laterContainer.listen(updateProvider, (_, _) {});
    await pumpUntil(() => fake.calls > 1);
    expect(fake.calls, 2);
  });

  test('Later writes the dismissed version', () async {
    makeContainer();
    await pumpLoad();
    await container.read(updateProvider.notifier).dismiss('0.27.0');
    expect(await repo.get(updateDismissedKey), '0.27.0');
    expect(container.read(updateProvider).showBanner, isFalse);
  });

  test('a null check result never throws and keeps state quiet', () async {
    fake.info = null;
    makeContainer();
    container.listen(updateProvider, (_, _) {});
    await pumpUntil(() => fake.calls > 0);
    final state = container.read(updateProvider);
    expect(state.info, isNull);
    expect(state.showBanner, isFalse);
    // The attempt is still recorded so resume cannot hammer GitHub.
    expect(await repo.get(updateLastCheckKey), isNotNull);
  });
}
