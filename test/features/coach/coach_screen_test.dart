import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:orbit/app/orbit_app.dart';
import 'package:orbit/app/router.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/features/backup/providers/backup_providers.dart';
import 'package:orbit/features/coach/data/coach_client.dart';
import 'package:orbit/features/coach/data/coach_settings.dart';
import 'package:orbit/features/coach/providers/coach_providers.dart';
import 'package:orbit/features/coach/ui/coach_cards.dart';
import 'package:orbit/features/coach/ui/coach_markdown_view.dart';
import 'package:orbit/features/habits/data/habit_repository.dart';
import 'package:orbit/features/insights/engine/insights_engine.dart'
    show InsightsPeriod;

import 'coach_fakes.dart';
import '../../helpers/orbit_test_harness.dart';

/// Fixed instant: 2026-03-10 18:16 UTC = 2026-03-11 00:01 NPT (Wednesday).
final fixedInstant = DateTime.utc(2026, 3, 10, 18, 16);

const testKey = 'sk-or-v1-fakekey02';
const replyText = 'Coach says: solid week.';
const firstStarter = 'coach-starter-How was my week?';

CoachHttpResponse replyJson([String text = replyText]) => CoachHttpResponse(
  statusCode: 200,
  body: jsonEncode({
    'choices': [
      {
        'message': {'content': text},
      },
    ],
  }),
);

/// In-memory [CoachSettingsController]: the real one reads/writes a file,
/// which cannot complete inside a widget test's fake-async zone.
class _TestCoachSettings extends CoachSettingsController {
  _TestCoachSettings(this._settings);

  CoachSettings _settings;

  @override
  Future<CoachSettings> build() async => _settings;

  @override
  Future<void> save(CoachSettings settings) async {
    _settings = settings;
    state = AsyncData(settings);
  }
}

void main() {
  // Animations off by default: final values on the first frame, nothing
  // left ticking (test/helpers/orbit_test_harness.dart).
  setUp(useOrbitReducedMotion);
  late AppDatabase db;
  late Directory tempDir;
  late FakeCoachKeyStore keyStore;
  late FakeCoachTransport transport;

  setUp(() async {
    db = AppDatabase.test(NativeDatabase.memory());
    tempDir = await Directory.systemTemp.createTemp('orbit_coach_ui');
    keyStore = FakeCoachKeyStore();
    transport = FakeCoachTransport();
  });

  tearDown(() async {
    await db.close();
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  List<Override> overrides({
    String? key,
    InsightsPeriod period = InsightsPeriod.week,
  }) {
    keyStore.value = key;
    return [
      appDatabaseProvider.overrideWithValue(db),
      clockProvider.overrideWithValue(() => fixedInstant),
      nowTickProvider.overrideWith((ref) => Stream.value(fixedInstant)),
      appDocumentsDirProvider.overrideWith((ref) => Future.value(tempDir)),
      coachKeyStoreProvider.overrideWithValue(keyStore),
      coachTransportProvider.overrideWithValue(transport),
      coachSettingsProvider.overrideWith(
        () => _TestCoachSettings(
          CoachSettings(model: 'test/model', period: period),
        ),
      ),
    ];
  }

  Future<GoRouter> pumpCoach(
    WidgetTester tester, {
    String? key,
    Size size = const Size(1400, 2000),
    double textScale = 1,
    InsightsPeriod period = InsightsPeriod.week,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final router = buildOrbitRouter();
    router.go('/insights/coach');
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides(key: key, period: period),
        child: OrbitApp(router: router),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 32));
    return router;
  }

  Future<GoRouter> pumpCoachSettings(WidgetTester tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final router = buildOrbitRouter();
    router.go('/settings/coach');
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides(),
        child: OrbitApp(router: router),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 32));
    return router;
  }

  /// Frames until [finder] matches (bounded — no pumpAndSettle, the app
  /// listens to streams).
  Future<void> pumpUntil(
    WidgetTester tester,
    Finder finder, {
    int frames = 40,
  }) async {
    for (var i = 0; i < frames; i++) {
      if (finder.evaluate().isNotEmpty) return;
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  /// Taps the first starter question, scrolling it into view first (on a
  /// short phone the new-chat content plus the notice can overflow).
  Future<void> tapFirstStarter(WidgetTester tester) async {
    final finder = find.byKey(const Key(firstStarter));
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
  }

  Future<void> disposeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    await tester.pump(Duration.zero);
    await tester.runAsync(() => db.close());
    // Re-open a fresh DB for the next test's teardown safety.
    db = AppDatabase.test(NativeDatabase.memory());
  }

  group('header', () {
    testWidgets('shows Coach, the subline, What Coach sees and New chat', (
      tester,
    ) async {
      await pumpCoach(tester, key: testKey, size: const Size(360, 640));
      await pumpUntil(tester, find.byKey(const Key('coach-new-chat')));

      expect(find.text('Coach'), findsOneWidget);
      expect(find.text('Numbers and names only'), findsOneWidget);
      expect(find.byKey(const Key('coach-what-sees')), findsOneWidget);
      expect(find.byKey(const Key('coach-new-chat')), findsOneWidget);
      // The old text label and the period chip are gone.
      expect(find.text('What Coach sees'), findsNothing);
      expect(find.byKey(const Key('coach-period')), findsNothing);

      final back = tester.getRect(find.bySemanticsLabel('Back'));
      final plus = tester.getRect(find.byKey(const Key('coach-new-chat')));
      expect(back.left, greaterThanOrEqualTo(0));
      expect(plus.right, lessThanOrEqualTo(360));

      await disposeApp(tester);
    });

    testWidgets('Coach settings title fits 320dp at 1.3x text scale', (
      tester,
    ) async {
      final router = await pumpCoachSettings(tester);
      addTearDown(router.dispose);
      await pumpUntil(tester, find.byKey(const Key('coach-key-field')));

      expect(find.byKey(const Key('coach-key-field')), findsOneWidget);
      expect(tester.widget<Text>(find.text('Coach').first).style?.fontSize, 26);
      expect(tester.takeException(), isNull);

      await disposeApp(tester);
    });

    testWidgets('New chat clears the conversation', (tester) async {
      transport.postQueue.add(replyJson());
      await pumpCoach(tester, key: testKey);
      await pumpUntil(tester, find.byKey(const Key('coach-input')));

      await tapFirstStarter(tester);
      await pumpUntil(tester, find.text(replyText));
      expect(find.byKey(const Key('coach-empty-hint')), findsNothing);

      await tester.tap(find.byKey(const Key('coach-new-chat')));
      await tester.pump();
      expect(find.byKey(const Key('coach-empty-hint')), findsOneWidget);
      expect(find.text(replyText), findsNothing);

      await disposeApp(tester);
    });

    testWidgets('the eye icon opens What Coach sees', (tester) async {
      await pumpCoach(tester, key: testKey);
      await pumpUntil(tester, find.byKey(const Key('coach-what-sees')));

      await tester.tap(find.byKey(const Key('coach-what-sees')));
      await pumpUntil(tester, find.byKey(const Key('coach-context-text')));

      expect(find.byKey(const Key('coach-context-text')), findsOneWidget);
      final shown = tester
          .widget<SelectableText>(find.byKey(const Key('coach-context-text')))
          .data;
      expect(shown, contains('Orbit Insights'));

      await disposeApp(tester);
    });
  });

  group('no key', () {
    testWidgets('shows the friendly card linking to Coach settings', (
      tester,
    ) async {
      await pumpCoach(tester);
      await pumpUntil(tester, find.byKey(const Key('coach-no-key')));

      expect(find.text('Coach needs a key'), findsOneWidget);
      expect(find.text('Insights work fine without it.'), findsOneWidget);
      expect(find.byKey(const Key('coach-no-key-settings')), findsOneWidget);
      // No composer without a key.
      expect(find.byKey(const Key('coach-input')), findsNothing);

      await tester.tap(find.byKey(const Key('coach-no-key-settings')));
      await pumpUntil(tester, find.byKey(const Key('coach-key-field')));
      expect(find.byKey(const Key('coach-key-field')), findsOneWidget);

      await disposeApp(tester);
    });
  });

  group('with key', () {
    testWidgets('starter questions show and one sends a real question', (
      tester,
    ) async {
      transport.postQueue.add(replyJson());
      await pumpCoach(tester, key: testKey);
      await pumpUntil(tester, find.byKey(const Key('coach-empty-hint')));

      // All four starters from the values file are offered.
      expect(find.byKey(const Key(firstStarter)), findsOneWidget);
      expect(
        find.byKey(const Key('coach-starter-Why do I keep missing Reading?')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('coach-starter-Am I eating enough protein?')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('coach-starter-Where is my money going?')),
        findsOneWidget,
      );

      await tapFirstStarter(tester);
      await pumpUntil(tester, find.text(replyText));

      expect(find.text(replyText), findsOneWidget);
      // The question bubble and the reply are both on screen.
      expect(find.text('How was my week?'), findsOneWidget);
      expect(transport.posts, hasLength(1));
      final post = transport.posts.single;
      expect(post.headers['Authorization'], 'Bearer $testKey');
      expect(post.body, contains('Orbit Insights'));
      expect(post.body, contains('How was my week?'));

      await disposeApp(tester);
    });

    testWidgets('first send shows the privacy notice, then hides it', (
      tester,
    ) async {
      transport.postQueue.add(replyJson());
      await pumpCoach(tester, key: testKey);
      await pumpUntil(tester, find.byKey(const Key('coach-privacy-notice')));

      await tapFirstStarter(tester);
      await pumpUntil(tester, find.text(replyText));

      // The notice is one-time: gone after the first send.
      expect(find.byKey(const Key('coach-privacy-notice')), findsNothing);

      await disposeApp(tester);
    });

    testWidgets('Copy puts the reply on the clipboard', (tester) async {
      final copies = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'Clipboard.setData') {
              final args = call.arguments as Map;
              copies.add(args['text'] as String);
            }
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null),
      );

      transport.postQueue.add(replyJson());
      await pumpCoach(tester, key: testKey);
      await pumpUntil(tester, find.byKey(const Key('coach-input')));

      await tapFirstStarter(tester);
      await pumpUntil(tester, find.text(replyText));

      await tester.tap(find.byKey(const Key('coach-reply-copy-1')));
      await tester.pump();

      expect(copies.last, replyText);
      expect(find.text('Copied'), findsOneWidget);

      await disposeApp(tester);
    });

    testWidgets('Retry under a reply re-asks the same question', (
      tester,
    ) async {
      transport.postQueue.add(replyJson('first answer'));
      transport.postQueue.add(replyJson('second answer'));
      await pumpCoach(tester, key: testKey);
      await pumpUntil(tester, find.byKey(const Key('coach-input')));

      await tapFirstStarter(tester);
      await pumpUntil(tester, find.text('first answer'));

      await tester.tap(find.byKey(const Key('coach-reply-retry-1')));
      await pumpUntil(tester, find.text('second answer'));

      expect(transport.posts, hasLength(2));
      expect(transport.posts.last.body, contains('How was my week?'));
      // The question is asked again in a fresh bubble (old starter is gone).
      expect(find.text('How was my week?'), findsNWidgets(2));

      await disposeApp(tester);
    });

    testWidgets('send is disabled while the field is empty', (tester) async {
      await pumpCoach(tester, key: testKey);
      await pumpUntil(tester, find.byKey(const Key('coach-input')));

      IconButton send() =>
          tester.widget<IconButton>(find.byKey(const Key('coach-send')));
      expect(send().onPressed, isNull);

      await tester.enterText(find.byKey(const Key('coach-input')), 'Hello');
      await tester.pump();
      expect(send().onPressed, isNotNull);

      await disposeApp(tester);
    });

    testWidgets('error shows inline Retry and retry succeeds', (tester) async {
      transport.postQueue.add(coachJsonResponse(500));
      transport.postQueue.add(replyJson('second try worked'));
      await pumpCoach(tester, key: testKey);
      await pumpUntil(tester, find.byKey(const Key('coach-input')));

      await tester.enterText(
        find.byKey(const Key('coach-input')),
        'How is my money?',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('coach-send')));
      await pumpUntil(tester, find.byKey(const Key('coach-retry')));

      expect(find.byKey(const Key('coach-error')), findsOneWidget);
      expect(find.textContaining('reach the coach'), findsOneWidget);
      // The typed question is kept on screen.
      expect(find.text('How is my money?'), findsOneWidget);

      await tester.tap(find.byKey(const Key('coach-retry')));
      await pumpUntil(tester, find.text('second try worked'));

      expect(find.text('second try worked'), findsOneWidget);
      expect(transport.posts, hasLength(2));
      // Retry did not duplicate the user bubble.
      expect(find.text('How is my money?'), findsOneWidget);

      await disposeApp(tester);
    });

    testWidgets('error Details expander shows the safe category', (
      tester,
    ) async {
      transport.postQueue.add(
        const CoachBlockedException(details: 'socket errno=13'),
      );
      await pumpCoach(tester, key: testKey);
      await pumpUntil(tester, find.byKey(const Key('coach-input')));

      await tester.enterText(find.byKey(const Key('coach-input')), 'hello?');
      await tester.pump();
      await tester.tap(find.byKey(const Key('coach-send')));
      await pumpUntil(tester, find.byKey(const Key('coach-error')));

      // Details are hidden until expanded.
      expect(find.byKey(const Key('coach-error-details')), findsNothing);
      await tester.tap(find.byKey(const Key('coach-error-details-toggle')));
      await tester.pump();
      expect(find.byKey(const Key('coach-error-details')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('coach-error-details'))).data,
        'socket errno=13',
      );
      // The category never leaks the key.
      expect(
        tester.widget<Text>(find.byKey(const Key('coach-error-details'))).data,
        isNot(contains(testKey)),
      );

      await disposeApp(tester);
    });

    testWidgets('the period seeded from settings is what gets sent', (
      tester,
    ) async {
      transport.postQueue.add(replyJson());
      await pumpCoach(tester, key: testKey, period: InsightsPeriod.thirtyDays);
      await pumpUntil(tester, find.byKey(const Key('coach-input')));

      await tapFirstStarter(tester);
      await pumpUntil(tester, find.text(replyText));

      expect(transport.posts, hasLength(1));
      expect(
        transport.posts.last.body,
        contains('30 days 2026-02-10..2026-03-11'),
      );

      await disposeApp(tester);
    });
  });

  group('cards', () {
    /// One habit logged on Monday: 1 of 2 scheduled days (today is still
    /// pending), so the habits card must say 50% — not whatever the model
    /// wrote in its prose.
    Future<void> seedHabit() async {
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => fixedInstant),
          nowTickProvider.overrideWith((ref) => Stream.value(fixedInstant)),
        ],
      );
      final habits = container.read(habitRepositoryProvider);
      final id = await habits.createHabit(name: 'Sleep 7h', kind: 'check');
      await habits.upsertHabitLog(habitId: id, day: '2026-03-09', value: 1);
      container.dispose();
    }

    testWidgets('text plus one card renders both', (tester) async {
      transport.postQueue.add(
        replyJson(
          'Your sleep streak is carrying the week.\n'
          '[[card:habits_week]]\n'
          'Keep the gym slot on Monday.',
        ),
      );
      await pumpCoach(tester, key: testKey);
      await pumpUntil(tester, find.byKey(const Key('coach-input')));

      await tapFirstStarter(tester);
      await pumpUntil(tester, find.byKey(const Key('coach-card-habits_week')));

      // The prose around the tag is still there …
      expect(
        find.textContaining('Your sleep streak is carrying the week.'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Keep the gym slot on Monday.'),
        findsOneWidget,
      );
      // … and so is the card.
      expect(find.byKey(const Key('coach-card-habits_week')), findsOneWidget);
      // The tag itself never reaches the screen.
      expect(find.textContaining('[[card'), findsNothing);
      expect(find.textContaining('habits_week'), findsNothing);
      expect(tester.takeException(), isNull);

      await disposeApp(tester);
    });

    testWidgets('an unknown tag is ignored', (tester) async {
      transport.postQueue.add(
        replyJson('Nothing to chart today.\n[[card:mood_week]]\nRest well.'),
      );
      await pumpCoach(tester, key: testKey);
      await pumpUntil(tester, find.byKey(const Key('coach-input')));

      await tapFirstStarter(tester);
      await pumpUntil(tester, find.textContaining('Rest well.'));

      expect(find.byType(CoachCardTile), findsNothing);
      expect(find.textContaining('[[card'), findsNothing);
      expect(find.textContaining('mood_week'), findsNothing);

      await disposeApp(tester);
    });

    testWidgets('three tags render two cards', (tester) async {
      transport.postQueue.add(
        replyJson(
          'Two things stand out.\n'
          '[[card:habits_week]]\n'
          '[[card:fuel_today]]\n'
          '[[card:wallet_month]]',
        ),
      );
      await pumpCoach(tester, key: testKey);
      await pumpUntil(tester, find.byKey(const Key('coach-input')));

      await tapFirstStarter(tester);
      await pumpUntil(tester, find.byKey(const Key('coach-card-fuel_today')));

      expect(find.byType(CoachCardTile), findsNWidgets(2));
      expect(find.byKey(const Key('coach-card-habits_week')), findsOneWidget);
      expect(find.byKey(const Key('coach-card-fuel_today')), findsOneWidget);
      expect(find.byKey(const Key('coach-card-wallet_month')), findsNothing);

      await disposeApp(tester);
    });

    testWidgets('the card shows DB values, not the numbers the model wrote', (
      tester,
    ) async {
      await tester.runAsync(seedHabit);
      transport.postQueue.add(
        replyJson(
          'You crushed 99% of your habits this week.\n[[card:habits_week]]',
        ),
      );
      await pumpCoach(tester, key: testKey);
      await pumpUntil(tester, find.byKey(const Key('coach-input')));

      await tapFirstStarter(tester);
      await pumpUntil(tester, find.byKey(const Key('coach-card-habits_week')));

      // The model's own sentence still says 99% — the card next to it is
      // drawn from the database and says 50%.
      expect(find.textContaining('99%'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('coach-card-habits_week')),
          matching: find.text('50%'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('coach-card-habits_week')),
          matching: find.textContaining('1 of 2 scheduled days'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('coach-card-habits_week')),
          matching: find.textContaining('99%'),
        ),
        findsNothing,
      );

      await disposeApp(tester);
    });

    testWidgets('tapping a card opens its tab', (tester) async {
      final router = await pumpCoach(tester, key: testKey);
      transport.postQueue.add(replyJson('Done.\n[[card:plan_today]]'));
      await pumpUntil(tester, find.byKey(const Key('coach-input')));

      await tapFirstStarter(tester);
      await pumpUntil(tester, find.byKey(const Key('coach-card-plan_today')));

      await tester.tap(find.byKey(const Key('coach-card-plan_today')));
      await pumpUntil(tester, find.text('Plan'));

      expect(router.routerDelegate.currentConfiguration.uri.path, '/plan');

      await disposeApp(tester);
    });

    testWidgets('a card with no data shows an honest note', (tester) async {
      transport.postQueue.add(
        replyJson('Nothing to weigh yet.\n[[card:weight_trend]]'),
      );
      await pumpCoach(tester, key: testKey);
      await pumpUntil(tester, find.byKey(const Key('coach-input')));

      await tapFirstStarter(tester);
      await pumpUntil(
        tester,
        find.text('No weigh-ins in the last 30 days.'),
        frames: 60,
      );

      expect(find.text('No weigh-ins in the last 30 days.'), findsOneWidget);

      await disposeApp(tester);
    });
  });

  group('layout', () {
    testWidgets('fits a 360x640 screen with no overflow', (tester) async {
      transport.postQueue.add(
        replyJson(
          '**Sleep** is your anchor this week. Keep the gym slot '
          'on Monday and log dinner as you cook it, not the next morning.',
        ),
      );
      await pumpCoach(tester, key: testKey, size: const Size(360, 640));
      await pumpUntil(tester, find.byKey(const Key('coach-empty-hint')));

      // Header, empty state and composer all fit at 360dp.
      expect(find.bySemanticsLabel('Back'), findsOneWidget);
      expect(find.byKey(const Key('coach-new-chat')), findsOneWidget);
      expect(find.byKey(const Key('coach-input')), findsOneWidget);
      expect(find.byKey(const Key(firstStarter)), findsOneWidget);
      expect(tester.takeException(), isNull);

      // And so does a reply, which renders as markdown blocks.
      await tapFirstStarter(tester);
      await pumpUntil(tester, find.byType(CoachMarkdownView));
      expect(tester.takeException(), isNull);

      await disposeApp(tester);
    });

    testWidgets('fits 320dp at 1.3x text scale', (tester) async {
      transport.postQueue.add(
        replyJson(
          '**Sleep** is strong.\n'
          '- Keep the gym slot on Monday\n'
          '- Log dinner as you cook',
        ),
      );
      await pumpCoach(
        tester,
        key: testKey,
        size: const Size(320, 640),
        textScale: 1.3,
      );
      await pumpUntil(tester, find.byKey(const Key('coach-empty-hint')));
      expect(find.byKey(const Key('coach-new-chat')), findsOneWidget);
      expect(find.byKey(const Key(firstStarter)), findsOneWidget);
      expect(tester.widget<Text>(find.text('Coach').first).style?.fontSize, 26);
      final layoutError = tester.takeException();
      if (layoutError is FlutterError) {
        for (final diagnostic in layoutError.diagnostics) {
          debugPrint(diagnostic.toString());
        }
      }
      expect(layoutError, isNull);

      await tapFirstStarter(tester);
      await pumpUntil(tester, find.textContaining('Sleep'), frames: 60);
      debugDumpRenderTree();
      expect(tester.takeException(), isNull);

      await disposeApp(tester);
    });

    testWidgets('a reply with cards fits a 360x640 phone', (tester) async {
      transport.postQueue.add(
        replyJson('Money first:\n[[card:habits_week]]\n[[card:wallet_month]]'),
      );
      await pumpCoach(tester, key: testKey, size: const Size(360, 640));
      await pumpUntil(tester, find.byKey(const Key('coach-input')));

      await tapFirstStarter(tester);
      await pumpUntil(
        tester,
        find.byKey(const Key('coach-card-habits_week')),
        frames: 60,
      );
      expect(tester.takeException(), isNull);

      // Scroll so the second card is laid out too, then check again.
      await tester.drag(
        find.byKey(const Key('coach-messages')),
        const Offset(0, -260),
      );
      await tester.pump(const Duration(milliseconds: 32));
      await pumpUntil(
        tester,
        find.byKey(const Key('coach-card-wallet_month')),
        frames: 60,
      );
      expect(tester.takeException(), isNull);

      await disposeApp(tester);
    });

    testWidgets('bold and bullets render without asterisks', (tester) async {
      transport.postQueue.add(
        replyJson(
          'Your **sleep** streak is the bright spot.\n'
          '- Keep the **gym** slot on Monday\n'
          '- Log dinner as you cook',
        ),
      );
      await pumpCoach(tester, key: testKey, size: const Size(360, 640));
      await pumpUntil(tester, find.byKey(const Key('coach-input')));

      await tapFirstStarter(tester);
      await pumpUntil(tester, find.byType(CoachMarkdownView));

      final spans = _renderedSpans(tester);
      final visible = spans.map((span) => span.text ?? '').join('|');
      expect(visible, contains('sleep'));
      expect(visible, contains('gym'));
      // No raw markers anywhere on screen.
      expect(visible, isNot(contains('*')));
      expect(visible, isNot(contains('#')), reason: visible);
      // The bold runs really are bold.
      expect(
        spans.any(
          (span) =>
              span.style?.fontWeight == FontWeight.w700 && span.text == 'sleep',
        ),
        isTrue,
      );
      // Bullet rows carry the dot, not a dash.
      expect(find.text('•'), findsNWidgets(2));

      await disposeApp(tester);
    });
  });
}

/// Every [TextSpan] currently on screen, from every `RichText`.
List<TextSpan> _renderedSpans(WidgetTester tester) {
  final spans = <TextSpan>[];
  for (final rich in tester.widgetList<RichText>(find.byType(RichText))) {
    final root = rich.text;
    if (root is! TextSpan) continue;
    root.visitChildren((span) {
      if (span is TextSpan) spans.add(span);
      return true;
    });
  }
  return spans;
}
