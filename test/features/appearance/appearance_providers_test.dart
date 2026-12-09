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
}
