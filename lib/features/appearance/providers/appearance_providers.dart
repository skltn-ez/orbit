import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/providers.dart';
import '../../../core/theme/orbit_palette.dart';
import '../../settings/data/settings_repository.dart';

/// `theme.preset` — a preset id or `custom`.
const themePresetKey = 'theme.preset';

/// `theme.custom` — JSON of the eight custom picks.
const themeCustomKey = 'theme.custom';

final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => SettingsRepository(ref.watch(appDatabaseProvider)),
);

/// The chosen theme: a preset id plus the current custom palette. Missing or
/// invalid values fall back to Blocks (the default look).
class AppearanceState {
  const AppearanceState({
    required this.presetId,
    required this.custom,
    this.hasCustom = false,
  });

  final String presetId;

  /// The custom palette, or Blocks when the user never made one.
  final OrbitPalette custom;

  /// Whether `theme.custom` exists in settings.
  final bool hasCustom;

  bool get isCustom => presetId == 'custom';

  OrbitPalette get palette =>
      isCustom ? custom : (OrbitPalette.byId(presetId) ?? OrbitPalette.blocks);
}

/// The theme as read from `app_settings`, live.
final appearanceProvider = StreamProvider<AppearanceState>((ref) {
  final repository = ref.watch(settingsRepositoryProvider);
  return repository.watchAll().map((values) {
    final rawPreset = values[themePresetKey];
    final rawCustom = values[themeCustomKey];
    final parsedCustom = rawCustom == null
        ? null
        : OrbitPalette.fromJson(rawCustom);
    final presetId =
        rawPreset == 'custom' || OrbitPalette.byId(rawPreset ?? '') != null
        ? rawPreset!
        : OrbitPalette.blocks.id;
    return AppearanceState(
      presetId: presetId,
      custom: parsedCustom ?? OrbitPalette.blocks,
      hasCustom: parsedCustom != null,
    );
  });
});

/// The palette every screen draws with. Loading (or an unreadable
/// `app_settings` row) keeps the default Blocks palette.
final orbitPaletteProvider = Provider<OrbitPalette>((ref) {
  final state = ref.watch(appearanceProvider).value;
  return state?.palette ?? OrbitPalette.blocks;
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
}

final appearanceControllerProvider = Provider<AppearanceController>(
  (ref) => AppearanceController(ref.watch(settingsRepositoryProvider)),
);
