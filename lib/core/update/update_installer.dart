import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'update_checker.dart';

/// The release tag (`v0.24.0`) an [UpdateInfo] points at, parsed from
/// the release page URL first, then the APK download URL. Null when
/// neither URL carries a tag — the caller then falls back to opening
/// the page directly.
String? releaseTagFor(UpdateInfo info) {
  final page = RegExp(
    r'/releases/tag/([^/?#]+)',
  ).firstMatch(info.releasePageUrl);
  if (page != null) return page.group(1);
  final apk = info.apkUrl;
  if (apk == null) return null;
  return RegExp(r'/releases/download/([^/?#]+)/').firstMatch(apk)?.group(1);
}

/// Native in-app install and background-check control through the
/// `orbit/update` MethodChannel.
///
/// [install] downloads the arm64 APK with DownloadManager and opens the
/// system installer; it returns false when the platform cannot start the
/// flow, and callers then fall back to [UrlOpener]. [setBackgroundChecks]
/// mirrors the `update.enabled` setting so the native JobScheduler job
/// schedules or cancels to match. Both never throw.
abstract class UpdateInstaller {
  const UpdateInstaller();

  /// Starts the download+install flow for release [tag] (e.g. `v0.24.0`).
  /// True when the flow started (download queued or the "install unknown
  /// apps" screen opened); false means fall back to the browser.
  Future<bool> install(String tag);

  /// Mirrors `update.enabled` to the native background-check job.
  /// True schedules the ~12 h check, false cancels it.
  Future<bool> setBackgroundChecks(bool enabled);

  /// Called when the app resumes: when an earlier install attempt parked
  /// on the "install unknown apps" settings screen and the permission is
  /// now granted, the native side starts the stored download without a
  /// second tap. True when a download was queued.
  Future<bool> resumePendingInstall();
}

/// The real [UpdateInstaller] backed by the `orbit/update` MethodChannel.
class ChannelUpdateInstaller extends UpdateInstaller {
  const ChannelUpdateInstaller();

  static const MethodChannel _channel = MethodChannel('orbit/update');

  Future<bool> _call(String method, [Object? arguments]) async {
    try {
      final ok = await _channel.invokeMethod<bool>(method, arguments);
      return ok ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<bool> install(String tag) => _call('install', tag);

  @override
  Future<bool> setBackgroundChecks(bool enabled) =>
      _call('setBackgroundChecks', enabled);

  @override
  Future<bool> resumePendingInstall() => _call('resumePendingInstall');
}

/// In-memory [UpdateInstaller] for tests. Records every call and returns
/// configurable results; [install] defaults to false so existing
/// urlOpener-fallback tests keep their behaviour.
class FakeUpdateInstaller extends UpdateInstaller {
  FakeUpdateInstaller({
    this.installResult = false,
    this.backgroundResult = true,
    this.resumeResult = false,
  });

  bool installResult;
  bool backgroundResult;
  bool resumeResult;

  final List<String> installedTags = [];
  final List<bool> backgroundCalls = [];
  int resumeCalls = 0;

  @override
  Future<bool> install(String tag) async {
    installedTags.add(tag);
    return installResult;
  }

  @override
  Future<bool> setBackgroundChecks(bool enabled) async {
    backgroundCalls.add(enabled);
    return backgroundResult;
  }

  @override
  Future<bool> resumePendingInstall() async {
    resumeCalls++;
    return resumeResult;
  }
}

/// The app-wide update installer. Tests override this with a
/// [FakeUpdateInstaller].
final updateInstallerProvider = Provider<UpdateInstaller>(
  (ref) => const ChannelUpdateInstaller(),
);
