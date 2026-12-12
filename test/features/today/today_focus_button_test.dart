import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:orbit/app/orbit_app.dart';
import 'package:orbit/app/router.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/features/today/ui/today_screen.dart';

import '../../helpers/orbit_test_harness.dart';

/// Stand-in for the Focus screen task 33 ships as `/focus`.
class _DummyFocusScreen extends StatelessWidget {
  const _DummyFocusScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: Text('Focus screen')));
  }
}

/// Today header Focus button (QUESTIONS #1): hidden until the `/focus`
/// route exists, shown (and pushing `/focus`) once it does.
void main() {
  setUp(useOrbitReducedMotion);

  // 2026-03-11 08:00 NPT (Wednesday 02:15 UTC).
  final fixedInstant = DateTime.utc(2026, 3, 11, 2, 15);

  late AppDatabase db;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
    addTearDown(() async {
      await db.close();
    });
  });

  Widget scope(GoRouter router) => ProviderScope(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      clockProvider.overrideWithValue(() => fixedInstant),
      nowTickProvider.overrideWith((ref) => Stream.value(fixedInstant)),
    ],
    child: OrbitApp(router: router),
  );

  Future<void> disposeScreen(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await tester.runAsync(() => db.close());
  }

  testWidgets('hidden while /focus is not in the router', (tester) async {
    await tester.pumpWidget(scope(buildOrbitRouter()));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('today-focus')), findsNothing);
    expect(find.byKey(const Key('today-focus-compact')), findsNothing);
    // Notes and Settings stay.
    expect(find.byKey(const Key('today-notes')), findsOneWidget);
    expect(find.byKey(const Key('today-settings')), findsOneWidget);

    await disposeScreen(tester);
  });

  testWidgets('shown and pushes /focus once the route exists', (tester) async {
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: TodayScreen()),
        ),
        GoRoute(
          path: '/focus',
          builder: (_, _) => const _DummyFocusScreen(),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(scope(router));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('today-focus')), findsOneWidget);
    await tester.tap(find.byKey(const Key('today-focus')));
    await tester.pumpAndSettle();
    expect(find.text('Focus screen'), findsOneWidget);

    await disposeScreen(tester);
  });
}
