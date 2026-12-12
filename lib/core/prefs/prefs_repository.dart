import '../../features/settings/data/settings_repository.dart';

/// `app_settings` keys for the Preferences flags
/// (docs/redesign/REDESIGN-SPEC.md §4). Values are stored as '1'/'0'; an
/// absent key — or anything that is not exactly '0' — means the flag's
/// default, which lives in [PrefsState].
///
/// `update.enabled` is NOT here: the update checker already owns that key
/// ('true'/'false') and the Preferences screen writes through
/// `UpdateController.setEnabled`.
const prefsHapticsKey = 'prefs.haptics';
const prefsShrinkNavKey = 'prefs.shrinkNav';
const prefsShowPausedKey = 'prefs.showPaused';
const prefsOnlyTodayKey = 'prefs.onlyToday';
const prefsViewSwitcherKey = 'prefs.viewSwitcher';
const prefsTickEffectKey = 'prefs.tickEffect';
const prefsCompletedLastKey = 'prefs.completedLast';
const prefsQuotesKey = 'prefs.quotes';

/// `prefs.weekStart` — dropped preference (QUESTIONS #15): week grids are
/// always Monday-start and a stored 'mon' / 'sun' / 'sat' value is ignored.
/// The key stays so an old stored value is never deleted and still
/// round-trips through backup.
const prefsWeekStartKey = 'prefs.weekStart';

/// Every Preferences key the app has written, in screen order — including
/// the dropped [prefsWeekStartKey].
const prefsFlagKeys = <String>[
  prefsHapticsKey,
  prefsOnlyTodayKey,
  prefsShowPausedKey,
  prefsViewSwitcherKey,
  prefsShrinkNavKey,
  prefsWeekStartKey,
  prefsTickEffectKey,
  prefsCompletedLastKey,
  prefsQuotesKey,
];

/// Typed '1'/'0' access to the Preferences flags on top of the shared
/// `app_settings` key/value store. Because the flags are plain rows, a
/// backup carries them for free.
class PrefsRepository {
  PrefsRepository(this._settings);

  final SettingsRepository _settings;

  /// The stored flag, or [fallback] when the key is absent or holds an
  /// unexpected value.
  Future<bool> get(String key, {required bool fallback}) async {
    final raw = await _settings.get(key);
    return switch (raw) {
      '1' => true,
      '0' => false,
      _ => fallback,
    };
  }

  Future<void> set(String key, bool value) =>
      _settings.set(key, value ? '1' : '0');

  /// Writes a non-flag value verbatim (used by tests to seed legacy rows
  /// such as `prefs.weekStart` = 'sun').
  Future<void> setValue(String key, String value) => _settings.set(key, value);
}
