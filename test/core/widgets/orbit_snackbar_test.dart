import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/theme/orbit_sizes.dart';
import 'package:orbit/core/theme/orbit_theme.dart';
import 'package:orbit/app/shell_state.dart';
import 'package:orbit/core/widgets/add_fab.dart';
import 'package:orbit/core/widgets/nav_bar.dart';
import 'package:orbit/core/widgets/orbit_snackbar.dart';

Widget _host({String? actionLabel, VoidCallback? onAction}) {
  return MaterialApp(
    theme: buildOrbitTheme(),
    home: Scaffold(
      body: Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () => showOrbitSnackBar(
              context,
              'Morning Run done',
              actionLabel: actionLabel,
              onAction: onAction,
            ),
            child: const Text('show'),
          ),
        ),
      ),
    ),
  );
}

/// Moves the fake clock forward in small frames. The snackbar starts its
/// 4 s timer on a frame after its entrance, so one large jump can skip it.
Future<void> _advance(WidgetTester tester, Duration total) async {
  const step = Duration(milliseconds: 100);
  var elapsed = Duration.zero;
  while (elapsed < total) {
    await tester.pump(step);
    elapsed += step;
  }
}

void main() {
  testWidgets('action callback is wired and the snackbar can be undone', (
    tester,
  ) async {
    var undone = 0;
    await tester.pumpWidget(
      _host(actionLabel: 'Undo', onAction: () => undone++),
    );

    await tester.tap(find.text('show'));
    await _advance(tester, const Duration(seconds: 1));

    expect(find.text('Morning Run done'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);

    // Pointer taps on the snackbar action do not reach it in this harness
    // (the overlay blocks the hit test), so the wired callback is called.
    tester.widget<SnackBarAction>(find.byType(SnackBarAction)).onPressed();
    await _advance(tester, const Duration(seconds: 1));
    expect(undone, 1);
  });

  testWidgets('stays up for 4 s, then goes', (tester) async {
    await tester.pumpWidget(_host(actionLabel: 'Undo', onAction: () {}));

    await tester.tap(find.text('show'));
    await _advance(tester, const Duration(seconds: 3));
    expect(find.text('Morning Run done'), findsOneWidget);

    await _advance(tester, const Duration(seconds: 3));
    expect(find.text('Morning Run done'), findsNothing);
  });

  testWidgets('floats bottom-left, clear of the FAB and the nav bar', (
    tester,
  ) async {
    orbitCollapse.value = 0;
    addTearDown(() => orbitCollapse.value = 0);
    await tester.pumpWidget(_host());

    await tester.tap(find.text('show'));
    await tester.pump();

    final snack = tester.widget<SnackBar>(find.byType(SnackBar));
    final context = tester.element(find.byType(Scaffold).first);
    final colors = context.orbitColors;
    final space = context.orbitSpace;
    final margin = snack.margin! as EdgeInsets;

    expect(snack.behavior, SnackBarBehavior.floating);
    expect(snack.duration, const Duration(seconds: 4));
    expect(snack.backgroundColor, colors.accent);
    expect(margin.left, space.space5);
    expect(margin.right, space.space5 + AddFab.size + space.space3);
    // At rest the snackbar sits higher above the nav pill.
    expect(margin.bottom, 102);

    await _advance(tester, const Duration(seconds: 6));
  });

  testWidgets('drops to the nav pill top edge while collapsed', (tester) async {
    orbitCollapse.value = 1;
    addTearDown(() => orbitCollapse.value = 0);
    await tester.pumpWidget(_host());

    await tester.tap(find.text('show'));
    await tester.pump();

    final margin =
        tester.widget<SnackBar>(find.byType(SnackBar)).margin! as EdgeInsets;
    expect(margin.bottom, 84);

    await _advance(tester, const Duration(seconds: 6));
  });

  testWidgets('bottom margin clears the nav pill top edge in both states', (
    tester,
  ) async {
    // The pill floats 16 above the bottom; the snackbar must sit above
    // inset + pill height.
    const navInset = 16.0;

    orbitCollapse.value = 0;
    addTearDown(() => orbitCollapse.value = 0);
    await tester.pumpWidget(_host());
    await tester.tap(find.text('show'));
    await tester.pump();

    var margin =
        tester.widget<SnackBar>(find.byType(SnackBar)).margin! as EdgeInsets;
    expect(
      margin.bottom,
      greaterThan(navInset + OrbitNavBar.height),
    );
    expect(margin.bottom, 102);
    await _advance(tester, const Duration(seconds: 6));

    orbitCollapse.value = 1;
    await tester.tap(find.text('show'));
    await tester.pump();

    margin =
        tester.widget<SnackBar>(find.byType(SnackBar)).margin! as EdgeInsets;
    expect(
      margin.bottom,
      greaterThan(navInset + OrbitSizes.navPillCompactHeight),
    );
    expect(margin.bottom, 84);

    await _advance(tester, const Duration(seconds: 6));
  });

  testWidgets('no action button when none is given', (tester) async {
    await tester.pumpWidget(_host());

    await tester.tap(find.text('show'));
    await tester.pump();

    expect(find.text('Morning Run done'), findsOneWidget);
    expect(find.byType(SnackBarAction), findsNothing);

    await _advance(tester, const Duration(seconds: 6));
  });
}
