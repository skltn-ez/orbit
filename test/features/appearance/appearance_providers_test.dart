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

  /// Marks the one-time Mono migration as already run, so a test can seed a
  /// preset choice the way a post-migration install would have it.
  Future<void> seedMigrated() =>
      container.read(settingsRepositoryProvider).set(themeMonoMigratedKey, '1');

  group('one-time Mono migration', () {
    test('a fresh DB switches to Mono and sets the flag', () async {
      final state = await container.read(appearanceProvider.future);
      expect(state.presetId, 'mono');
      expect(state.palette, OrbitPalette.mono);

      final rows = await db.select(db.appSettings).get();
      final values = {for (final r in rows) r.key: r.value};
      expect(values[themePresetKey], 'mono');
      expect(values[themeMonoMigratedKey], '1');
    });

    test('an existing preset without the flag is switched to Mono once', () async {
      final repo = container.read(settingsRepositoryProvider);
      await repo.set(themePresetKey, 'blocks');

      final state = await container.read(appearanceProvider.future);
      expect(state.presetId, 'mono');
      expect(state.palette, OrbitPalette.mono);

      final rows = await db.select(db.appSettings).get();
      final values = {for (final r in rows) r.key: r.value};
      expect(values[themePresetKey], 'mono');
      expect(values[themeMonoMigratedKey], '1');
      // theme.custom is never touched by the migration.
      expect(values.containsKey(themeCustomKey), isFalse);
    });

    test('with the flag set, a saved preset is used', () async {
      final repo = container.read(settingsRepositoryProvider);
      await repo.set(themeMonoMigratedKey, '1');
      await repo.set(themePresetKey, 'blocks');

      final state = await container.read(appearanceProvider.future);
      expect(state.presetId, 'blocks');
      expect(state.palette, OrbitPalette.blocks);
    });

    test('running again writes nothing the second time', () async {
      await container.read(appearanceProvider.future);
      final afterFirst = await db.select(db.appSettings).get();

      // A second subscription (e.g. next launch) must not write again.
      final container2 = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
      addTearDown(container2.dispose);
      await container2.read(appearanceProvider.future);
      final afterSecond = await db.select(db.appSettings).get();

      expect(afterSecond.length, afterFirst.length);
      expect(
        {for (final r in afterSecond) r.key: r.value},
        {for (final r in afterFirst) r.key: r.value},
      );
    });
  });

  test('invalid custom JSON falls back to Mono', () async {
    await seedMigrated();
    final repo = container.read(settingsRepositoryProvider);
    await repo.set(themePresetKey, 'custom');
    await repo.set(themeCustomKey, 'this is not json');

    final state = await container.read(appearanceProvider.future);
    expect(state.presetId, 'custom');
    expect(state.hasCustom, isFalse);
    expect(state.palette, OrbitPalette.mono);
  });

  test('unknown preset id falls back to Mono', () async {
    await seedMigrated();
    await container
        .read(settingsRepositoryProvider)
        .set(themePresetKey, 'does-not-exist');
    final state = await container.read(appearanceProvider.future);
    expect(state.palette, OrbitPalette.mono);
  });

  test('a saved preset is used', () async {
    await seedMigrated();
    await container
        .read(settingsRepositoryProvider)
        .set(themePresetKey, 'nord');
    final state = await container.read(appearanceProvider.future);
    expect(state.presetId, 'nord');
    expect(state.palette.ground, OrbitPalette.nord.ground);
  });

  test('valid custom JSON round-trips through settings', () async {
    await seedMigrated();
    final custom = OrbitPalette.mono.copyFrom(OrbitPalette.tokyoNight);
    await container.read(appearanceControllerProvider).useCustom(custom);

    final state = await container.read(appearanceProvider.future);
    expect(state.presetId, 'custom');
    expect(state.isCustom, isTrue);
    expect(state.hasCustom, isTrue);
    expect(state.palette.ground, OrbitPalette.tokyoNight.ground);
    expect(state.palette.customFrom, 'tokyo-night');
  });

  group('done colour and corners', () {
    test('absent keys mean the theme default and tight corners', () async {
      await seedMigrated();
      final state = await container.read(appearanceProvider.future);
      expect(state.doneColour, isNull);
      expect(state.corners, 'tight');
    });

    test('selectDoneColour stores a valid key', () async {
      await seedMigrated();
      await container
          .read(appearanceControllerProvider)
          .selectDoneColour('mint');
      final state = await container.read(appearanceProvider.future);
      expect(state.doneColour, 'mint');
    });

    test('an unknown done colour reads as absent', () async {
      await seedMigrated();
      await container
          .read(settingsRepositoryProvider)
          .set(themeDoneColourKey, 'chartreuse');
      final state = await container.read(appearanceProvider.future);
      expect(state.doneColour, isNull);
    });

    test('selectCorners stores soft', () async {
      await seedMigrated();
      await container
          .read(appearanceControllerProvider)
          .selectCorners('soft');
      final state = await container.read(appearanceProvider.future);
      expect(state.corners, 'soft');
    });
  });

  test('re-writing identical colours does not change the palette', () async {
    // orbitPaletteProvider feeds AnimatedTheme: an app_settings write that
    // produces the same palette must not re-emit, or the theme would
    // re-animate for no reason.
    await seedMigrated();
    final custom = OrbitPalette.mono.copyFrom(OrbitPalette.nord);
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
