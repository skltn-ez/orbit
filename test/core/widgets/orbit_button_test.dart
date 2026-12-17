import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:orbit/core/prefs/prefs_providers.dart';
import 'package:orbit/core/theme/orbit_sizes.dart';
import 'package:orbit/core/theme/orbit_theme.dart';
import 'package:orbit/core/widgets/orbit_button.dart';

import '../../helpers/orbit_test_harness.dart';

Widget _wrap(Widget child, {bool hapticsEnabled = true}) => ProviderScope(
  overrides: [
    prefsProvider.overrideWith(
      (ref) => Stream.value(PrefsState(haptics: hapticsEnabled)),
    ),
  ],
  child: orbitTestFrame(child: Scaffold(body: Center(child: child))),
);

/// The Material inside [OrbitButton] carrying the fill colour.
Material _buttonMaterial(WidgetTester tester) => tester.widget<Material>(
  find.descendant(
    of: find.byType(OrbitButton),
    matching: find.byType(Material),
  ),
);

void main() {
  setUp(useOrbitReducedMotion);

  testWidgets('primary is an accent fill with onAccent text', (tester) async {
    await tester.pumpWidget(
      _wrap(const OrbitButton(label: 'Save', onPressed: _noop)),
    );
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(OrbitButton));
    final colors = context.orbitColors;
    expect(_buttonMaterial(tester).color, colors.accent);
    expect(
      tester.widget<Text>(find.text('Save')).style?.color,
      colors.onAccent,
    );
  });

  testWidgets('secondary is a surface2 fill with ink text', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const OrbitButton(
          label: 'Cancel',
          variant: OrbitButtonVariant.secondary,
          onPressed: _noop,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(OrbitButton));
    final colors = context.orbitColors;
    expect(_buttonMaterial(tester).color, colors.surface2);
    expect(
      tester.widget<Text>(find.text('Cancel')).style?.color,
      colors.ink,
    );
  });

  testWidgets('text has no fill and destructive is coral text', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            OrbitButton(label: 'Maybe', variant: OrbitButtonVariant.text, onPressed: _noop),
            OrbitButton(label: 'Delete', variant: OrbitButtonVariant.destructive, onPressed: _noop),
            OrbitButton(label: 'Remove', variant: OrbitButtonVariant.destructive, filled: true, onPressed: _noop),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(OrbitButton).first);
    final colors = context.orbitColors;
    final materials = tester
        .widgetList<Material>(
          find.descendant(
            of: find.byType(OrbitButton),
            matching: find.byType(Material),
          ),
        )
        .toList();
    expect(materials[0].color, isNull);
    expect(materials[1].color, isNull);
    expect(materials[2].color, colors.alert);
    expect(
      tester.widget<Text>(find.text('Delete')).style?.color,
      colors.alert,
    );
    expect(
      tester.widget<Text>(find.text('Remove')).style?.color,
      colors.onAccent,
    );
  });

  testWidgets('compact is 36 tall, regular 48; expand fills width', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      orbitTestFrame(
        child: ProviderScope(
          overrides: [
            prefsProvider.overrideWith(
              (ref) => Stream.value(const PrefsState()),
            ),
          ],
          child: const Scaffold(
            body: Column(
              children: [
                OrbitButton(label: 'Big', onPressed: _noop),
                OrbitButton(
                  label: 'Small',
                  size: OrbitButtonSize.compact,
                  onPressed: _noop,
                ),
                OrbitButton(label: 'Wide', expand: true, onPressed: _noop),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      tester.getSize(find.widgetWithText(OrbitButton, 'Big')).height,
      OrbitSizes.controlHeight,
    );
    expect(
      tester.getSize(find.widgetWithText(OrbitButton, 'Small')).height,
      OrbitSizes.segmentHeight,
    );
    final wide = tester.getSize(find.widgetWithText(OrbitButton, 'Wide'));
    expect(wide.width, 400);
  });

  testWidgets('disabled blocks taps and shows the disabled look', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      _wrap(OrbitButton(label: 'Save', onPressed: () => taps++)),
    );
    await tester.tap(find.byType(OrbitButton));
    await tester.pump();
    expect(taps, 1);

    await tester.pumpWidget(_wrap(const OrbitButton(label: 'Save')));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(OrbitButton), warnIfMissed: false);
    await tester.pump();
    expect(taps, 1);

    final context = tester.element(find.byType(OrbitButton));
    expect(_buttonMaterial(tester).color, context.orbitColors.disabled);
  });

  testWidgets('optional leading icon renders', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const OrbitButton(
          label: 'Edit',
          icon: LucideIcons.pencil,
          variant: OrbitButtonVariant.secondary,
          onPressed: _noop,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(LucideIcons.pencil), findsOneWidget);
  });

  testWidgets('haptic fires only when requested', (tester) async {
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          calls.add(call);
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );

    var taps = 0;
    await tester.pumpWidget(
      _wrap(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            OrbitButton(label: 'Quiet', onPressed: () => taps++),
            OrbitButton(
              label: 'Buzz',
              haptic: true,
              onPressed: () => taps++,
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Quiet'));
    await tester.pumpAndSettle();
    expect(taps, 1);
    // InkWell's own tap sound is not a haptic — only vibrate counts.
    expect(
      calls.where((call) => call.method == 'HapticFeedback.vibrate'),
      isEmpty,
    );

    await tester.tap(find.text('Buzz'));
    await tester.pumpAndSettle();
    expect(taps, 2);
    expect(
      calls.where((call) => call.method == 'HapticFeedback.vibrate'),
      hasLength(1),
    );
  });
}

void _noop() {}
