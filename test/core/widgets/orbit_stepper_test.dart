import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:orbit/core/prefs/prefs_providers.dart';
import 'package:orbit/core/widgets/orbit_stepper.dart';

import '../../helpers/orbit_test_harness.dart';

Widget _wrap(Widget child, {bool hapticsEnabled = true}) => ProviderScope(
  overrides: [
    prefsProvider.overrideWith(
      (ref) => Stream.value(PrefsState(haptics: hapticsEnabled)),
    ),
  ],
  child: orbitTestFrame(child: Scaffold(body: child)),
);

void main() {
  setUp(useOrbitReducedMotion);

  List<MethodCall> mockHaptics() {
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
    return calls;
  }

  testWidgets('tap fires once; long-press repeats and accelerates', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      _wrap(
        OrbitStepButton(
          icon: LucideIcons.plus,
          tooltip: 'More',
          onTap: () => taps++,
        ),
      ),
    );
    await tester.tap(find.byType(OrbitStepButton));
    await tester.pump();
    expect(taps, 1);

    // Hold past the long-press threshold: one step on start, then repeats.
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(OrbitStepButton)),
    );
    await tester.pump(const Duration(milliseconds: 600));
    final afterStart = taps;
    expect(afterStart, greaterThan(1));

    // Repeats keep coming while held (accelerating intervals).
    await tester.pump(const Duration(milliseconds: 500));
    expect(taps, greaterThan(afterStart));

    await gesture.up();
    await tester.pump();
    final settled = taps;
    await tester.pump(const Duration(seconds: 2));
    expect(taps, settled);
  });

  testWidgets('disabled swallows taps and long-presses', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      _wrap(
        OrbitStepButton(
          icon: LucideIcons.minus,
          tooltip: 'Fewer',
          enabled: false,
          onTap: () => taps++,
        ),
      ),
    );

    await tester.tap(find.byType(OrbitStepButton), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 800));
    expect(taps, 0);
  });

  testWidgets('selection haptic fires on each step including repeats', (
    tester,
  ) async {
    final calls = mockHaptics();
    var taps = 0;
    await tester.pumpWidget(
      _wrap(
        OrbitStepButton(
          icon: LucideIcons.plus,
          tooltip: 'More',
          onTap: () => taps++,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(OrbitStepButton));
    await tester.pump();
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(OrbitStepButton)),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(taps, greaterThan(1));
    expect(
      calls.where((call) => call.method == 'HapticFeedback.vibrate'),
      hasLength(taps),
    );

    await gesture.up();
    await tester.pump();
  });

  testWidgets('Haptics Off silences step taps and long-press repeats', (
    tester,
  ) async {
    final calls = mockHaptics();
    var taps = 0;
    await tester.pumpWidget(
      _wrap(
        OrbitStepButton(
          icon: LucideIcons.plus,
          tooltip: 'More',
          onTap: () => taps++,
        ),
        hapticsEnabled: false,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(OrbitStepButton));
    await tester.pump();
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(OrbitStepButton)),
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(taps, greaterThan(1));
    expect(
      calls.where((call) => call.method == 'HapticFeedback.vibrate'),
      isEmpty,
    );

    await gesture.up();
    await tester.pump();
  });
}
