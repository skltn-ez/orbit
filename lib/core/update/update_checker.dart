import 'dart:convert';
import 'dart:io';

/// The newest release Orbit knows about, as shown to the user.
class UpdateInfo {
  const UpdateInfo({
    required this.version,
    required this.releasePageUrl,
    this.apkUrl,
  });

  /// Leading `x.y.z` parsed from the release tag, e.g. `0.16.0`.
  final String version;

  /// The release page on GitHub (`html_url`).
  final String releasePageUrl;

  /// Direct download link for the arm64-v8a APK asset, or null when the
  /// release carries no such asset.
  final String? apkUrl;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UpdateInfo &&
          other.version == version &&
          other.releasePageUrl == releasePageUrl &&
          other.apkUrl == apkUrl;

  @override
  int get hashCode => Object.hash(version, releasePageUrl, apkUrl);

  @override
  String toString() =>
      'UpdateInfo(version: $version, releasePageUrl: $releasePageUrl, '
      'apkUrl: $apkUrl)';
}

/// Fetches [url] with [headers] and returns the HTTP status and body.
/// Tests inject a fake so no test touches the network.
typedef UpdateFetch =
    Future<({int statusCode, String body})> Function(
      Uri url,
      Map<String, String> headers,
    );

/// A parsed `x.y.z` version. Tags carry extra words (`v0.9.0-phase6a`);
/// only the leading three numbers count.
class AppVersion {
  const AppVersion(this.major, this.minor, this.patch);

  final int major;
  final int minor;
  final int patch;

  /// `x.y.z` as plain text.
  String get text => '$major.$minor.$patch';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppVersion &&
          other.major == major &&
          other.minor == minor &&
          other.patch == patch;

  @override
  int get hashCode => Object.hash(major, minor, patch);

  @override
  String toString() => text;
}

final _leadingVersion = RegExp(r'^v?(\d+)\.(\d+)\.(\d+)');

/// Parses the leading `x.y.z` of a tag like `v0.16.0` or
/// `v0.9.0-phase6a`. Returns null for tags that do not start that way.
AppVersion? parseVersionTag(String tag) {
  final match = _leadingVersion.firstMatch(tag.trim());
  if (match == null) return null;
  return AppVersion(
    int.parse(match.group(1)!),
    int.parse(match.group(2)!),
    int.parse(match.group(3)!),
  );
}

/// Compares two version texts by their leading `x.y.z`: negative when
/// [a] is older, zero when equal, positive when [a] is newer. A text
/// with no leading version counts as `0.0.0`.
int compareVersions(String a, String b) {
  final va = parseVersionTag(a) ?? const AppVersion(0, 0, 0);
  final vb = parseVersionTag(b) ?? const AppVersion(0, 0, 0);
  if (va.major != vb.major) return va.major - vb.major;
  if (va.minor != vb.minor) return va.minor - vb.minor;
  return va.patch - vb.patch;
}

/// True when [candidate] is a higher version than [current].
bool isNewerVersion(String candidate, String current) =>
    compareVersions(candidate, current) > 0;

/// Picks the newest usable release from a GitHub releases JSON body.
/// Drafts are skipped; prereleases are included. Tags that do not parse
/// are skipped. Returns null when nothing usable is in the body.
UpdateInfo? pickLatestRelease(String body) {
  Object? decoded;
  try {
    decoded = jsonDecode(body);
  } catch (_) {
    return null;
  }
  if (decoded is! List) return null;

  UpdateInfo? best;
  AppVersion? bestVersion;
  for (final entry in decoded) {
    if (entry is! Map) continue;
    if (entry['draft'] == true) continue;
    final tag = entry['tag_name'];
    if (tag is! String) continue;
    final version = parseVersionTag(tag);
    if (version == null) continue;

    final pageUrl = entry['html_url'];
    String? apkUrl;
    final assets = entry['assets'];
    if (assets is List) {
      for (final asset in assets) {
        if (asset is! Map) continue;
        final name = asset['name'];
        final downloadUrl = asset['browser_download_url'];
        if (name is String &&
            downloadUrl is String &&
            name.contains('arm64-v8a') &&
            name.endsWith('.apk')) {
          apkUrl = downloadUrl;
          break;
        }
      }
    }

    if (bestVersion == null ||
        compareVersions(version.text, bestVersion.text) > 0) {
      bestVersion = version;
      best = UpdateInfo(
        version: version.text,
        releasePageUrl: pageUrl is String ? pageUrl : '',
        apkUrl: apkUrl,
      );
    }
  }
  return best;
}

/// The result of an update check.
class UpdateCheckResult {
  const UpdateCheckResult({this.info, required this.failed});

  final UpdateInfo? info;
  final bool failed;

  bool get isNewer => info != null;
}

/// Checks GitHub Releases of skltn-ez/orbit for a newer Orbit version.
///
/// Uses the API as primary, and the Atom feed as a fallback on error or 403.
class UpdateChecker {
  UpdateChecker({UpdateFetch? fetch}) : _fetch = fetch ?? _httpFetch;

  final UpdateFetch _fetch;

  static final Uri releasesUri = Uri.parse(
    'https://api.github.com/repos/skltn-ez/orbit/releases?per_page=10',
  );
  static final Uri atomUri = Uri.parse(
    'https://github.com/skltn-ez/orbit/releases.atom',
  );

  static const Map<String, String> requestHeaders = {
    'Accept': 'application/vnd.github+json',
    'User-Agent': 'Orbit-app',
  };

  static const Duration requestTimeout = Duration(seconds: 8);

  Future<UpdateCheckResult> check() async {
    // 1. Try API
    try {
      final result = await _fetch(releasesUri, requestHeaders);
      if (result.statusCode == 200) {
        final info = pickLatestRelease(result.body);
        return UpdateCheckResult(info: info, failed: false);
      }
    } catch (_) {}

    // 2. Try Atom
    try {
      final result = await _fetch(atomUri, const {'User-Agent': 'Orbit-app'});
      if (result.statusCode == 200) {
        final info = _pickLatestAtomRelease(result.body);
        return UpdateCheckResult(info: info, failed: false);
      }
    } catch (_) {}

    return const UpdateCheckResult(info: null, failed: true);
  }

  UpdateInfo? _pickLatestAtomRelease(String body) {
    // Each entry block roughly:
    // <entry>
    //   ...
    //   <link rel="alternate" type="text/html"
    //     href="https://github.com/skltn-ez/orbit/releases/tag/v0.16.0"/>
    //   ...
    // </entry>
    final entryRegExp = RegExp(r'<entry>([\s\S]*?)<\/entry>');
    final linkRegExp = RegExp(
      r'href="(?:https://github\.com)?/skltn-ez/orbit/releases/tag/([^"]+)"',
    );

    UpdateInfo? best;
    AppVersion? bestVersion;

    for (final match in entryRegExp.allMatches(body)) {
      final entryContent = match.group(1);
      if (entryContent == null) continue;

      final linkMatch = linkRegExp.firstMatch(entryContent);
      if (linkMatch == null) continue;

      final tag = linkMatch.group(1);
      if (tag == null) continue;

      final version = parseVersionTag(tag);
      if (version == null) continue;

      if (bestVersion == null ||
          compareVersions(version.text, bestVersion.text) > 0) {
        bestVersion = version;
        best = UpdateInfo(
          version: version.text,
          releasePageUrl: 'https://github.com/skltn-ez/orbit/releases/tag/$tag',
          apkUrl:
              'https://github.com/skltn-ez/orbit/releases/download/$tag/app-arm64-v8a-release.apk',
        );
      }
    }
    return best;
  }

  static Future<({int statusCode, String body})> _httpFetch(
    Uri url,
    Map<String, String> headers,
  ) async {
    final client = HttpClient();
    try {
      final request = await client.getUrl(url).timeout(requestTimeout);
      headers.forEach(request.headers.set);
      final response = await request.close().timeout(requestTimeout);
      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(requestTimeout);
      return (statusCode: response.statusCode, body: body);
    } finally {
      client.close(force: true);
    }
  }
}
