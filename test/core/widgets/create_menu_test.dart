import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:orbit/core/widgets/create_menu.dart';

import '../../helpers/orbit_test_harness.dart';

/// CreateMenu: the "Create new" FAB that opens into the speed dial — a
/// blurred scrim, an icon-only column above the FAB and a row to its left.
void main() {
  setUp(useOrbitReducedMotion);

  late List<String> tapped;
  late int opened;

  setUp(() {
    tapped = <String>[];
    opened = 0;
  });

  CreateMenuItem item(String label, IconData icon) =>
      CreateMenuItem(icon: icon, label: label, onTap: () => tapped.add(label));

  List<CreateMenuItem> rowItems() => [
    item('Fuel', LucideIcons.utensils),
    item('Weight', LucideIcons.scale),
    item('Expense', LucideIcons.wallet),
  ];

  List<CreateMenuItem> columnItems() => [
    item('Plan entry', LucideIcons.calendarPlus),
    item('To-do', LucideIcons.listChecks),
    item('Habit', LucideIcons.repeat),
  ];

  /// A 400x800 phone with the dial where a tab puts its FAB, a button behind
  /// it (to prove the scrim swallows taps) and a Scaffold for snackbars.
  Future<void> pumpHost(
    WidgetTester tester, {
    bool animationsEnabled = false,
    int menuLabelOpens = 0,
    Size size = const Size(400, 800),
    bool hapticsEnabled = true,
    bool compact = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      orbitTestFrame(
        animationsEnabled: animationsEnabled,
        child: Builder(
          builder: (context) => Scaffold(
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
                // Bottom-left: under the fill overlay, clear of the dial.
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
                    label: 'Create new',
                    bottom: 86,
                    compact: compact,
                    menuLabelOpens: menuLabelOpens,
                    onOpened: () => opened++,
                    hapticsEnabled: hapticsEnabled,
                    rowItems: rowItems(),
                    columnItems: columnItems(),
                  ),
                ),
              ],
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

  /// Finds a dial button by its semantic label (icon-only, so the label is
  /// the accessibility name whether or not the floating chip is showing).
  Finder dialButton(String label) => find.byWidgetPredicate(
    (w) =>
        w is Semantics &&
        w.properties.button == true &&
        w.properties.label == label,
  );

  testWidgets('closed it is a 58px FAB with the Create new label', (
    tester,
  ) async {
    await pumpHost(tester);

    expect(find.byKey(const Key('create-menu-open')), findsOneWidget);
    expect(find.byType(CreateMenu), findsOneWidget);
    // Icon only: the label is the accessibility name, not a Text.
    expect(find.text('Create new'), findsNothing);
    expect(find.text('Fuel'), findsNothing);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('the closed FAB keeps the Create new label for a11y', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpHost(tester);

    expect(find.bySemanticsLabel('Create new'), findsOneWidget);
    expect(tester, meetsGuideline(androidTapTargetGuideline));

    handle.dispose();
  });

  testWidgets('closed menu lets taps through to content beneath it', (
    tester,
  ) async {
    await pumpHost(tester);

    // Both buttons sit under the fill overlay; only the FAB may be
    // hit-testable while the dial is closed.
    await tester.tap(find.text('behind'));
    await tester.tap(find.text('low'));
    await tester.pumpAndSettle();

    expect(tapped, ['behind', 'behind-low']);
    expect(opened, 0);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('opens into the labelled speed dial', (tester) async {
    await pumpHost(tester);
    await open(tester);

    // First opens show the floating labels.
    for (final label in [
      'Fuel',
      'Weight',
      'Expense',
      'Plan entry',
      'To-do',
      'Habit',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    // The FAB stays in place.
    expect(find.byKey(const Key('create-menu-open')), findsOneWidget);
    expect(opened, 1);
    expect(tapped, isEmpty);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('column sits above the FAB, row to its left', (tester) async {
    await pumpHost(tester);
    await open(tester);

    final fab = tester.getRect(find.byKey(const Key('create-menu-open')));
    // Row: Fuel left of Weight left of Expense, all left of the FAB.
    final fuel = tester.getRect(dialButton('Fuel'));
    final weight = tester.getRect(dialButton('Weight'));
    final expense = tester.getRect(dialButton('Expense'));
    expect(fuel.right <= weight.left, isTrue);
    expect(weight.right <= expense.left, isTrue);
    expect(expense.right <= fab.left, isTrue);
    expect(fuel.center.dy, closeTo(fab.center.dy, 1));

    // Column: Plan entry top, Habit bottom, all above the FAB.
    final plan = tester.getRect(dialButton('Plan entry'));
    final todo = tester.getRect(dialButton('To-do'));
    final habit = tester.getRect(dialButton('Habit'));
    expect(plan.bottom <= todo.top, isTrue);
    expect(todo.bottom <= habit.top, isTrue);
    expect(habit.bottom <= fab.top - CreateMenu.dialGap, isTrue);
    expect(plan.center.dx, closeTo(fab.center.dx, 1));
  });

  testWidgets('dial buttons are 52px squares', (tester) async {
    await pumpHost(tester);
    await open(tester);

    final size = tester.getSize(dialButton('Fuel'));
    expect(size.width, CreateMenu.dialSize);
    expect(size.height, CreateMenu.dialSize);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('tapping the FAB again closes the dial', (tester) async {
    await pumpHost(tester);
    await open(tester);

    await tester.tap(find.byKey(const Key('create-menu-open')));
    await tester.pumpAndSettle();

    expect(find.text('Fuel'), findsNothing);
    expect(opened, 1);
    expect(tapped, isEmpty);
  });

  testWidgets('tapping the scrim closes the dial without tapping behind', (
    tester,
  ) async {
    await pumpHost(tester);
    await open(tester);

    // Top-left corner: scrim, well away from the dial and the FAB.
    await tester.tapAt(const Offset(6, 6));
    await tester.pumpAndSettle();

    expect(find.text('Fuel'), findsNothing);
    expect(tapped, isEmpty);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('system Back closes the dial before the screen', (tester) async {
    await pumpHost(tester);
    await open(tester);
    expect(find.text('Fuel'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('Fuel'), findsNothing);
    expect(find.byKey(const Key('create-menu-open')), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('a dial button closes the menu and calls onTap exactly once', (
    tester,
  ) async {
    useOrbitMotion(true);
    await pumpHost(tester, animationsEnabled: true);
    await open(tester);

    await tester.tap(dialButton('Expense'));
    await tester.pumpAndSettle();

    expect(tapped, ['Expense']);
    expect(find.text('Expense'), findsNothing);
    expect(find.byKey(const Key('create-menu-open')), findsOneWidget);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('labels hide once the open budget is spent', (tester) async {
    await pumpHost(tester, menuLabelOpens: CreateMenu.labelledOpens);
    await open(tester);

    // Buttons are still there (semantics + icons) but no floating labels.
    expect(dialButton('Fuel'), findsOneWidget);
    expect(find.text('Fuel'), findsNothing);
    expect(find.text('Plan entry'), findsNothing);
    expect(opened, 1);
  });

  testWidgets('long-pressing the FAB reveals the labels', (tester) async {
    await pumpHost(tester, menuLabelOpens: CreateMenu.labelledOpens);

    await tester.longPress(find.byKey(const Key('create-menu-open')));
    await tester.pumpAndSettle();

    expect(find.text('Fuel'), findsOneWidget);
    expect(find.text('Habit'), findsOneWidget);
    expect(opened, 1);

    // Long-press while open keeps them on.
    await tester.longPress(find.byKey(const Key('create-menu-open')));
    await tester.pumpAndSettle();
    expect(find.text('Weight'), findsOneWidget);
  });

  testWidgets('with animations disabled the dial flips in one frame', (
    tester,
  ) async {
    await pumpHost(tester);
    await tester.tap(find.byKey(const Key('create-menu-open')));
    await tester.pump();

    expect(find.text('Fuel'), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);

    await tester.tap(dialButton('Fuel'));
    await tester.pump();

    expect(tapped, ['Fuel']);
    expect(find.text('Fuel'), findsNothing);
    expect(tester.hasRunningAnimations, isFalse);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('hapticsEnabled false silences the open tick', (tester) async {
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

    await pumpHost(tester, hapticsEnabled: false);
    await open(tester);

    expect(
      calls.where((c) => c.method == 'HapticFeedback.vibrate'),
      isEmpty,
    );
    expect(opened, 1);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('no overflow at 320 px width', (tester) async {
    await pumpHost(tester, size: const Size(320, 640));
    await open(tester);

    expect(dialButton('Plan entry'), findsOneWidget);
    expect(dialButton('Habit'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('compact dial: 56px buttons, no floating labels', (
    tester,
  ) async {
    await pumpHost(tester, compact: true);
    await open(tester);

    for (final label in ['Fuel', 'Weight', 'Expense']) {
      final size = tester.getSize(dialButton(label));
      expect(size.width, CreateMenu.compactDialSize, reason: label);
      expect(size.height, CreateMenu.compactDialSize, reason: label);
    }
    expect(find.text('Fuel'), findsNothing);
    expect(find.text('Plan entry'), findsNothing);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('compact dial still runs its item and closes', (tester) async {
    await pumpHost(tester, compact: true);
    await open(tester);

    await tester.tap(dialButton('Expense'));
    await tester.pumpAndSettle();

    expect(tapped, ['Expense']);
    expect(dialButton('Expense'), findsNothing);
  });

  testWidgets('compact dial never shows labels on long-press', (
    tester,
  ) async {
    await pumpHost(tester, compact: true);

    await tester.longPress(find.byKey(const Key('create-menu-open')));
    await tester.pumpAndSettle();

    expect(dialButton('Habit'), findsOneWidget);
    expect(find.text('Habit'), findsNothing);
  });
}
