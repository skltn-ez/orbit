import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:orbit/app/orbit_app.dart';
import 'package:orbit/app/router.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/theme/orbit_colors.dart';
import 'package:orbit/core/theme/orbit_palette.dart';
import 'package:orbit/core/theme/orbit_radius.dart';
import 'package:orbit/core/widgets/orbit_button.dart';
import 'package:orbit/core/theme/orbit_theme.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/features/appearance/providers/appearance_providers.dart';

import '../../helpers/orbit_test_harness.dart';

/// Settings → Appearance (docs/phase9/SPEC.md).
void main() {
  setUp(useOrbitReducedMotion);

  final fixedInstant = DateTime.utc(2026, 3, 11, 2, 15);

  late AppDatabase db;
  late GoRouter router;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
  });

  Future<void> pumpAppearance(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    router = buildOrbitRouter();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => fixedInstant),
          nowTickProvider.overrideWith((ref) => Stream.value(fixedInstant)),
        ],
        child: OrbitApp(router: router),
      ),
    );
    await tester.pumpAndSettle();
    router.push('/settings/appearance');
    await tester.pumpAndSettle();
  }

  Future<void> disposeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    await tester.pump(Duration.zero);
    await tester.runAsync(() => db.close());
  }

  Finder themeCards() => find.byWidgetPredicate(
    (widget) =>
        widget.key is ValueKey<String> &&
        (widget.key! as ValueKey<String>).value.startsWith('theme-card-'),
  );

  testWidgets('shows seven presets and the Custom card, Mono first', (
    tester,
  ) async {
    await pumpAppearance(tester);

    expect(find.text('Appearance'), findsWidgets);
    expect(find.text('THEME'), findsOneWidget);
    expect(themeCards(), findsNWidgets(8));
    for (final id in [
      'mono',
      'mono-oled',
      'blocks',
      'catppuccin',
      'tokyo-night',
      'nord',
      'gruvbox',
      'custom',
    ]) {
      expect(find.byKey(Key('theme-card-$id')), findsOneWidget);
    }
    expect(find.text('Mono'), findsOneWidget);
    expect(find.text('Nord'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('tapping Mono OLED gives a true black ground', (tester) async {
    await pumpAppearance(tester);

    await tester.tap(find.byKey(const Key('theme-card-mono-oled')));
    await tester.pumpAndSettle();

    expect(
      tester.widget<Scaffold>(find.byType(Scaffold).last).backgroundColor,
      const Color(0xFF000000),
    );

    await disposeApp(tester);
  });

  testWidgets('tapping Nord changes the app ground colour', (tester) async {
    await pumpAppearance(tester);
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold).last).backgroundColor,
      OrbitPalette.mono.ground,
    );

    await tester.tap(find.byKey(const Key('theme-card-nord')));
    await tester.pumpAndSettle();

    expect(
      tester.widget<Scaffold>(find.byType(Scaffold).last).backgroundColor,
      OrbitPalette.nord.ground,
    );

    // The choice is stored, so it survives a rebuild.
    final row = await db.select(db.appSettings).get();
    expect(row.where((r) => r.key == 'theme.preset').single.value, 'nord');

    await disposeApp(tester);
  });

  testWidgets('custom Save is disabled when a pick fails contrast', (
    tester,
  ) async {
    await pumpAppearance(tester);

    await tester.tap(find.byKey(const Key('theme-card-custom')));
    await tester.pumpAndSettle();
    expect(find.text('Your colours'), findsOneWidget);

    // Background -> a near-white pick makes ink unreadable.
    await tester.tap(find.byKey(const Key('custom-row-ground')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('hex-field')), '#F5F5F5');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('picker-apply')));
    await tester.pumpAndSettle();

    expect(
      find.text('Text on background would be hard to read'),
      findsOneWidget,
    );
    final save = tester.widget<OrbitButton>(
      find.byKey(const Key('custom-save')),
    );
    expect(save.onPressed, isNull);

    await disposeApp(tester);
  });

  testWidgets('the hex field rejects a bad value', (tester) async {
    await pumpAppearance(tester);

    await tester.tap(find.byKey(const Key('theme-card-custom')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('custom-row-habit')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('hex-field')), 'not-a-hex');
    await tester.pumpAndSettle();
    expect(find.text('Use six hex digits, like #C4B5FD'), findsOneWidget);
    final apply = tester.widget<OrbitButton>(
      find.byKey(const Key('picker-apply')),
    );
    expect(apply.onPressed, isNull);

    await tester.enterText(find.byKey(const Key('hex-field')), '#C4B5FD');
    await tester.pumpAndSettle();
    expect(find.text('Use six hex digits, like #C4B5FD'), findsNothing);
    expect(
      tester
          .widget<OrbitButton>(find.byKey(const Key('picker-apply')))
          .onPressed,
      isNotNull,
    );

    await disposeApp(tester);
  });

  testWidgets('Reset restores the preset copy and re-enables Save', (
    tester,
  ) async {
    await pumpAppearance(tester);

    await tester.tap(find.byKey(const Key('theme-card-custom')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('custom-row-ground')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('hex-field')), '#F5F5F5');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('picker-apply')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<OrbitButton>(find.byKey(const Key('custom-save')))
          .onPressed,
      isNull,
    );

    await tester.tap(find.byKey(const Key('custom-reset')));
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<OrbitButton>(find.byKey(const Key('custom-save')))
          .onPressed,
      isNotNull,
    );
    expect(find.text('Text on background would be hard to read'), findsNothing);

    // Save the reset palette: it lands in settings and closes the sheet.
    await tester.tap(find.byKey(const Key('custom-save')));
    await tester.pumpAndSettle();
    final custom = (await db.select(db.appSettings).get())
        .where((r) => r.key == 'theme.custom')
        .single;
    expect(
      OrbitPalette.fromJson(custom.value)?.ground,
      OrbitPalette.mono.ground,
    );

    await disposeApp(tester);
  });

  testWidgets('fits 320dp at 1.3x text, screen and sheets', (tester) async {
    tester.view.physicalSize = const Size(320, 1400);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    router = buildOrbitRouter();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => fixedInstant),
          nowTickProvider.overrideWith((ref) => Stream.value(fixedInstant)),
        ],
        child: OrbitApp(router: router),
      ),
    );
    await tester.pumpAndSettle();
    router.push('/settings/appearance');
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(
      tester.widget<Text>(find.text('Appearance').first).style?.fontSize,
      26,
    );
    expect(themeCards(), findsNWidgets(8));

    // Custom sheet.
    await tester.tap(find.byKey(const Key('theme-card-custom')));
    await tester.pumpAndSettle();
    expect(find.text('Your colours'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Colour picker sheet.
    await tester.tap(find.byKey(const Key('custom-row-habit')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('hex-field')), findsOneWidget);
    expect(tester.takeException(), isNull);

    await disposeApp(tester);
  });

  testWidgets('each done-colour swatch writes theme.doneColour', (
    tester,
  ) async {
    await pumpAppearance(tester);

    // Absent key: the theme's own default (Mono = white).
    var colors = Theme.of(
      tester.element(find.byType(Scaffold).last),
    ).extension<OrbitColors>()!;
    expect(colors.done, orbitDoneColours['white']);

    for (final key in ['mint', 'amber', 'sky', 'white']) {
      await tester.tap(find.byKey(Key('done-colour-$key')));
      await tester.pumpAndSettle();

      final row = (await db.select(db.appSettings).get())
          .where((r) => r.key == themeDoneColourKey)
          .single;
      expect(row.value, key);
      colors = Theme.of(
        tester.element(find.byType(Scaffold).last),
      ).extension<OrbitColors>()!;
      expect(colors.done, orbitDoneColours[key]);
      expect(colors.donePartial.a, closeTo(0.45, 0.01));
    }

    await disposeApp(tester);
  });

  Color previewBlockColor(WidgetTester tester) {
    final box = tester.widget<Container>(
      find.byKey(const Key('preview-block')),
    );
    return (box.decoration! as ShapeDecoration).color!;
  }

  Color previewTickColor(WidgetTester tester) {
    final box = tester.widget<Container>(find.byKey(const Key('preview-tick')));
    return (box.decoration! as BoxDecoration).color!;
  }

  double previewBlockRadius(WidgetTester tester) {
    final box = tester.widget<Container>(
      find.byKey(const Key('preview-block')),
    );
    final shape = (box.decoration! as ShapeDecoration).shape;
    return (shape as RoundedSuperellipseBorder).borderRadius
        .resolve(TextDirection.ltr)
        .topLeft
        .x;
  }

  testWidgets('the preview follows theme, done colour and corners picks', (
    tester,
  ) async {
    await pumpAppearance(tester);
    expect(find.text('Preview'), findsOneWidget);
    expect(find.text('Morning Run'), findsOneWidget);
    expect(previewBlockColor(tester), OrbitPalette.mono.surface2);
    expect(previewTickColor(tester), orbitDoneColours['white']);

    await tester.tap(find.byKey(const Key('theme-card-nord')));
    await tester.pumpAndSettle();
    expect(previewBlockColor(tester), OrbitPalette.nord.surface2);
    expect(previewTickColor(tester), OrbitPalette.nord.done);

    await tester.tap(find.byKey(const Key('done-colour-mint')));
    await tester.pumpAndSettle();
    expect(previewTickColor(tester), orbitDoneColours['mint']);

    expect(previewBlockRadius(tester), OrbitRadius.standard.card);
    await tester.tap(find.text('Soft'));
    await tester.pumpAndSettle();
    expect(previewBlockRadius(tester), OrbitRadius.soft.card);

    await tester.tap(find.text('Tight'));
    await tester.pumpAndSettle();
    expect(previewBlockRadius(tester), OrbitRadius.standard.card);

    await disposeApp(tester);
  });

  testWidgets('theme rows: Mono first, then presets, then Custom', (
    tester,
  ) async {
    await pumpAppearance(tester);

    const order = [
      'mono',
      'mono-oled',
      'blocks',
      'catppuccin',
      'tokyo-night',
      'nord',
      'gruvbox',
      'custom',
    ];
    final tops = [
      for (final id in order)
        tester.getTopLeft(find.byKey(Key('theme-card-$id'))).dy,
    ];
    for (var i = 1; i < tops.length; i++) {
      expect(tops[i], greaterThan(tops[i - 1]));
    }
    expect(find.text('Catppuccin Mocha'), findsOneWidget);
    expect(find.text('Soft pastels'), findsOneWidget);
    expect(find.text('THEME'), findsOneWidget);
    expect(find.text('DONE COLOUR'), findsOneWidget);
    expect(find.text('CORNERS'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('Appearance chevrons align and subtitles stay one line', (
    tester,
  ) async {
    await pumpAppearance(tester);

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
    expect(subtitles, hasLength(8));
    expect(subtitles.every((subtitle) => subtitle.maxLines == 1), isTrue);

    await disposeApp(tester);
  });

  testWidgets('Corners Soft writes theme.corners and changes radii', (
    tester,
  ) async {
    await pumpAppearance(tester);

    var radius = Theme.of(
      tester.element(find.byType(Scaffold).last),
    ).extension<OrbitRadius>()!;
    expect(radius.card, OrbitRadius.standard.card);

    await tester.tap(find.text('Soft'));
    await tester.pumpAndSettle();

    final row = (await db.select(db.appSettings).get())
        .where((r) => r.key == themeCornersKey)
        .single;
    expect(row.value, 'soft');
    radius = Theme.of(
      tester.element(find.byType(Scaffold).last),
    ).extension<OrbitRadius>()!;
    expect(radius.card, OrbitRadius.soft.card);
    // The five legacy radii never change.
    expect(radius.radiusLg, OrbitRadius.standard.radiusLg);

    await tester.tap(find.text('Tight'));
    await tester.pumpAndSettle();
    radius = Theme.of(
      tester.element(find.byType(Scaffold).last),
    ).extension<OrbitRadius>()!;
    expect(radius.card, OrbitRadius.standard.card);

    await disposeApp(tester);
  });
}
