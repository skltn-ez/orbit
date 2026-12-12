import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/update/update_checker.dart';
import 'package:orbit/core/update/update_installer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('releaseTagFor reads the tag from the release page URL', () {
    const info = UpdateInfo(
      version: '0.26.0',
      releasePageUrl: 'https://github.com/skltn-ez/orbit/releases/tag/v0.26.0',
    );
    expect(releaseTagFor(info), 'v0.26.0');
  });

  test('releaseTagFor falls back to the APK download URL', () {
    const info = UpdateInfo(
      version: '0.26.0',
      releasePageUrl: '',
      apkUrl:
          'https://github.com/skltn-ez/orbit/releases/download/v0.27.0-phase6a/'
          'app-arm64-v8a-release.apk',
    );
    expect(releaseTagFor(info), 'v0.27.0-phase6a');
  });

  test('releaseTagFor is null without a usable URL', () {
    const info = UpdateInfo(version: '0.26.0', releasePageUrl: '');
    expect(releaseTagFor(info), isNull);
  });

  group('ChannelUpdateInstaller', () {
    const channel = MethodChannel('orbit/update');
    const installer = ChannelUpdateInstaller();

    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    tearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
    });

    test(
      'resumePendingInstall sends the method and returns the result',
      () async {
        MethodCall? seen;
        messenger.setMockMethodCallHandler(channel, (call) async {
          seen = call;
          return true;
        });

        expect(await installer.resumePendingInstall(), isTrue);
        expect(seen?.method, 'resumePendingInstall');
        expect(seen?.arguments, isNull);
      },
    );

    test('resumePendingInstall false propagates', () async {
      messenger.setMockMethodCallHandler(channel, (call) async => false);
      expect(await installer.resumePendingInstall(), isFalse);
    });

    test('null result is reported as false for every method', () async {
      messenger.setMockMethodCallHandler(channel, (call) async => null);
      expect(await installer.install('v0.26.0'), isFalse);
      expect(await installer.setBackgroundChecks(true), isFalse);
      expect(await installer.resumePendingInstall(), isFalse);
    });

    test('PlatformException is swallowed and reported as false', () async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(code: 'denied');
      });
      expect(await installer.install('v0.26.0'), isFalse);
      expect(await installer.setBackgroundChecks(true), isFalse);
      expect(await installer.resumePendingInstall(), isFalse);
    });

    test('MissingPluginException is swallowed and reported as false', () async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        throw MissingPluginException('no plugin');
      });
      expect(await installer.resumePendingInstall(), isFalse);
    });
  });

  group('FakeUpdateInstaller', () {
    test('resumePendingInstall records calls and returns the result', () async {
      final fake = FakeUpdateInstaller(resumeResult: true);
      expect(await fake.resumePendingInstall(), isTrue);
      expect(await fake.resumePendingInstall(), isTrue);
      expect(fake.resumeCalls, 2);
    });
  });
}
