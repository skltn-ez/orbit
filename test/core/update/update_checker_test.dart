import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/app_version.dart';
import 'package:orbit/core/update/update_checker.dart';

Map<String, Object?> release({
  required String tag,
  bool draft = false,
  bool prerelease = false,
  List<Map<String, Object?>>? assets,
}) => {
  'tag_name': tag,
  'draft': draft,
  'prerelease': prerelease,
  'html_url': 'https://github.com/skltn-ez/orbit/releases/tag/$tag',
  'assets': assets ?? <Map<String, Object?>>[],
};

Map<String, Object?> asset(String name, String url) => {
  'name': name,
  'browser_download_url': url,
};

const arm64Url =
    'https://github.com/skltn-ez/orbit/releases/download/v0.17.0/'
    'app-arm64-v8a-release.apk';

String bodyOf(List<Map<String, Object?>> releases) => jsonEncode(releases);

void main() {
  group('parseVersionTag', () {
    test('parses the common tag forms', () {
      expect(parseVersionTag('v0.16.0'), const AppVersion(0, 16, 0));
      expect(parseVersionTag('v0.9.0-phase6a'), const AppVersion(0, 9, 0));
      expect(parseVersionTag('v0.12.1'), const AppVersion(0, 12, 1));
      expect(parseVersionTag('1.2.3'), const AppVersion(1, 2, 3));
      expect(parseVersionTag('v10.20.30-rc1'), const AppVersion(10, 20, 30));
    });

    test('skips tags with no leading x.y.z', () {
      expect(parseVersionTag('release'), isNull);
      expect(parseVersionTag('v1.2'), isNull);
      expect(parseVersionTag(''), isNull);
      expect(parseVersionTag('phase6a'), isNull);
    });

    test('AppVersion text is plain x.y.z', () {
      expect(const AppVersion(0, 16, 0).text, '0.16.0');
    });
  });

  group('compareVersions', () {
    test('newer, equal and older', () {
      expect(compareVersions('0.17.0', '0.16.0'), greaterThan(0));
      expect(compareVersions('0.16.1', '0.16.0'), greaterThan(0));
      expect(compareVersions('0.16.0', '0.16.0'), 0);
      expect(compareVersions('0.9.0-phase6a', '0.9.0'), 0);
      expect(compareVersions('0.15.0', '0.16.0'), lessThan(0));
      expect(compareVersions('1.0.0', '0.99.99'), greaterThan(0));
      expect(compareVersions('0.16.0', 'v0.16.0'), 0);
    });

    test('an unparsable text counts as 0.0.0', () {
      expect(compareVersions('odd', '0.0.0'), 0);
      expect(compareVersions('odd', '0.0.1'), lessThan(0));
    });

    test('isNewerVersion matches the banner rule', () {
      expect(isNewerVersion('0.26.0', kAppVersion), isTrue);
      expect(isNewerVersion(kAppVersion, kAppVersion), isFalse);
      expect(isNewerVersion('0.15.0', kAppVersion), isFalse);
    });
  });

  group('pickLatestRelease', () {
    test('parses the newest release and its arm64 APK', () {
      final info = pickLatestRelease(
        bodyOf([
          release(
            tag: 'v0.16.0',
            assets: [asset('app-arm64-v8a-release.apk', arm64Url)],
          ),
          release(
            tag: 'v0.17.0',
            assets: [asset('app-arm64-v8a-release.apk', arm64Url)],
          ),
          release(tag: 'v0.15.0'),
        ]),
      );
      expect(info, isNotNull);
      expect(info!.version, '0.17.0');
      expect(
        info.releasePageUrl,
        'https://github.com/skltn-ez/orbit/releases/tag/v0.17.0',
      );
      expect(info.apkUrl, arm64Url);
    });

    test('includes prereleases and picks the highest version', () {
      final info = pickLatestRelease(
        bodyOf([
          release(tag: 'v0.16.0'),
          release(tag: 'v0.18.0-beta', prerelease: true),
        ]),
      );
      expect(info!.version, '0.18.0');
    });

    test('skips drafts even when they are the newest', () {
      final info = pickLatestRelease(
        bodyOf([release(tag: 'v0.99.0', draft: true), release(tag: 'v0.16.0')]),
      );
      expect(info!.version, '0.16.0');
    });

    test('skips odd tags', () {
      final info = pickLatestRelease(
        bodyOf([
          release(tag: 'nightly'),
          release(tag: 'v1.2'),
          release(tag: 'v0.16.0'),
        ]),
      );
      expect(info!.version, '0.16.0');
    });

    test('apkUrl is null without an arm64-v8a APK asset', () {
      final info = pickLatestRelease(
        bodyOf([
          release(
            tag: 'v0.17.0',
            assets: [
              asset('app-armeabi-v7a-release.apk', 'https://example.com/a.apk'),
              asset('app-x86_64-release.apk', 'https://example.com/b.apk'),
              asset('checksums.txt', 'https://example.com/c.txt'),
            ],
          ),
        ]),
      );
      expect(info!.apkUrl, isNull);
      expect(info.version, '0.17.0');
    });

    test('bad bodies give null', () {
      expect(pickLatestRelease('not json'), isNull);
      expect(pickLatestRelease('{"tag_name":"v1.0.0"}'), isNull);
      expect(pickLatestRelease('[]'), isNull);
      expect(pickLatestRelease(''), isNull);
    });
  });

  group('UpdateChecker with an injected fetch', () {
    test('requests the GitHub releases URL with the fixed headers', () async {
      Uri? seenUrl;
      Map<String, String>? seenHeaders;
      final checker = UpdateChecker(
        fetch: (url, headers) async {
          seenUrl = url;
          seenHeaders = headers;
          return (statusCode: 200, body: bodyOf([release(tag: 'v0.16.0')]));
        },
      );

      final result = await checker.check();

      expect(result.info!.version, '0.16.0');
      expect(seenUrl.toString(), UpdateChecker.releasesUri.toString());
      expect(seenHeaders, {
        'Accept': 'application/vnd.github+json',
        'User-Agent': 'Orbit-app',
      });
    });

    test('falls back to atom feed on API failure', () async {
      final checker = UpdateChecker(
        fetch: (url, _) async {
          if (url.toString().contains('api.github.com')) {
            return (statusCode: 403, body: 'rate limit');
          }
          return (
            statusCode: 200,
            body: '''
            <entry>
              <link rel="alternate" type="text/html" href="/skltn-ez/orbit/releases/tag/v0.18.0"/>
            </entry>
            <entry>
              <link rel="alternate" type="text/html" href="/skltn-ez/orbit/releases/tag/v0.17.0"/>
            </entry>
          ''',
          );
        },
      );

      final result = await checker.check();
      expect(result.failed, isFalse);
      expect(result.info!.version, '0.18.0');
      expect(
        result.info!.apkUrl,
        'https://github.com/skltn-ez/orbit/releases/download/v0.18.0/app-arm64-v8a-release.apk',
      );
    });

    test(
      'reads the real feed format (absolute links, non-version tags)',
      () async {
        final checker = UpdateChecker(
          fetch: (url, _) async {
            if (url.toString().contains('api.github.com')) {
              return (statusCode: 403, body: 'rate limit');
            }
            return (
              statusCode: 200,
              body: '''
<feed xmlns="http://www.w3.org/2005/Atom">
  <id>tag:github.com,2008:https://github.com/skltn-ez/orbit/releases</id>
  <link type="text/html" rel="alternate" href="https://github.com/skltn-ez/orbit/releases"/>
  <entry>
    <id>tag:github.com,2008:Repository/1487216875/v0.20.0</id>
    <link rel="alternate" type="text/html" href="https://github.com/skltn-ez/orbit/releases/tag/v0.20.0"/>
  </entry>
  <entry>
    <id>tag:github.com,2008:Repository/1487216875/v0.7.0-phase5</id>
    <link rel="alternate" type="text/html" href="https://github.com/skltn-ez/orbit/releases/tag/v0.7.0-phase5"/>
  </entry>
  <entry>
    <id>tag:github.com,2008:Repository/1487216875/v0.19.0</id>
    <link rel="alternate" type="text/html" href="https://github.com/skltn-ez/orbit/releases/tag/v0.19.0"/>
  </entry>
</feed>
''',
            );
          },
        );

        final result = await checker.check();
        expect(result.failed, isFalse);
        expect(result.info!.version, '0.20.0');
        expect(
          result.info!.releasePageUrl,
          'https://github.com/skltn-ez/orbit/releases/tag/v0.20.0',
        );
      },
    );

    test('fails if both API and Atom fail', () async {
      final checker = UpdateChecker(
        fetch: (_, _) async => (statusCode: 404, body: 'not found'),
      );
      final result = await checker.check();
      expect(result.failed, isTrue);
      expect(result.info, isNull);
    });
  });

  test('kAppVersion is x.y.z text', () {
    expect(parseVersionTag(kAppVersion), isNotNull);
    expect(parseVersionTag(kAppVersion)!.text, kAppVersion);
  });
}
