import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:orbit/core/widgets/orbit_header_button.dart';

import '../../helpers/orbit_test_harness.dart';

/// OrbitHeaderButton: the 48dp round surface button used by the sticky
/// Today header.
void main() {
  setUp(useOrbitReducedMotion);

  Future<void> pumpButton(WidgetTester tester, {VoidCallback? onTap}) async {
    await tester.pumpWidget(
      orbitTestFrame(
        child: Scaffold(
          body: Center(
            child: OrbitHeaderButton(
              icon: LucideIcons.settings,
              label: 'Settings',
              onTap: onTap ?? () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('is a 48dp round surface button', (tester) async {
    await pumpButton(tester);

    expect(
      tester.getSize(find.byType(OrbitHeaderButton)),
      const Size(OrbitHeaderButton.size, OrbitHeaderButton.size),
    );
    expect(OrbitHeaderButton.size, 48);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('exposes its label to semantics and fires onTap', (tester) async {
    final handle = tester.ensureSemantics();
    var taps = 0;
    await pumpButton(tester, onTap: () => taps++);

    expect(find.bySemanticsLabel('Settings'), findsOneWidget);

    await tester.tap(find.byType(OrbitHeaderButton));
    await tester.pumpAndSettle();
    expect(taps, 1);

    handle.dispose();
  });
}
