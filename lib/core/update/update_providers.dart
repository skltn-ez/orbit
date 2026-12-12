import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/appearance/providers/appearance_providers.dart';
import '../../features/settings/data/settings_repository.dart';
import '../app_version.dart';
import '../time/clock.dart';
import 'update_checker.dart';
import 'update_installer.dart';

/// The three update-check settings keys in `app_settings`.
const updateEnabledKey = 'update.enabled';
const updateLastCheckKey = 'update.lastCheck';
const updateDismissedKey = 'update.dismissed';

/// How often the automatic check may run.
const updateCheckInterval = Duration(hours: 12);

/// The GitHub release checker. Tests override this with a fake.
final updateCheckerProvider = Provider<UpdateChecker>((ref) => UpdateChecker());

/// What the update feature knows right now.
class UpdateState {
  const UpdateState({this.info, this.enabled = true, this.dismissedVersion});

  /// The newest release from the last check, or null before any check.
  final UpdateInfo? info;

  /// Whether automatic checks are on (default on; off only when the
  /// setting reads exactly `false`).
  final bool enabled;

  /// The version the user tapped "Later" on, or null.
  final String? dismissedVersion;

  /// The banner shows only for a newer, not-dismissed version while
  /// checks are enabled.
  bool get showBanner =>
      enabled &&
      info != null &&
      isNewerVersion(info!.version, kAppVersion) &&
      info!.version != dismissedVersion;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UpdateState &&
          other.info == info &&
          other.enabled == enabled &&
          other.dismissedVersion == dismissedVersion;

  @override
  int get hashCode => Object.hash(info, enabled, dismissedVersion);
}

/// Runs update checks and keeps the visible [UpdateState].
///
/// Automatic checks fire on app start and when the app resumes, at most
/// once every 12 hours (`update.lastCheck` in `app_settings`, time from
/// the injected clock). "Check now" ignores the throttle.
class UpdateController extends StateNotifier<UpdateState> {
  UpdateController({
    required SettingsRepository repository,
    required UpdateChecker checker,
    required Clock clock,
    required UpdateInstaller installer,
  }) : _repository = repository,
       _checker = checker,
       _clock = clock,
       _installer = installer,
       super(const UpdateState()) {
    _load();
  }

  final SettingsRepository _repository;
  final UpdateChecker _checker;
  final Clock _clock;
  final UpdateInstaller _installer;

  /// The check currently in flight, so a manual "Check now" tapped during
  /// an automatic check waits for its real answer instead of reporting the
  /// stale state.
  Future<UpdateCheckResult?>? _inFlight;

  Future<void> _load() async {
    try {
      // Plain reads, not the watch stream: the first check must not wait
      // for a stream emission, and the values only change through this
      // controller (toggle, dismiss) or a restore.
      final enabledRaw = await _repository.get(updateEnabledKey);
      final dismissed = await _repository.get(updateDismissedKey);
      if (!mounted) return;
      state = state.copyWith(
        enabled: enabledRaw != 'false',
        dismissedVersion: dismissed,
      );
      // Mirror the flag so the native background job matches even when
      // the setting changed outside setEnabled (e.g. a restore). Not
      // awaited: the first automatic check must not wait on the channel.
      unawaited(_mirrorBackgroundChecks(state.enabled));
      await checkIfDue();
    } catch (_) {
      // No settings yet (or a closed database): stay silent, no banner.
    }
  }

  /// Automatic check: only when enabled and the 12 h window has passed.
  /// Called on app start and on resume.
  Future<void> checkIfDue() async {
    if (!mounted || _inFlight != null || !state.enabled) return;
    String? lastCheck;
    try {
      lastCheck = await _repository.get(updateLastCheckKey);
    } catch (_) {
      return;
    }
    if (!mounted) return;
    if (!_isDue(lastCheck, _clock())) return;
    await _runCheck();
  }

  /// Manual check from Settings: ignores the 12 h throttle. Returns the
  /// newest release info (possibly null) so the caller can say what the
  /// user already has or what is available.
  Future<UpdateCheckResult?> checkNow() async {
    if (!mounted) return null;
    final running = _inFlight;
    if (running != null) return running;
    return _runCheck();
  }

  bool _isDue(String? lastCheckRaw, DateTime nowUtc) {
    final lastMs = int.tryParse(lastCheckRaw ?? '');
    if (lastMs == null) return true;
    final last = DateTime.fromMillisecondsSinceEpoch(lastMs, isUtc: true);
    return nowUtc.difference(last) >= updateCheckInterval;
  }

  Future<UpdateCheckResult?> _runCheck() {
    final run = _performCheck();
    _inFlight = run;
    return run.whenComplete(() {
      if (identical(_inFlight, run)) _inFlight = null;
    });
  }

  Future<UpdateCheckResult?> _performCheck() async {
    try {
      final result = await _checker.check();
      if (!mounted) return result;
      if (result.info != null) {
        state = state.copyWith(info: result.info);
      }
      // Record the attempt even on failure, so offline does not hammer
      // GitHub on every resume.
      await _repository.set(
        updateLastCheckKey,
        _clock().toUtc().millisecondsSinceEpoch.toString(),
      );
      return result;
    } catch (_) {
      return null;
    }
  }

  /// Turns automatic checks on or off. Turning on checks at once.
  Future<void> setEnabled(bool enabled) async {
    await _repository.set(updateEnabledKey, enabled ? 'true' : 'false');
    await _mirrorBackgroundChecks(enabled);
    if (!mounted) return;
    state = state.copyWith(enabled: enabled);
    if (enabled) await checkIfDue();
  }

  /// Mirrors `update.enabled` to the native JobScheduler job. Never
  /// throws — a missing channel or platform refusal is not fatal.
  Future<void> _mirrorBackgroundChecks(bool enabled) async {
    try {
      await _installer.setBackgroundChecks(enabled);
    } catch (_) {}
  }

  /// "Later": hide this version until a newer one appears.
  Future<void> dismiss(String version) async {
    await _repository.set(updateDismissedKey, version);
    if (!mounted) return;
    state = state.copyWith(dismissedVersion: version);
  }
}

extension on UpdateState {
  UpdateState copyWith({
    UpdateInfo? info,
    bool? enabled,
    String? dismissedVersion,
  }) => UpdateState(
    info: info ?? this.info,
    enabled: enabled ?? this.enabled,
    dismissedVersion: dismissedVersion ?? this.dismissedVersion,
  );
}

/// The update state the banner and Settings read. Reading this provider
/// starts the controller, which loads the settings and runs the first
/// check when due — so a widget must watch it (the banner does).
final updateProvider = StateNotifierProvider<UpdateController, UpdateState>((
  ref,
) {
  return UpdateController(
    repository: ref.watch(settingsRepositoryProvider),
    checker: ref.watch(updateCheckerProvider),
    clock: ref.watch(clockProvider),
    installer: ref.watch(updateInstallerProvider),
  );
});
