import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:orbit/app/orbit_app.dart';
import 'package:orbit/app/router.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/prefs/prefs_repository.dart';
import 'package:orbit/core/theme/orbit_colors.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/core/update/update_checker.dart';
import 'package:orbit/core/update/update_installer.dart';
import 'package:orbit/core/update/update_providers.dart';
import 'package:orbit/features/settings/ui/preferences_screen.dart';

import '../../helpers/orbit_test_harness.dart';

/// Settings → Preferences (docs/redesign/REDESIGN-SPEC.md §4).
void main() {
  setUp(useOrbitReducedMotion);

  final fixedInstant = DateTime.utc(2026, 3, 11, 2, 15);

  late AppDatabase db;
  late GoRouter router;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
  });

  tearDown(() => db.close());

  Future<void> pumpPreferences(
    WidgetTester tester, {
    Map<String, String> seeded = const {},
    Size size = const Size(400, 1400),
    double textScale = 1,
  }) async {
    for (final entry in seeded.entries) {
      await db
          .into(db.appSettings)
          .insertOnConflictUpdate(
            AppSettingsCompanion.insert(key: entry.key, value: entry.value),
          );
    }
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    router = buildOrbitRouter();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => fixedInstant),
          nowTickProvider.overrideWith((ref) => Stream.value(fixedInstant)),
          updateCheckerProvider.overrideWithValue(_FakeChecker()),
          updateInstallerProvider.overrideWithValue(FakeUpdateInstaller()),
        ],
        child: OrbitApp(router: router),
      ),
    );
    await tester.pumpAndSettle();
    router.push('/settings/preferences');
    await tester.pumpAndSettle();
  }

  Future<void> disposeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    await tester.pump(Duration.zero);
    await tester.runAsync(() => db.close());
  }

  /// The colour of the 'On'/'Off' label inside one segment — onAccent when
  /// selected, text3 when not.
  Color segmentLabelColor(WidgetTester tester, String key) {
    final element = tester.element(find.byKey(Key(key)));
    final colors = Theme.of(element).extension<OrbitColors>()!;
    final text = tester.widget<Text>(
      find.descendant(
        of: find.byKey(Key(key)),
        matching: find.text(key.endsWith('-on') ? 'On' : 'Off'),
      ),
    );
    return text.style!.color! == colors.onAccent
        ? colors.onAccent
        : colors.text3;
  }

  testWidgets('shows the three groups and the eight built rows', (
    tester,
  ) async {
    await pumpPreferences(tester);

    expect(find.text('Preferences'), findsWidgets);
    expect(find.text('GENERAL'), findsOneWidget);
    expect(find.text('TODAY'), findsOneWidget);
    expect(find.text('UPDATES'), findsOneWidget);

    for (final title in [
      'Tick effect',
      'Haptics',
      'Completed last',
      'Only today\u2019s habits',
      'Show paused group',
      'View switcher',
      'Quotes',
      'Shrink nav on scroll',
      'Check for updates',
    ]) {
      expect(find.text(title), findsOneWidget);
    }
    // Cut-line rows are not shown (QUESTIONS #15).
    for (final cut in ['Day starts', 'Week starts']) {
      expect(find.text(cut), findsNothing);
    }

    await disposeApp(tester);
  });

  testWidgets('defaults: every flag On except Only today and Completed last', (
    tester,
  ) async {
    await pumpPreferences(tester);
    final colors = Theme.of(
      tester.element(find.byType(PreferencesScreen)),
    ).extension<OrbitColors>()!;

    for (final id in [
      'tick-effect',
      'haptics',
      'show-paused',
      'view-switcher',
      'quotes',
      'shrink-nav',
      'check-updates',
    ]) {
      expect(segmentLabelColor(tester, 'pref-$id-seg-on'), colors.onAccent);
      expect(segmentLabelColor(tester, 'pref-$id-seg-off'), colors.text3);
    }
    for (final id in ['only-today', 'completed-last']) {
      expect(segmentLabelColor(tester, 'pref-$id-seg-off'), colors.onAccent);
      expect(segmentLabelColor(tester, 'pref-$id-seg-on'), colors.text3);
    }

    await disposeApp(tester);
  });

  testWidgets('toggling Haptics writes prefs.haptics', (tester) async {
    await pumpPreferences(tester);

    await tester.tap(find.byKey(const Key('pref-haptics-seg-off')));
    await tester.pumpAndSettle();

    final row = (await db.select(db.appSettings).get())
        .where((r) => r.key == prefsHapticsKey)
        .single;
    expect(row.value, '0');

    await disposeApp(tester);
  });

  testWidgets('toggling Tick effect and Completed last writes their keys', (
    tester,
  ) async {
    await pumpPreferences(tester);

    await tester.tap(find.byKey(const Key('pref-tick-effect-seg-off')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pref-completed-last-seg-on')));
    await tester.pumpAndSettle();

    final values = {
      for (final r in await db.select(db.appSettings).get()) r.key: r.value,
    };
    expect(values[prefsTickEffectKey], '0');
    expect(values[prefsCompletedLastKey], '1');

    await disposeApp(tester);
  });

  testWidgets('seeded flags render their stored state', (tester) async {
    await pumpPreferences(
      tester,
      seeded: {prefsShowPausedKey: '0', prefsOnlyTodayKey: '1'},
    );
    final colors = Theme.of(
      tester.element(find.byType(PreferencesScreen)),
    ).extension<OrbitColors>()!;

    expect(
      segmentLabelColor(tester, 'pref-show-paused-seg-off'),
      colors.onAccent,
    );
    expect(
      segmentLabelColor(tester, 'pref-only-today-seg-on'),
      colors.onAccent,
    );

    await disposeApp(tester);
  });

  testWidgets('Check for updates writes update.enabled', (tester) async {
    await pumpPreferences(tester);

    await tester.tap(find.byKey(const Key('pref-check-updates-seg-off')));
    await tester.pumpAndSettle();

    final row = (await db.select(db.appSettings).get())
        .where((r) => r.key == updateEnabledKey)
        .single;
    expect(row.value, 'false');
    // The controller state follows too.
    expect(
      ProviderScope.containerOf(
        tester.element(find.byType(PreferencesScreen)),
      ).read(updateProvider).enabled,
      isFalse,
    );

    await disposeApp(tester);
  });

  testWidgets('fits 320dp at 1.3x text', (tester) async {
    await pumpPreferences(tester, size: const Size(320, 1400), textScale: 1.3);

    expect(tester.takeException(), isNull);
    expect(
      tester.widget<Text>(find.text('Preferences').first).style?.fontSize,
      26,
    );
    expect(find.text('Shrink nav on scroll'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('Preferences chevrons align and subtitles stay one line', (
    tester,
  ) async {
    await pumpPreferences(tester);

    final chevrons = find.byWidgetPredicate(
      (widget) =>
          widget is Icon &&
          widget.key is ValueKey<String> &&
          (widget.key! as ValueKey<String>).value.startsWith(
            'settings-row-chevron-',
          ),
    );
    final xs = [
      for (final element in tester.widgetList<Icon>(chevrons))
        tester.getTopRight(find.byWidget(element)).dx,
    ];
    expect(xs.toSet(), hasLength(1));

    final subtitles = tester.widgetList<Text>(
      find.byWidgetPredicate(
        (widget) =>
            widget is Text &&
            widget.key is ValueKey<String> &&
            (widget.key! as ValueKey<String>).value.startsWith(
              'settings-row-subtitle-',
            ),
      ),
    );
    expect(subtitles, hasLength(9));
    expect(subtitles.every((subtitle) => subtitle.maxLines == 1), isTrue);

    await disposeApp(tester);
  });
}

class _FakeChecker extends UpdateChecker {
  _FakeChecker() : super(fetch: (_, _) async => throw StateError('no network'));

  @override
  Future<UpdateCheckResult> check() async =>
      const UpdateCheckResult(info: null, failed: false);
}
