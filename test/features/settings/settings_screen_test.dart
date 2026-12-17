import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:orbit/core/app_version.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/theme/orbit_theme.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/core/update/update_checker.dart';
import 'package:orbit/core/update/update_providers.dart';
import 'package:orbit/features/backup/providers/backup_providers.dart';
import 'package:orbit/features/coach/data/coach_key_store.dart';
import 'package:orbit/features/coach/providers/coach_providers.dart';
import 'package:orbit/features/settings/ui/settings_screen.dart';

import '../../helpers/orbit_test_harness.dart';

class FakeChecker extends UpdateChecker {
  FakeChecker(this.info)
    : super(fetch: (_, _) async => throw StateError('no network in tests'));

  UpdateInfo? info;

  @override
  Future<UpdateCheckResult> check() async =>
      UpdateCheckResult(info: info, failed: false);
}

class FakeKeyStore implements CoachKeyStore {
  FakeKeyStore(this.key);

  String? key;

  @override
  Future<String?> readKey() async => key;

  @override
  Future<void> writeKey(String value) async => key = value;

  @override
  Future<void> deleteKey() async => key = null;
}

class RouteStub extends StatelessWidget {
  const RouteStub(this.name, {super.key});

  final String name;

  @override
  Widget build(BuildContext context) =>
      Scaffold(body: Center(child: Text('route:$name')));
}

void main() {
  setUp(useOrbitReducedMotion);

  final fixedInstant = DateTime.utc(2026, 3, 11, 2, 15);

  late AppDatabase db;
  late FakeChecker fake;
  late GoRouter router;
  late Directory documentsDir;

  setUp(() async {
    db = AppDatabase.test(NativeDatabase.memory());
    fake = FakeChecker(
      const UpdateInfo(
        version: kAppVersion,
        releasePageUrl:
            'https://github.com/skltn-ez/orbit/releases/tag/v$kAppVersion',
      ),
    );
    documentsDir = await Directory.systemTemp.createTemp('orbit_settings');
  });

  tearDown(() async {
    if (await documentsDir.exists()) {
      await documentsDir.delete(recursive: true);
    }
  });

  GoRouter buildTestRouter() => GoRouter(
    initialLocation: '/settings',
    routes: [
      GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: '/settings/appearance',
        builder: (context, state) => const RouteStub('appearance'),
      ),
      GoRoute(
        path: '/settings/preferences',
        builder: (context, state) => const RouteStub('preferences'),
      ),
      GoRoute(
        path: '/settings/coach',
        builder: (context, state) => const RouteStub('coach'),
      ),
      GoRoute(
        path: '/habits/manage',
        builder: (context, state) => const RouteStub('habits'),
      ),
      GoRoute(
        path: '/plan/manage',
        builder: (context, state) => const RouteStub('plan-manage'),
      ),
      GoRoute(
        path: '/wallet/manage',
        builder: (context, state) => const RouteStub('wallet'),
      ),
      GoRoute(
        path: '/insights/coach-context',
        builder: (context, state) => const RouteStub('coach-context'),
      ),
      GoRoute(
        path: '/about',
        builder: (context, state) => const RouteStub('about'),
      ),
    ],
  );

  Future<void> pumpSettings(
    WidgetTester tester, {
    String? coachKey,
    int? lastBackupMs,
  }) async {
    tester.view.physicalSize = const Size(400, 2200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    router = buildTestRouter();
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => fixedInstant),
          nowTickProvider.overrideWith((ref) => Stream.value(fixedInstant)),
          updateCheckerProvider.overrideWithValue(fake),
          coachKeyStoreProvider.overrideWithValue(FakeKeyStore(coachKey)),
          appDocumentsDirProvider.overrideWith((ref) async => documentsDir),
          lastBackupProvider.overrideWith((ref) async => lastBackupMs),
        ],
        child: MaterialApp.router(
          theme: buildOrbitTheme(),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> disposeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await tester.runAsync(() => db.close());
  }

  Future<void> expectRoute(
    WidgetTester tester,
    String label,
    String marker,
  ) async {
    await pumpSettings(tester);
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
    expect(find.text('route:$marker'), findsOneWidget);
    await disposeApp(tester);
  }

  testWidgets('shows every group and row with its copy', (tester) async {
    await pumpSettings(tester);

    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Orbit'), findsOneWidget);
    expect(find.text('v$kAppVersion · up to date'), findsOneWidget);
    expect(find.text('Check now'), findsOneWidget);

    for (final header in ['APP', 'AREAS', 'COACH', 'DATA']) {
      expect(find.text(header), findsOneWidget);
    }

    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('Theme, accent and corners'), findsOneWidget);
    expect(find.text('Mono'), findsOneWidget);

    expect(find.text('Preferences'), findsOneWidget);
    expect(find.text('Week, Today layout and feedback'), findsOneWidget);

    expect(find.text('Habits'), findsOneWidget);
    expect(find.text('Archived and paused habits'), findsOneWidget);
    expect(find.text('0 archived'), findsNothing);

    expect(find.text('Plan'), findsOneWidget);
    expect(find.text('Semester and archived items'), findsOneWidget);

    expect(find.text('Fuel'), findsOneWidget);
    expect(find.text('Calorie target'), findsOneWidget);
    expect(find.text('Not set'), findsNothing);

    expect(find.text('Wallet'), findsOneWidget);
    expect(find.text('Budget and categories'), findsOneWidget);

    expect(find.text('Coach'), findsOneWidget);
    expect(find.text('OpenRouter key and model'), findsOneWidget);
    expect(find.text('No key'), findsOneWidget);

    expect(find.text('What Coach sees'), findsOneWidget);
    expect(find.text('The exact numbers that leave the phone'), findsOneWidget);

    expect(find.text('Backup and restore'), findsOneWidget);
    expect(find.text('Never'), findsOneWidget);
    final colors = tester.element(find.byType(SettingsScreen)).orbitColors;
    expect(
      tester
          .widget<Text>(find.byKey(const Key('settings-row-value-Coach')))
          .style!
          .color,
      colors.alert,
    );
    expect(
      tester
          .widget<Text>(
            find.byKey(const Key('settings-row-value-Backup and restore')),
          )
          .style!
          .color,
      colors.alert,
    );
    expect(find.byKey(const Key('settings-row-value-About')), findsNothing);

    expect(find.text('About'), findsOneWidget);
    expect(find.text('Updates, licences and privacy'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('trailing values come from the live providers', (tester) async {
    final month = '2026-03';
    await db
        .into(db.habits)
        .insert(
          HabitsCompanion.insert(
            name: 'Archived',
            kind: 'check',
            createdAt: fixedInstant.millisecondsSinceEpoch,
            archivedAt: const Value(1),
          ),
        );
    await db
        .into(db.habits)
        .insert(
          HabitsCompanion.insert(
            name: 'Paused',
            kind: 'check',
            createdAt: fixedInstant.millisecondsSinceEpoch,
            pausedFrom: const Value('2026-03-10'),
            pausedUntil: const Value('2026-03-12'),
          ),
        );
    await db
        .into(db.profile)
        .insert(
          ProfileCompanion.insert(
            id: const Value(1),
            kcalTarget: const Value(2000),
          ),
        );
    await db
        .into(db.monthlyBudgets)
        .insert(
          MonthlyBudgetsCompanion.insert(month: month, amountPaisa: 500000),
        );
    await db
        .into(db.planItems)
        .insert(
          PlanItemsCompanion.insert(
            name: 'Class',
            kind: 'class',
            weekdayMask: 1,
            startMinute: 540,
            endMinute: 600,
            validFrom: const Value('2026-01-15'),
            validUntil: const Value('2026-06-30'),
            createdAt: fixedInstant.millisecondsSinceEpoch,
          ),
        );
    final threeDaysAgo = DateTime.utc(2026, 3, 8, 2, 15).millisecondsSinceEpoch;

    await pumpSettings(
      tester,
      coachKey: 'sk-or-test-key',
      lastBackupMs: threeDaysAgo,
    );

    expect(find.text('1 archived · 1 paused'), findsOneWidget);
    expect(find.text('Jan–Jun 2026'), findsOneWidget);
    expect(find.text('2,000 kcal'), findsOneWidget);
    expect(find.text('Rs 5,000'), findsOneWidget);
    expect(find.text('Key set'), findsOneWidget);
    expect(find.text('Back up your data to a file'), findsOneWidget);
    expect(find.text('3 days ago'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('unpaused active habits do not create a Habits row value', (
    tester,
  ) async {
    for (final name in ['Habit one', 'Habit two']) {
      await db
          .into(db.habits)
          .insert(
            HabitsCompanion.insert(
              name: name,
              kind: 'check',
              createdAt: fixedInstant.millisecondsSinceEpoch,
            ),
          );
    }

    await pumpSettings(tester);

    expect(find.text('0 archived'), findsNothing);
    expect(find.byKey(const Key('settings-row-value-Habits')), findsNothing);

    await disposeApp(tester);
  });

  testWidgets('backup older than fourteen days is shown in coral', (
    tester,
  ) async {
    final fifteenDaysAgo = DateTime.utc(
      2026,
      2,
      24,
      2,
      15,
    ).millisecondsSinceEpoch;
    await pumpSettings(tester, lastBackupMs: fifteenDaysAgo);

    final colors = tester.element(find.byType(SettingsScreen)).orbitColors;
    final backupValue = tester.widget<Text>(
      find.byKey(const Key('settings-row-value-Backup and restore')),
    );
    expect(backupValue.data, '15 days ago');
    expect(backupValue.style!.color, colors.alert);

    await disposeApp(tester);
  });

  testWidgets('Appearance opens the appearance route', (tester) async {
    await expectRoute(tester, 'Appearance', 'appearance');
  });

  testWidgets('Preferences opens the preferences route', (tester) async {
    await expectRoute(tester, 'Preferences', 'preferences');
  });

  testWidgets('Habits opens manage habits', (tester) async {
    await expectRoute(tester, 'Habits', 'habits');
  });

  testWidgets('Plan opens the plan manage screen', (tester) async {
    await expectRoute(tester, 'Plan', 'plan-manage');
  });

  testWidgets('Wallet opens wallet manage', (tester) async {
    await expectRoute(tester, 'Wallet', 'wallet');
  });

  testWidgets('Coach opens coach settings', (tester) async {
    await expectRoute(tester, 'Coach', 'coach');
  });

  testWidgets('What Coach sees opens the coach context', (tester) async {
    await expectRoute(tester, 'What Coach sees', 'coach-context');
  });

  testWidgets('About opens the about screen', (tester) async {
    await expectRoute(tester, 'About', 'about');
  });

  testWidgets('Fuel opens the calorie target sheet', (tester) async {
    await pumpSettings(tester);

    await tester.tap(find.text('Fuel'));
    await tester.pumpAndSettle();

    expect(find.text('Daily calorie target'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('Backup and restore opens the backup sheet', (tester) async {
    await pumpSettings(tester);

    await tester.tap(find.text('Backup and restore'));
    await tester.pumpAndSettle();

    expect(find.text('Back up now'), findsOneWidget);
    expect(find.text('Restore from backup'), findsOneWidget);
    expect(find.text('Last backup: never'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('fits 320dp at 1.3x text', (tester) async {
    tester.view.physicalSize = const Size(320, 2600);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    router = buildTestRouter();
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => fixedInstant),
          nowTickProvider.overrideWith((ref) => Stream.value(fixedInstant)),
          updateCheckerProvider.overrideWithValue(fake),
          coachKeyStoreProvider.overrideWithValue(FakeKeyStore(null)),
          appDocumentsDirProvider.overrideWith((ref) async => documentsDir),
          lastBackupProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp.router(
          theme: buildOrbitTheme(),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Settings'), findsOneWidget);
    expect(tester.widget<Text>(find.text('Settings')).style?.fontSize, 26);

    await disposeApp(tester);
  });

  testWidgets('Settings row chevrons align and subtitles stay one line', (
    tester,
  ) async {
    await pumpSettings(tester);

    final chevrons = find.byWidgetPredicate(
      (widget) =>
          widget is Icon &&
          widget.key is ValueKey<String> &&
          (widget.key! as ValueKey<String>).value.startsWith(
            'settings-row-chevron-',
          ),
    );
    final xs = [
      for (final element in tester.widgetList<Icon>(chevrons))
        tester.getTopRight(find.byWidget(element)).dx,
    ];
    expect(xs.toSet(), hasLength(1));

    final subtitles = tester.widgetList<Text>(
      find.byWidgetPredicate(
        (widget) =>
            widget is Text &&
            widget.key is ValueKey<String> &&
            (widget.key! as ValueKey<String>).value.startsWith(
              'settings-row-subtitle-',
            ),
      ),
    );
    expect(subtitles, isNotEmpty);
    expect(subtitles.every((subtitle) => subtitle.maxLines == 1), isTrue);

    await disposeApp(tester);
  });
}
