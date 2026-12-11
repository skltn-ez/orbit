import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:orbit/core/widgets/add_fab.dart';
import 'package:orbit/core/widgets/create_menu.dart';

import '../../helpers/orbit_test_harness.dart';

/// CreateMenu: the "Create new" pill that morphs into a 3-column menu.
void main() {
  setUp(useOrbitReducedMotion);

  late List<String> tapped;

  setUp(() => tapped = <String>[]);

  List<CreateMenuItem> items() => [
    CreateMenuItem(
      icon: LucideIcons.utensils,
      label: 'Food',
      color: const Color(0xFFFDE68A),
      onTap: () => tapped.add('Food'),
    ),
    CreateMenuItem(
      icon: LucideIcons.scale,
      label: 'Weight',
      color: const Color(0xFFFDE68A),
      onTap: () => tapped.add('Weight'),
    ),
    CreateMenuItem(
      icon: LucideIcons.wallet,
      label: 'Expense',
      color: const Color(0xFF86EFAC),
      onTap: () => tapped.add('Expense'),
    ),
    CreateMenuItem(
      icon: LucideIcons.calendarPlus,
      label: 'Plan entry',
      color: const Color(0xFF93C5FD),
      onTap: () => tapped.add('Plan entry'),
    ),
    CreateMenuItem(
      icon: LucideIcons.repeat,
      label: 'New habit',
      color: const Color(0xFFC4B5FD),
      onTap: () => tapped.add('New habit'),
    ),
  ];

  /// A 400x800 phone with the menu where a tab puts its FAB, a button behind
  /// it (to prove the scrim swallows taps) and a Scaffold for snackbars.
  Future<void> pumpHost(
    WidgetTester tester, {
    bool animationsEnabled = false,
    Size size = const Size(400, 800),
    TextScaler? textScaler,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      orbitTestFrame(
        animationsEnabled: animationsEnabled,
        child: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: textScaler),
            child: Scaffold(
              body: Stack(
                children: [
                  Positioned.fill(
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: TextButton(
                        onPressed: () => tapped.add('behind'),
                        child: const Text('behind'),
                      ),
                    ),
                  ),
                  // Bottom-left: under the fill overlay, clear of the pill.
                  Positioned(
                    left: 0,
                    bottom: 0,
                    child: TextButton(
                      onPressed: () => tapped.add('behind-low'),
                      child: const Text('low'),
                    ),
                  ),
                  Positioned.fill(
                    child: CreateMenu(
                      color: const Color(0xFFC4B5FD),
                      label: 'Create new',
                      bottom: 86,
                      items: items(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('create-menu-open')));
    await tester.pumpAndSettle();
  }

  /// Width of the morphing container (the only Container that clips).
  double menuWidth(WidgetTester tester) => tester
      .getSize(
        find.byWidgetPredicate(
          (w) => w is Container && w.clipBehavior == Clip.antiAlias,
        ),
      )
      .width;

  testWidgets('shows a Create new pill and opens into the item panel', (
    tester,
  ) async {
    await pumpHost(tester);
    // Closed: icon only, the label is the accessibility name.
    expect(find.byKey(const Key('create-menu-open')), findsOneWidget);
    expect(find.text('Create new'), findsNothing);
    expect(find.text('Food'), findsNothing);

    await open(tester);

    expect(find.text('Food'), findsOneWidget);
    expect(find.text('Weight'), findsOneWidget);
    expect(find.text('Expense'), findsOneWidget);
    expect(find.text('Plan entry'), findsOneWidget);
    expect(find.text('New habit'), findsOneWidget);
    // The header keeps the label and gets a close button.
    expect(find.text('Create new'), findsOneWidget);
    expect(find.byIcon(LucideIcons.x), findsOneWidget);
    expect(tapped, isEmpty);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('the closed button keeps the Create new label for a11y', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpHost(tester);

    // Icon-only, so this label is the only name screen readers get.
    expect(find.bySemanticsLabel('Create new'), findsOneWidget);
    expect(tester, meetsGuideline(androidTapTargetGuideline));

    handle.dispose();
  });

  testWidgets('closed menu lets taps through to content beneath it', (
    tester,
  ) async {
    await pumpHost(tester);

    // Both buttons sit under the Positioned.fill overlay; only the pill
    // itself may be hit-testable while the menu is closed.
    await tester.tap(find.text('behind'));
    await tester.tap(find.text('low'));
    await tester.pumpAndSettle();

    expect(tapped, ['behind', 'behind-low']);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('the close button closes the panel', (tester) async {
    await pumpHost(tester);
    await open(tester);

    await tester.tap(find.byIcon(LucideIcons.x));
    await tester.pumpAndSettle();

    expect(find.text('Food'), findsNothing);
    expect(find.byKey(const Key('create-menu-open')), findsOneWidget);
    expect(tapped, isEmpty);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('tapping the scrim closes the panel without tapping behind', (
    tester,
  ) async {
    await pumpHost(tester);
    await open(tester);

    // Top-left corner: scrim, well away from the panel and the pill.
    await tester.tapAt(const Offset(6, 6));
    await tester.pumpAndSettle();

    expect(find.text('Food'), findsNothing);
    expect(tapped, isEmpty);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('system Back closes the panel before the screen', (
    tester,
  ) async {
    await pumpHost(tester);
    await open(tester);
    expect(find.text('Food'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('Food'), findsNothing);
    expect(find.byKey(const Key('create-menu-open')), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('a tile closes the menu and then calls onTap exactly once', (
    tester,
  ) async {
    useOrbitMotion(true);
    await pumpHost(tester, animationsEnabled: true);
    await open(tester);

    await tester.tap(find.text('Expense'));
    await tester.pumpAndSettle();

    expect(tapped, ['Expense']);
    expect(find.text('Expense'), findsNothing);
    expect(find.byKey(const Key('create-menu-open')), findsOneWidget);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('with animations disabled the panel flips in one frame', (
    tester,
  ) async {
    await pumpHost(tester);
    await tester.tap(find.byKey(const Key('create-menu-open')));
    await tester.pump();

    expect(find.text('Food'), findsOneWidget);
    expect(menuWidth(tester), closeTo(360, 0.5));
    expect(tester.hasRunningAnimations, isFalse);

    await tester.tap(find.text('Food'));
    await tester.pump();

    expect(tapped, ['Food']);
    expect(find.text('Food'), findsNothing);
    expect(tester.hasRunningAnimations, isFalse);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('morphs over 250 ms from pill width to panel width', (
    tester,
  ) async {
    useOrbitMotion(true);
    await pumpHost(tester, animationsEnabled: true);
    await tester.tap(find.byKey(const Key('create-menu-open')));
    await tester.pump();

    expect(menuWidth(tester), closeTo(AddFab.size, 0.5));
    await tester.pump(const Duration(milliseconds: 100));
    final midway = menuWidth(tester);
    expect(midway, greaterThan(AddFab.size));
    expect(midway, lessThan(360));

    await tester.pump(const Duration(milliseconds: 200));
    expect(menuWidth(tester), closeTo(360, 0.5));
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('no overflow at 320 px width with a 1.3 text scale', (
    tester,
  ) async {
    await pumpHost(
      tester,
      size: const Size(320, 640),
      textScaler: const TextScaler.linear(1.3),
    );
    await open(tester);

    expect(find.text('Plan entry'), findsOneWidget);
    expect(find.text('New habit'), findsOneWidget);
    expect(tester.takeException(), isNull);
    // Panel = screen width - 2 * space-5.
    expect(menuWidth(tester), closeTo(280, 0.5));
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });
}
