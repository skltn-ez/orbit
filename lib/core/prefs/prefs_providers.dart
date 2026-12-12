import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/appearance/providers/appearance_providers.dart';
import 'prefs_repository.dart';

/// The stored `prefs.weekStart` values, in the order the Preferences row
/// shows them (docs/design/redesign/values/prefs.md row 1).
const weekStartOptions = <String>['sun', 'mon', 'sat'];

/// The first weekday of the user's week as a `DateTime.weekday` int
/// (Mon=1 … Sun=7): 'mon' -> 1, 'sat' -> 6, 'sun' -> 7. Every week grid
/// reads this; the default 'mon' keeps today's behaviour.
final weekStartWeekdayProvider = Provider<int>((ref) {
  final raw = ref.watch(prefsProvider).value?.weekStart ?? 'mon';
  return switch (raw) {
    'sun' => DateTime.sunday,
    'sat' => DateTime.saturday,
    _ => DateTime.monday,
  };
});

/// The Preferences flags as the app sees them right now. Every field
/// defaults to the spec value when its `app_settings` key is absent.
class PrefsState {
  const PrefsState({
    this.haptics = true,
    this.shrinkNav = true,
    this.showPaused = true,
    this.onlyToday = false,
    this.viewSwitcher = true,
    this.weekStart = 'mon',
    this.tickEffect = true,
    this.completedLast = false,
  });

  /// `prefs.haptics` — a light buzz on tick and log.
  final bool haptics;

  /// `prefs.shrinkNav` — the nav pill collapses to icons on scroll.
  final bool shrinkNav;

  /// `prefs.showPaused` — the collapsed Paused group under habits.
  final bool showPaused;

  /// `prefs.onlyToday` — hide habits not scheduled today.
  final bool onlyToday;

  /// `prefs.viewSwitcher` — Week/Month/Year buttons on Today.
  final bool viewSwitcher;

  /// `prefs.weekStart` — 'mon' / 'sun' / 'sat'; anything else reads as 'mon'.
  final String weekStart;

  /// `prefs.tickEffect` — the pop on the tick when a habit is finished.
  final bool tickEffect;

  /// `prefs.completedLast` — finished habits sink to the bottom of Today.
  /// Off by default so existing users keep today's order.
  final bool completedLast;

  static bool _flag(Map<String, String> values, String key, bool fallback) =>
      switch (values[key]) {
        '1' => true,
        '0' => false,
        _ => fallback,
      };

  factory PrefsState.fromValues(Map<String, String> values) => PrefsState(
    haptics: _flag(values, prefsHapticsKey, true),
    shrinkNav: _flag(values, prefsShrinkNavKey, true),
    showPaused: _flag(values, prefsShowPausedKey, true),
    onlyToday: _flag(values, prefsOnlyTodayKey, false),
    viewSwitcher: _flag(values, prefsViewSwitcherKey, true),
    weekStart: weekStartOptions.contains(values[prefsWeekStartKey])
        ? values[prefsWeekStartKey]!
        : 'mon',
    tickEffect: _flag(values, prefsTickEffectKey, true),
    completedLast: _flag(values, prefsCompletedLastKey, false),
  );
}

/// Live Preferences flags, read from `app_settings`. Follows restores:
/// the settings stream re-emits after `appDatabaseProvider` is swapped.
final prefsProvider = StreamProvider<PrefsState>(
  (ref) => ref
      .watch(settingsRepositoryProvider)
      .watchAll()
      .map(PrefsState.fromValues),
);

/// Commands for the Preferences screen. Writes go to `app_settings`; the
/// [prefsProvider] stream updates every listener.
class PrefsController {
  PrefsController(this._repository);

  final PrefsRepository _repository;

  Future<void> set(String key, bool value) => _repository.set(key, value);

  /// Writes a non-flag value (the Week starts choice).
  Future<void> setValue(String key, String value) =>
      _repository.setValue(key, value);
}

final prefsRepositoryProvider = Provider<PrefsRepository>(
  (ref) => PrefsRepository(ref.watch(settingsRepositoryProvider)),
);

final prefsControllerProvider = Provider<PrefsController>(
  (ref) => PrefsController(ref.watch(prefsRepositoryProvider)),
);
