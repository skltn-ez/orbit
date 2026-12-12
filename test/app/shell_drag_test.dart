import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/app/orbit_app.dart';
import 'package:orbit/app/router.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/theme/orbit_sizes.dart';
import 'package:orbit/core/widgets/nav_bar.dart';
import '../helpers/orbit_test_harness.dart';

const _todayEmpty = 'Welcome to Orbit';
const _fuelEmpty = 'No food logged for this day.';

late AppDatabase _db;

Future<void> _pumpApp(WidgetTester tester) async {
  _db = AppDatabase.test(NativeDatabase.memory());
  await tester.pumpWidget(
    ProviderScope(
      overrides: [appDatabaseProvider.overrideWithValue(_db)],
      child: OrbitApp(router: buildOrbitRouter()),
    ),
  );
  await tester.pumpAndSettle();
}

/// Unmounts the app, flushes drift's stream-cancel timers, then closes the
/// DB for real via `runAsync` (DECISIONS #19). Must be the last call in
/// every testWidgets (see habit_screens_test.dart).
Future<void> _disposeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  // pumpAndSettle keeps elapsing fake time until no frames are scheduled,
  // which fires every chained drift stream-cancel timer.
  await tester.pumpAndSettle();
  await tester.runAsync(() => _db.close());
}

/// Centre of slot [i] inside the nav pill, accounting for the pill's
/// inner padding and its centring inside the bar.
Offset _slotCenter(WidgetTester tester, int i) {
  final pill = tester.getRect(find.byType(ClipRSuperellipse));
  final slotWidth =
      (pill.width - OrbitSizes.navPillPadding * 2) /
      OrbitTab.values.length;
  return Offset(
    pill.left +
        OrbitSizes.navPillPadding +
        slotWidth * i +
        slotWidth / 2,
    pill.center.dy,
  );
}

void main() {
  // Animations off by default: final values on the first frame, nothing
  // left ticking (test/helpers/orbit_test_harness.dart).
  setUp(useOrbitReducedMotion);
  testWidgets('drag previews the tab under the finger, commits on release', (
    tester,
  ) async {
    await _pumpApp(tester);
    expect(find.text(_todayEmpty), findsOneWidget);

    final gesture = await tester.startGesture(_slotCenter(tester, 0));
    await gesture.moveTo(_slotCenter(tester, 2));
    await tester.pump();
    await tester.pump();

    // Live preview: Fuel body is visible before the finger lifts.
    expect(find.text(_fuelEmpty), findsOneWidget);

    await gesture.up();
    await tester.pumpAndSettle();

    // Committed: Fuel stays, Today is gone.
    expect(find.text(_fuelEmpty), findsOneWidget);
    expect(find.text(_todayEmpty), findsNothing);
    await _disposeApp(tester);
  });

  testWidgets('vertical leave cancels back to the original tab', (
    tester,
  ) async {
    await _pumpApp(tester);

    final pill = tester.getRect(find.byType(ClipRSuperellipse));
    final gesture = await tester.startGesture(_slotCenter(tester, 0));
    await gesture.moveTo(_slotCenter(tester, 3));
    await tester.pump();
    await tester.pump();
    expect(find.text('Spent this month'), findsOneWidget);

    // Leave the bar vertically by more than its height.
    await gesture.moveTo(
      Offset(pill.center.dx, pill.bottom + OrbitNavBar.height * 2),
    );
    await tester.pumpAndSettle();
    expect(find.text(_todayEmpty), findsOneWidget);

    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.text(_todayEmpty), findsOneWidget);
    expect(find.text('Spent this month'), findsNothing);
    await _disposeApp(tester);
  });
}
