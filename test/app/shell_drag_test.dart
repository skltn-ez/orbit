import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/app/orbit_app.dart';
import 'package:orbit/app/router.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/widgets/nav_bar.dart';

const _todayEmpty =
    'No habits yet — add your first one to start your day.';
const _fuelEmpty = 'No meals logged — nutrition tracking arrives in Phase 3.';

Future<void> _pumpApp(WidgetTester tester) async {
  // In-memory DB is not closed: db.close() hangs in a widget test's
  // fake-async zone (it awaits drift's stream-cleanup timers).
  final db = AppDatabase.test(NativeDatabase.memory());
  await tester.pumpWidget(
    ProviderScope(
      overrides: [appDatabaseProvider.overrideWithValue(db)],
      child: OrbitApp(router: buildOrbitRouter()),
    ),
  );
  await tester.pumpAndSettle();
}

/// Unmounts the app and flushes drift's stream-cancel timer. Must be the
/// last call in every testWidgets (see habit_screens_test.dart).
Future<void> _disposeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  // pumpAndSettle keeps elapsing fake time until no frames are scheduled,
  // which fires every chained drift stream-cancel timer.
  await tester.pumpAndSettle();
}

Offset _slotCenter(Offset barTopLeft, int i, double barWidth) {
  final itemWidth = barWidth / OrbitTab.values.length;
  return Offset(
    barTopLeft.dx + itemWidth * i + itemWidth / 2,
    barTopLeft.dy + OrbitNavBar.height / 2,
  );
}

void main() {
  testWidgets('drag previews the tab under the finger, commits on release', (
    tester,
  ) async {
    await _pumpApp(tester);
    expect(find.text(_todayEmpty), findsOneWidget);

    final rect = tester.getRect(find.byType(OrbitNavBar));
    final gesture = await tester.startGesture(_slotCenter(rect.topLeft, 0, rect.width));
    await gesture.moveTo(_slotCenter(rect.topLeft, 2, rect.width));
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

    final rect = tester.getRect(find.byType(OrbitNavBar));
    final gesture = await tester.startGesture(_slotCenter(rect.topLeft, 0, rect.width));
    await gesture.moveTo(_slotCenter(rect.topLeft, 3, rect.width));
    await tester.pump();
    await tester.pump();
    expect(find.text('No transactions yet — budgeting arrives in Phase 4.'),
        findsOneWidget);

    // Leave the bar vertically by more than its height.
    await gesture.moveTo(
      Offset(rect.center.dx, rect.top + OrbitNavBar.height * 3),
    );
    await tester.pumpAndSettle();
    expect(find.text(_todayEmpty), findsOneWidget);

    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.text(_todayEmpty), findsOneWidget);
    expect(find.text('No transactions yet — budgeting arrives in Phase 4.'),
        findsNothing);
    await _disposeApp(tester);
  });
}
