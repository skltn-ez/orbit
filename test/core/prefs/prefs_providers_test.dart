import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/prefs/prefs_providers.dart';
import 'package:orbit/core/prefs/prefs_repository.dart';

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

  /// Seeds the raw `app_settings` rows the way an older install or a
  /// restore would leave them.
  Future<void> seedRaw(Map<String, String> values) async {
    for (final entry in values.entries) {
      await db
          .into(db.appSettings)
          .insertOnConflictUpdate(
            AppSettingsCompanion.insert(key: entry.key, value: entry.value),
          );
    }
  }

  test('absent keys give the spec defaults', () async {
    final state = await container.read(prefsProvider.future);
    expect(state.haptics, isTrue);
    expect(state.shrinkNav, isTrue);
    expect(state.showPaused, isTrue);
    expect(state.onlyToday, isFalse);
    expect(state.viewSwitcher, isTrue);
    expect(state.weekStart, 'mon');
    expect(state.tickEffect, isTrue);
    expect(state.completedLast, isFalse);
  });

  test("stored '1'/'0' values are read per flag", () async {
    await seedRaw({
      prefsHapticsKey: '0',
      prefsShrinkNavKey: '0',
      prefsShowPausedKey: '0',
      prefsOnlyTodayKey: '1',
      prefsViewSwitcherKey: '0',
      prefsTickEffectKey: '0',
      prefsCompletedLastKey: '1',
    });
    final state = await container.read(prefsProvider.future);
    expect(state.haptics, isFalse);
    expect(state.shrinkNav, isFalse);
    expect(state.showPaused, isFalse);
    expect(state.onlyToday, isTrue);
    expect(state.viewSwitcher, isFalse);
    expect(state.tickEffect, isFalse);
    expect(state.completedLast, isTrue);
  });

  test('an unexpected value falls back to the default', () async {
    await seedRaw({prefsHapticsKey: 'yes', prefsOnlyTodayKey: 'true'});
    final state = await container.read(prefsProvider.future);
    expect(state.haptics, isTrue);
    expect(state.onlyToday, isFalse);
  });

  test('the controller writes 1/0 rows that the stream picks up', () async {
    final controller = container.read(prefsControllerProvider);
    await controller.set(prefsHapticsKey, false);
    await controller.set(prefsOnlyTodayKey, true);

    final rows = await db.select(db.appSettings).get();
    final values = {for (final r in rows) r.key: r.value};
    expect(values[prefsHapticsKey], '0');
    expect(values[prefsOnlyTodayKey], '1');

    // The live provider re-emits with the new flags.
    for (var i = 0; i < 100; i++) {
      final state = container.read(prefsProvider).value;
      if (state != null && !state.haptics && state.onlyToday) break;
      await pumpEventQueue();
    }
    final state = container.read(prefsProvider).value!;
    expect(state.haptics, isFalse);
    expect(state.onlyToday, isTrue);
    // Untouched flags keep their defaults.
    expect(state.shrinkNav, isTrue);
    expect(state.showPaused, isTrue);
    expect(state.viewSwitcher, isTrue);
  });

  /// Waits for [prefsProvider] to emit a state matching [matches].
  Future<PrefsState> waitForState(bool Function(PrefsState) matches) async {
    for (var i = 0; i < 100; i++) {
      final state = container.read(prefsProvider).value;
      if (state != null && matches(state)) return state;
      await pumpEventQueue();
    }
    fail('prefsProvider never emitted the expected state');
  }

  test('weekStart reads mon/sun/sat and rejects anything else', () async {
    var state = await container.read(prefsProvider.future);
    expect(state.weekStart, 'mon');

    await seedRaw({prefsWeekStartKey: 'sun'});
    state = await waitForState((s) => s.weekStart == 'sun');
    expect(state.weekStart, 'sun');

    await seedRaw({prefsWeekStartKey: 'sat'});
    state = await waitForState((s) => s.weekStart == 'sat');
    expect(state.weekStart, 'sat');

    await seedRaw({prefsWeekStartKey: 'tue'});
    state = await waitForState((s) => s.weekStart == 'mon');
    expect(state.weekStart, 'mon');
  });

  test('weekStartWeekdayProvider maps the choice to a weekday int', () async {
    expect(container.read(weekStartWeekdayProvider), DateTime.monday);

    await seedRaw({prefsWeekStartKey: 'sun'});
    await waitForState((s) => s.weekStart == 'sun');
    expect(container.read(weekStartWeekdayProvider), DateTime.sunday);

    await seedRaw({prefsWeekStartKey: 'sat'});
    await waitForState((s) => s.weekStart == 'sat');
    expect(container.read(weekStartWeekdayProvider), DateTime.saturday);
  });

  test('PrefsRepository.get honours its fallback', () async {
    final repo = container.read(prefsRepositoryProvider);
    expect(await repo.get(prefsHapticsKey, fallback: true), isTrue);
    await repo.set(prefsHapticsKey, false);
    expect(await repo.get(prefsHapticsKey, fallback: true), isFalse);
  });
}
