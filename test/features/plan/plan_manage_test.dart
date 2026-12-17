import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:orbit/app/orbit_app.dart';
import 'package:orbit/app/router.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/theme/orbit_theme.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/features/plan/data/plan_repository.dart';
import 'package:orbit/features/plan/ui/plan_manage_screen.dart';

import '../../helpers/orbit_test_harness.dart';

/// Fixed instant: 2026-03-10 18:16 UTC = 2026-03-11 00:01 NPT (Wednesday).
void main() {
  // Animations off by default: final values on the first frame, nothing
  // left ticking (test/helpers/orbit_test_harness.dart).
  setUp(useOrbitReducedMotion);
  final fixedInstant = DateTime.utc(2026, 3, 10, 18, 16);
  const today = '2026-03-11'; // Wednesday

  late AppDatabase db;
  late PlanRepository plan;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(() => fixedInstant),
      ],
    );
    plan = container.read(planRepositoryProvider);
    addTearDown(container.dispose);
  });

  List<Override> overrides() => [
    appDatabaseProvider.overrideWithValue(db),
    clockProvider.overrideWithValue(() => fixedInstant),
    nowTickProvider.overrideWith((ref) => Stream.value(fixedInstant)),
  ];

  /// Unmount + flush drift timers + close the DB for real (DECISIONS #21).
  Future<void> disposeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await tester.runAsync(() => db.close());
  }

  /// Pumps the manage screen alone (no shell / nav bar), tall surface.
  Future<void> pumpManage(WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides(),
        child: MaterialApp(
          theme: buildOrbitTheme(),
          home: const PlanManageScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Full app (real router, shell and nav bar) so the route and the Settings
  /// row are exercised end to end. Navigates to [at] when given.
  Future<GoRouter> pumpApp(WidgetTester tester, {String? at}) async {
    tester.view.physicalSize = const Size(400, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final router = buildOrbitRouter();
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides(),
        child: OrbitApp(router: router),
      ),
    );
    await tester.pumpAndSettle();
    if (at != null) {
      router.go(at);
      await tester.pumpAndSettle();
    }
    return router;
  }

  Future<int> addDbms({String? validUntil, String? validFrom}) => plan.addItem(
    name: 'DBMS',
    kind: 'class',
    weekdayMask: 4,
    startMinute: 600,
    endMinute: 690,
    validFrom: validFrom,
    validUntil: validUntil,
  );

  testWidgets('renders Active and Archived sections with row detail', (
    tester,
  ) async {
    await addDbms(validUntil: '2026-03-12');
    await plan.addItem(
      name: 'Gym',
      kind: 'training',
      weekdayMask: 1 | 4,
      startMinute: 1080,
      endMinute: 1140,
    );
    final archivedId = await plan.addItem(
      name: 'Old lab',
      kind: 'other',
      weekdayMask: 2,
      startMinute: 900,
      endMinute: 960,
    );
    await plan.archiveItem(archivedId);
    await pumpManage(tester);

    expect(find.text('Active'), findsOneWidget);
    expect(find.text('Archived'), findsOneWidget);
    expect(find.text('DBMS'), findsOneWidget);
    expect(find.text('Gym'), findsOneWidget);
    expect(find.text('Old lab'), findsOneWidget);

    // Weekday + time line, and the semester end date.
    expect(find.textContaining('Wed'), findsWidgets);
    expect(find.textContaining('10:00 – 11:30'), findsOneWidget);
    expect(
      find.text('Wed · 10:00 – 11:30 · Until 12 Mar'),
      findsOneWidget,
    );
    expect(find.text('Mon, Wed · 18:00 – 19:00'), findsOneWidget);

    // Active rows archive; archived rows restore/delete.
    expect(find.byIcon(LucideIcons.archive), findsNWidgets(2));
    expect(find.text('Restore'), findsOneWidget);
    expect(find.byIcon(LucideIcons.trash2), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('archive moves the row to Archived and undo puts it back', (
    tester,
  ) async {
    final id = await addDbms();
    await pumpManage(tester);

    await tester.tap(find.byKey(Key('archive-plan-item-$id')));
    await tester.pumpAndSettle();

    expect(find.text('DBMS archived'), findsOneWidget);
    expect(find.text('No weekly items yet.'), findsOneWidget);
    expect(find.text('Restore'), findsOneWidget);
    final row = await plan.getItems(includeArchived: true);
    expect(row.single.archivedAt, isNotNull);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();

    expect(find.text('Restore'), findsNothing);
    expect(find.byIcon(LucideIcons.archive), findsOneWidget);
    final restored = await plan.getItems(includeArchived: true);
    expect(restored.single.archivedAt, isNull);

    await disposeApp(tester);
  });

  testWidgets('restore moves a row back to Active and undo re-archives', (
    tester,
  ) async {
    final id = await addDbms();
    await plan.archiveItem(id);
    await pumpManage(tester);

    expect(find.text('No weekly items yet.'), findsOneWidget);
    expect(find.text('DBMS'), findsOneWidget);

    await tester.tap(find.byKey(Key('restore-plan-item-$id')));
    await tester.pumpAndSettle();

    expect(find.text('DBMS restored'), findsOneWidget);
    expect(find.text('Nothing archived.'), findsOneWidget);
    expect(find.byIcon(LucideIcons.archive), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();

    expect(find.text('Restore'), findsOneWidget);
    expect(find.text('No weekly items yet.'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('delete asks first, cancel keeps, confirm removes', (
    tester,
  ) async {
    final id = await addDbms();
    await plan.archiveItem(id);
    await pumpManage(tester);

    await tester.tap(find.byKey(Key('delete-plan-item-$id')));
    await tester.pumpAndSettle();
    expect(find.text('Delete DBMS?'), findsOneWidget);
    expect(find.text("This can't be undone."), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Delete DBMS?'), findsNothing);
    expect(find.text('DBMS'), findsOneWidget);
    expect(await plan.getItems(includeArchived: true), hasLength(1));

    await tester.tap(find.byKey(Key('delete-plan-item-$id')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('orbit-confirm-action')));
    await tester.pumpAndSettle();

    expect(find.text('DBMS'), findsNothing);
    expect(find.text('Nothing archived.'), findsOneWidget);
    expect(await plan.getItems(includeArchived: true), isEmpty);

    await disposeApp(tester);
  });

  testWidgets('tapping an active row opens the edit sheet', (tester) async {
    await addDbms();
    await pumpManage(tester);

    await tester.tap(find.text('DBMS'));
    await tester.pumpAndSettle();

    expect(find.text('Edit entry'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byKey(const Key('plan-name'))).controller!.text,
      'DBMS',
    );

    await disposeApp(tester);
  });

  testWidgets('kind emoji: set from the picker and clear with None', (
    tester,
  ) async {
    await pumpManage(tester);

    await tester.tap(find.byKey(const Key('kind-emoji-class')));
    await tester.pumpAndSettle();
    expect(find.text('Emoji for Class'), findsOneWidget);

    await tester.tap(find.byKey(const Key('glyph-tab-emoji')));
    await tester.pump();
    final tile = find.byKey(const Key('glyph-emoji-🎓'));
    await tester.ensureVisible(tile);
    await tester.pumpAndSettle();
    await tester.tap(tile);
    await tester.pumpAndSettle();

    final row = await (db.select(
      db.appSettings,
    )..where((t) => t.key.equals('plan.kindEmoji.class'))).getSingle();
    expect(row.value, '🎓');
    expect(find.byKey(const Key('kind-emoji-clear-class')), findsOneWidget);

    await tester.tap(find.byKey(const Key('kind-emoji-clear-class')));
    await tester.pumpAndSettle();
    final after = await (db.select(
      db.appSettings,
    )..where((t) => t.key.equals('plan.kindEmoji.class'))).get();
    expect(after, isEmpty);

    await disposeApp(tester);
  });

  testWidgets('empty states show for both sections', (tester) async {
    await pumpManage(tester);

    expect(find.text('No weekly items yet.'), findsOneWidget);
    expect(find.text('Nothing archived.'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('settings Plan row opens /plan/manage', (tester) async {
    await pumpApp(tester, at: '/settings');

    expect(find.text('Semester and archived items'), findsOneWidget);
    await tester.tap(find.text('Plan'));
    await tester.pumpAndSettle();

    expect(find.byType(PlanManageScreen), findsOneWidget);
    expect(find.text('No weekly items yet.'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('the /plan/manage route builds the screen over the shell', (
    tester,
  ) async {
    await addDbms();
    await pumpApp(tester, at: '/plan/manage');

    expect(find.byType(PlanManageScreen), findsOneWidget);
    expect(find.text('DBMS'), findsOneWidget);
    expect(find.text('Semester and archived items'), findsNothing);

    await disposeApp(tester);
  });

  testWidgets('today is used for the semester date formatting', (tester) async {
    // 2027-01-05 is in a different year than "today" (2026), so the year
    // must be added by planShortDate.
    await addDbms(validUntil: '2027-01-05');
    await pumpManage(tester);

    expect(
      find.text('Wed · 10:00 – 11:30 · Until 5 Jan 2027'),
      findsOneWidget,
    );
    expect(today, '2026-03-11');

    await disposeApp(tester);
  });

  testWidgets('title fits 320 px at 1.3x text', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides(),
        child: MaterialApp(
          theme: buildOrbitTheme(),
          home: const PlanManageScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Plan'), findsWidgets);
    expect(tester.takeException(), isNull);

    await disposeApp(tester);
  });
}
