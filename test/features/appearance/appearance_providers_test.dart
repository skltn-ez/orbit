import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/theme/orbit_palette.dart';
import 'package:orbit/features/appearance/providers/appearance_providers.dart';

void main() {
  late AppDatabase db;
  late ProviderContainer container;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
    container = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(db)],
    );
    addTearDown(container.dispose);
  });

  tearDown(() => db.close());

  test('no settings means Blocks', () async {
    final state = await container.read(appearanceProvider.future);
    expect(state.presetId, 'blocks');
    expect(state.palette, OrbitPalette.blocks);
    expect(state.hasCustom, isFalse);
  });

  test('invalid custom JSON falls back to Blocks', () async {
    final repo = container.read(settingsRepositoryProvider);
    await repo.set(themePresetKey, 'custom');
    await repo.set(themeCustomKey, 'this is not json');

    final state = await container.read(appearanceProvider.future);
    expect(state.presetId, 'custom');
    expect(state.hasCustom, isFalse);
    expect(state.palette, OrbitPalette.blocks);
  });

  test('unknown preset id falls back to Blocks', () async {
    final repo = container.read(settingsRepositoryProvider);
    await repo.set(themePresetKey, 'does-not-exist');
    final state = await container.read(appearanceProvider.future);
    expect(state.palette, OrbitPalette.blocks);
  });

  test('a saved preset is used', () async {
    await container.read(settingsRepositoryProvider).set(themePresetKey, 'nord');
    final state = await container.read(appearanceProvider.future);
    expect(state.presetId, 'nord');
    expect(state.palette.ground, OrbitPalette.nord.ground);
  });

  test('valid custom JSON round-trips through settings', () async {
    final custom = OrbitPalette.blocks.copyFrom(OrbitPalette.tokyoNight);
    await container.read(appearanceControllerProvider).useCustom(custom);

    final state = await container.read(appearanceProvider.future);
    expect(state.presetId, 'custom');
    expect(state.isCustom, isTrue);
    expect(state.hasCustom, isTrue);
    expect(state.palette.ground, OrbitPalette.tokyoNight.ground);
    expect(state.palette.customFrom, 'tokyo-night');
  });

  test('re-writing identical colours does not change the palette', () async {
    // orbitPaletteProvider feeds AnimatedTheme: an app_settings write that
    // produces the same palette must not re-emit, or the theme would
    // re-animate for no reason.
    final custom = OrbitPalette.blocks.copyFrom(OrbitPalette.nord);
    final controller = container.read(appearanceControllerProvider);
    await controller.useCustom(custom);
    // useCustom writes theme.custom then theme.preset; wait for the
    // emission where the custom palette is live.
    for (var i = 0; i < 100; i++) {
      if (container.read(orbitPaletteProvider) == custom) break;
      await pumpEventQueue();
    }
    expect(container.read(orbitPaletteProvider), custom);

    final emissions = <OrbitPalette>[];
    final sub = container.listen(
      orbitPaletteProvider,
      (_, next) => emissions.add(next),
    );
    addTearDown(sub.close);

    await controller.saveCustom(custom);
    // Flush the settings write through the watch stream; the palette must
    // stay deduped the whole way.
    for (var i = 0; i < 100; i++) {
      await pumpEventQueue();
    }
    expect(emissions, isEmpty);
  });
}
