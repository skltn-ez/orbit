import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart';
import '../../../core/db/providers.dart';
import '../../../core/theme/orbit_palette.dart';
import '../../settings/data/settings_repository.dart';

/// `theme.preset` — a preset id or `custom`.
const themePresetKey = 'theme.preset';

/// `theme.custom` — JSON of the eight custom picks.
const themeCustomKey = 'theme.custom';

/// `theme.doneColour` — `white` | `mint` | `amber` | `sky`. Absent means the
/// theme's own default done colour.
const themeDoneColourKey = 'theme.doneColour';

/// `theme.corners` — `tight` | `soft`. Absent means `tight`.
const themeCornersKey = 'theme.corners';

/// `theme.monoMigrated` — `1` once the one-time switch to Mono has run.
const themeMonoMigratedKey = 'theme.monoMigrated';

/// The selectable done colours and their swatch values.
const Map<String, Color> orbitDoneColours = {
  'white': Color(0xFFF4F4F5),
  'mint': Color(0xFF7EE0B5),
  'amber': Color(0xFFF5C26B),
  'sky': Color(0xFF8CC8FF),
};

/// The selectable corner settings, in display order.
const List<String> orbitCornersOptions = ['tight', 'soft'];

final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => SettingsRepository(ref.watch(appDatabaseProvider)),
);

/// The chosen theme: a preset id plus the current custom palette, the done
/// colour override and the corners setting. Missing or invalid values fall
/// back to Mono (the default look), the theme's own done colour and tight
/// corners.
class AppearanceState {
  const AppearanceState({
    required this.presetId,
    required this.custom,
    this.hasCustom = false,
    this.doneColour,
    this.corners = 'tight',
  });

  final String presetId;

  /// The custom palette, or Mono when the user never made one.
  final OrbitPalette custom;

  /// Whether `theme.custom` exists in settings.
  final bool hasCustom;

  /// A `theme.doneColour` key, or null for the theme's own default.
  final String? doneColour;

  /// `tight` or `soft`.
  final String corners;

  bool get isCustom => presetId == 'custom';

  OrbitPalette get palette =>
      isCustom ? custom : (OrbitPalette.byId(presetId) ?? OrbitPalette.mono);
}

/// The theme as read from `app_settings`, live. The first emission also runs
/// the one-time Mono migration: existing installs are switched to Mono once
/// (`theme.preset = mono` + `theme.monoMigrated = 1` in one transaction,
/// `theme.custom` untouched so they can switch back). After the flag exists
/// the user's own preset choice is never overwritten again.
final appearanceProvider = StreamProvider<AppearanceState>((ref) async* {
  final repository = ref.watch(settingsRepositoryProvider);
  var migrationChecked = false;
  await for (final values in repository.watchAll()) {
    if (!migrationChecked) {
      migrationChecked = true;
      if (values[themeMonoMigratedKey] != '1') {
        await _migrateToMono(ref);
        continue; // the settings write re-emits with the migrated values
      }
    }
    final rawPreset = values[themePresetKey];
    final rawCustom = values[themeCustomKey];
    final parsedCustom = rawCustom == null
        ? null
        : OrbitPalette.fromJson(rawCustom);
    final presetId =
        rawPreset == 'custom' || OrbitPalette.byId(rawPreset ?? '') != null
        ? rawPreset!
        : OrbitPalette.mono.id;
    final rawDone = values[themeDoneColourKey];
    yield AppearanceState(
      presetId: presetId,
      custom: parsedCustom ?? OrbitPalette.mono,
      hasCustom: parsedCustom != null,
      doneColour: orbitDoneColours.containsKey(rawDone) ? rawDone : null,
      corners: values[themeCornersKey] == 'soft' ? 'soft' : 'tight',
    );
  }
});

/// Writes `theme.preset = mono` and `theme.monoMigrated = 1` atomically.
Future<void> _migrateToMono(Ref ref) {
  final db = ref.read(appDatabaseProvider);
  return db.transaction(() async {
    await db.into(db.appSettings).insertOnConflictUpdate(
      AppSettingsCompanion.insert(key: themePresetKey, value: 'mono'),
    );
    await db.into(db.appSettings).insertOnConflictUpdate(
      AppSettingsCompanion.insert(key: themeMonoMigratedKey, value: '1'),
    );
  });
}

/// The palette every screen draws with. Loading (or an unreadable
/// `app_settings` row) keeps the default Mono palette.
final orbitPaletteProvider = Provider<OrbitPalette>((ref) {
  final state = ref.watch(appearanceProvider).value;
  return state?.palette ?? OrbitPalette.mono;
});

/// Commands used by the Appearance screen.
class AppearanceController {
  AppearanceController(this._repository);

  final SettingsRepository _repository;

  Future<void> selectPreset(String presetId) =>
      _repository.set(themePresetKey, presetId);

  /// Copies [palette] into `theme.custom` and switches to it.
  Future<void> useCustom(OrbitPalette palette) async {
    await _repository.set(themeCustomKey, palette.toJson());
    await _repository.set(themePresetKey, 'custom');
  }

  /// Saves new custom picks without changing the selected theme.
  Future<void> saveCustom(OrbitPalette palette) =>
      _repository.set(themeCustomKey, palette.toJson());

  Future<void> selectCustom() => _repository.set(themePresetKey, 'custom');

  /// `white` | `mint` | `amber` | `sky` — see [orbitDoneColours].
  Future<void> selectDoneColour(String key) =>
      _repository.set(themeDoneColourKey, key);

  /// `tight` | `soft` — see [orbitCornersOptions].
  Future<void> selectCorners(String key) =>
      _repository.set(themeCornersKey, key);
}

final appearanceControllerProvider = Provider<AppearanceController>(
  (ref) => AppearanceController(ref.watch(settingsRepositoryProvider)),
);
