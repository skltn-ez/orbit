import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/update/update_checker.dart';
import 'package:orbit/core/update/update_installer.dart';

void main() {
  test('releaseTagFor reads the tag from the release page URL', () {
    const info = UpdateInfo(
      version: '0.24.0',
      releasePageUrl: 'https://github.com/skltn-ez/orbit/releases/tag/v0.24.0',
    );
    expect(releaseTagFor(info), 'v0.24.0');
  });

  test('releaseTagFor falls back to the APK download URL', () {
    const info = UpdateInfo(
      version: '0.24.0',
      releasePageUrl: '',
      apkUrl:
          'https://github.com/skltn-ez/orbit/releases/download/v0.25.0-phase6a/'
          'app-arm64-v8a-release.apk',
    );
    expect(releaseTagFor(info), 'v0.25.0-phase6a');
  });

  test('releaseTagFor is null without a usable URL', () {
    const info = UpdateInfo(version: '0.24.0', releasePageUrl: '');
    expect(releaseTagFor(info), isNull);
  });
}
