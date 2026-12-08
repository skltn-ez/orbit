import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/app/orbit_app.dart';
import 'package:orbit/app/router.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/widgets/nav_bar.dart';
import 'helpers/orbit_test_harness.dart';

void main() {
  // Animations off by default: final values on the first frame, nothing
  // left ticking (test/helpers/orbit_test_harness.dart).
  setUp(useOrbitReducedMotion);
  testWidgets('OrbitApp shows the Today tab and the five nav items', (
    tester,
  ) async {
    final db = AppDatabase.test(NativeDatabase.memory());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: OrbitApp(router: buildOrbitRouter()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Today'), findsWidgets);
    for (final tab in OrbitTab.values) {
      // 'Today' also appears as the screen title, so allow multiple.
      expect(find.text(tab.label), findsWidgets);
    }
    expect(tester.takeException(), isNull);

    // Unmount + flush drift's stream-cancel timers, then close the DB for
    // real via runAsync (DECISIONS #19).
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await tester.runAsync(() => db.close());
  });
}
