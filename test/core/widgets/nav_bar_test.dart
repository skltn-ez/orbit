import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/theme/orbit_theme.dart';
import 'package:orbit/core/widgets/nav_bar.dart';

import '../../helpers/orbit_test_harness.dart';

Widget _wrap({
  required int index,
  required ValueChanged<int> onSelected,
  ValueChanged<int>? onPreviewChanged,
  ValueChanged<int?>? onPreviewEnded,
  ValueListenable<double>? collapse,
  bool hapticsEnabled = true,
}) {
  return MaterialApp(
    theme: buildOrbitTheme(),
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: 360,
          height: OrbitNavBar.height,
          child: OrbitNavBar(
            currentIndex: index,
            onSelected: onSelected,
            onPreviewChanged: onPreviewChanged,
            onPreviewEnded: onPreviewEnded,
            collapse: collapse,
            hapticsEnabled: hapticsEnabled,
          ),
        ),
      ),
    ),
  );
}

/// Global x position of the centre of nav slot [i] in a 360-wide bar.
Offset _slotCenter(Offset barTopLeft, int i) {
  const width = 360.0;
  const itemWidth = width / 5;
  return Offset(
    barTopLeft.dx + itemWidth * i + itemWidth / 2,
    barTopLeft.dy + OrbitNavBar.height / 2,
  );
}

/// The pill's on-screen rect (the ClipRSuperellipse wraps it exactly).
Rect _pillRect(WidgetTester tester) =>
    tester.getRect(find.byType(ClipRSuperellipse));

/// Centre of slot [i] inside the (possibly shrunk) pill.
Offset _pillSlotCenter(Rect pill, int i) {
  final itemWidth = pill.width / 5;
  return Offset(
    pill.left + itemWidth * i + itemWidth / 2,
    pill.top + OrbitNavBar.height / 2,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('renders the five tabs', (tester) async {
    await tester.pumpWidget(_wrap(index: 0, onSelected: (_) {}));
    for (final tab in OrbitTab.values) {
      expect(find.text(tab.label), findsOneWidget);
    }
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('tap selects a tab', (tester) async {
    int? selected;
    await tester.pumpWidget(_wrap(index: 0, onSelected: (i) => selected = i));

    await tester.tap(find.text('Fuel'));
    expect(selected, OrbitTab.fuel.index);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('drag right highlights slots in order 0->1->2->3', (
    tester,
  ) async {
    final previews = <int>[];
    int? ended;
    var endCalls = 0;
    await tester.pumpWidget(
      _wrap(
        index: 0,
        onSelected: (_) {},
        onPreviewChanged: previews.add,
        onPreviewEnded: (i) {
          ended = i;
          endCalls++;
        },
      ),
    );

    final topLeft = tester.getTopLeft(find.byType(OrbitNavBar));
    final gesture = await tester.startGesture(_slotCenter(topLeft, 0));
    for (final slot in [1, 2, 3]) {
      await gesture.moveTo(_slotCenter(topLeft, slot));
      await tester.pump();
    }
    await gesture.up();
    await tester.pumpAndSettle();

    // Absolute position under the finger: strictly increasing slots, no
    // inversion, ending on slot 3.
    expect(previews, [1, 2, 3]);
    expect(ended, 3);
    expect(endCalls, 1);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('drag left from slot 4 highlights decreasing slots', (
    tester,
  ) async {
    final previews = <int>[];
    await tester.pumpWidget(
      _wrap(index: 4, onSelected: (_) {}, onPreviewChanged: previews.add),
    );

    final topLeft = tester.getTopLeft(find.byType(OrbitNavBar));
    final gesture = await tester.startGesture(_slotCenter(topLeft, 4));
    await gesture.moveTo(_slotCenter(topLeft, 3));
    await tester.pump();
    await gesture.moveTo(_slotCenter(topLeft, 2));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(previews, [3, 2]);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('release on a slot reports it for commit', (tester) async {
    int? ended;
    await tester.pumpWidget(
      _wrap(index: 0, onSelected: (_) {}, onPreviewEnded: (i) => ended = i),
    );

    final topLeft = tester.getTopLeft(find.byType(OrbitNavBar));
    final gesture = await tester.startGesture(_slotCenter(topLeft, 0));
    await gesture.moveTo(_slotCenter(topLeft, 2));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(ended, 2);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('leaving the bar vertically cancels the preview', (tester) async {
    final ended = <int?>[];
    await tester.pumpWidget(
      _wrap(index: 0, onSelected: (_) {}, onPreviewEnded: ended.add),
    );

    final topLeft = tester.getTopLeft(find.byType(OrbitNavBar));
    final gesture = await tester.startGesture(_slotCenter(topLeft, 0));
    await gesture.moveTo(_slotCenter(topLeft, 2));
    await tester.pump();
    // More than one bar-height below the bar's bottom edge.
    await gesture.moveTo(
      Offset(topLeft.dx + 180, topLeft.dy + OrbitNavBar.height * 3),
    );
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(ended.last, isNull);
    expect(ended.whereType<int>(), isEmpty);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('one haptic tick per slot change', (tester) async {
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

    await tester.pumpWidget(_wrap(index: 0, onSelected: (_) {}));

    final topLeft = tester.getTopLeft(find.byType(OrbitNavBar));
    final gesture = await tester.startGesture(_slotCenter(topLeft, 0));
    await gesture.moveTo(_slotCenter(topLeft, 1));
    await tester.pump();
    await gesture.moveTo(_slotCenter(topLeft, 1)); // same slot: no tick
    await tester.pump();
    await gesture.moveTo(_slotCenter(topLeft, 3));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    final haptics = calls
        .where((c) => c.method == 'HapticFeedback.vibrate')
        .toList();
    expect(haptics.length, 2);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('hapticsEnabled false silences the drag tick', (tester) async {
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

    await tester.pumpWidget(
      _wrap(index: 0, onSelected: (_) {}, hapticsEnabled: false),
    );

    final topLeft = tester.getTopLeft(find.byType(OrbitNavBar));
    final gesture = await tester.startGesture(_slotCenter(topLeft, 0));
    await gesture.moveTo(_slotCenter(topLeft, 2));
    await tester.pump();
    await gesture.moveTo(_slotCenter(topLeft, 4));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(
      calls.where((c) => c.method == 'HapticFeedback.vibrate'),
      isEmpty,
    );
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  group('collapse', () {
    testWidgets('shrinks to a centred icon-only pill', (tester) async {
      final collapse = ValueNotifier<double>(0);
      addTearDown(collapse.dispose);
      await tester.pumpWidget(
        _wrap(index: 0, onSelected: (_) {}, collapse: collapse),
      );
      await tester.pumpAndSettle();

      expect(_pillRect(tester).width, 360);
      expect(find.text('Today'), findsOneWidget);

      collapse.value = 1;
      await tester.pumpAndSettle();

      final pill = _pillRect(tester);
      expect(pill.width, OrbitNavBar.collapsedWidth);
      // Centred inside the 360-wide slot (which is centred on screen).
      expect(
        pill.center.dx,
        closeTo(tester.getCenter(find.byType(OrbitNavBar)).dx, 0.5),
      );
      // Icon-only: labels are gone but semantics keep the tab names.
      expect(find.text('Today'), findsNothing);
      expect(find.text('Insights'), findsNothing);
      expect(find.byIcon(OrbitTab.today.icon), findsOneWidget);
      expect(tester, meetsGuideline(androidTapTargetGuideline));
    });

    testWidgets('animates the shrink over 250 ms', (tester) async {
      useOrbitMotion(true);
      final collapse = ValueNotifier<double>(0);
      addTearDown(collapse.dispose);
      await tester.pumpWidget(
        _wrap(index: 0, onSelected: (_) {}, collapse: collapse),
      );
      await tester.pumpAndSettle();

      collapse.value = 1;
      await tester.pump();
      final start = _pillRect(tester).width;
      await tester.pump(const Duration(milliseconds: 125));
      final mid = _pillRect(tester).width;
      await tester.pump(const Duration(milliseconds: 200));
      final end = _pillRect(tester).width;

      expect(start, closeTo(360, 1));
      expect(mid, lessThan(start));
      expect(mid, greaterThan(OrbitNavBar.collapsedWidth));
      expect(end, closeTo(OrbitNavBar.collapsedWidth, 1));
    });

    testWidgets('drag-to-preview still works while collapsed', (tester) async {
      final collapse = ValueNotifier<double>(1);
      addTearDown(collapse.dispose);
      final previews = <int>[];
      int? ended;
      await tester.pumpWidget(
        _wrap(
          index: 0,
          onSelected: (_) {},
          collapse: collapse,
          onPreviewChanged: previews.add,
          onPreviewEnded: (i) => ended = i,
        ),
      );
      await tester.pumpAndSettle();

      final pill = _pillRect(tester);
      final gesture = await tester.startGesture(_pillSlotCenter(pill, 0));
      await gesture.moveTo(_pillSlotCenter(pill, 1));
      await tester.pump();
      await gesture.moveTo(_pillSlotCenter(pill, 3));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      expect(previews, [1, 3]);
      expect(ended, 3);
      expect(tester, meetsGuideline(androidTapTargetGuideline));
    });

    testWidgets('collapsed slots keep 48dp targets', (tester) async {
      final collapse = ValueNotifier<double>(1);
      addTearDown(collapse.dispose);
      await tester.pumpWidget(
        _wrap(index: 0, onSelected: (_) {}, collapse: collapse),
      );
      await tester.pumpAndSettle();

      // 244 / 5 = 48.8 logical px per slot.
      expect(OrbitNavBar.collapsedWidth / 5, greaterThanOrEqualTo(48));
      expect(tester, meetsGuideline(androidTapTargetGuideline));
    });
  });
}
