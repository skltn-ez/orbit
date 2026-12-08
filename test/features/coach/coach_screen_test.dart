import 'dart:io';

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
import 'package:orbit/features/backup/providers/backup_providers.dart';
import 'package:orbit/features/coach/data/coach_client.dart';
import 'package:orbit/features/coach/data/coach_settings.dart';
import 'package:orbit/features/coach/providers/coach_providers.dart';
import 'package:orbit/features/insights/engine/insights_engine.dart'
    show InsightsPeriod;

import 'coach_fakes.dart';

/// Fixed instant: 2026-03-10 18:16 UTC = 2026-03-11 00:01 NPT (Wednesday).
final fixedInstant = DateTime.utc(2026, 3, 10, 18, 16);

const testKey = 'sk-or-v1-fakekey02';
const replyText = 'Coach says: solid week.';

CoachHttpResponse replyJson([String text = replyText]) => CoachHttpResponse(
  statusCode: 200,
  body:
      '{"choices":[{"message":{"content":"${text.replaceAll('"', '\\"')}"}}]}',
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

  List<Override> overrides({String? key}) {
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
          const CoachSettings(model: 'test/model', period: InsightsPeriod.week),
        ),
      ),
    ];
  }

  Future<GoRouter> pumpCoach(WidgetTester tester, {String? key}) async {
    tester.view.physicalSize = const Size(1400, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final router = buildOrbitRouter();
    router.go('/insights/coach');
    await tester.pumpWidget(
      ProviderScope(overrides: overrides(key: key), child: OrbitApp(router: router)),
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

  Future<void> disposeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    await tester.pump(Duration.zero);
    await tester.runAsync(() => db.close());
    // Re-open a fresh DB for the next test's teardown safety.
    db = AppDatabase.test(NativeDatabase.memory());
  }

  group('no key', () {
    testWidgets('shows the friendly card linking to Coach settings', (
      tester,
    ) async {
      await pumpCoach(tester);
      await pumpUntil(tester, find.byKey(const Key('coach-no-key')));

      expect(find.text('Coach needs an OpenRouter key'), findsOneWidget);
      expect(find.byKey(const Key('coach-no-key-settings')), findsOneWidget);
      // No composer without a key.
      expect(find.byKey(const Key('coach-input')), findsNothing);

      await tester.tap(find.byKey(const Key('coach-no-key-settings')));
      await pumpUntil(
        tester,
        find.byKey(const Key('coach-key-field')),
      );
      expect(find.byKey(const Key('coach-key-field')), findsOneWidget);

      await disposeApp(tester);
    });
  });

  group('with key', () {
    testWidgets('first send shows the privacy notice, then a reply', (
      tester,
    ) async {
      transport.postQueue.add(replyJson());
      await pumpCoach(tester, key: testKey);
      await pumpUntil(tester, find.byKey(const Key('coach-privacy-notice')));

      // Quick-prompt chips are visible on an empty chat.
      expect(find.text('How was my week?'), findsOneWidget);
      expect(find.text('Which habit needs attention?'), findsOneWidget);
      expect(find.text('Where is my money going?'), findsOneWidget);
      expect(find.text('Am I eating on target?'), findsOneWidget);

      await tester.tap(find.text('How was my week?'));
      await pumpUntil(tester, find.text(replyText));

      expect(find.text(replyText), findsOneWidget);
      expect(find.text('How was my week?'), findsWidgets);
      // The notice is one-time: gone after the first send.
      expect(find.byKey(const Key('coach-privacy-notice')), findsNothing);

      // The request carried context + history shape and the key header.
      expect(transport.posts, hasLength(1));
      final post = transport.posts.single;
      expect(post.headers['Authorization'], 'Bearer $testKey');
      expect(post.body, contains('Orbit Insights'));
      expect(post.body, contains('How was my week?'));

      await disposeApp(tester);
    });

    testWidgets('error shows Retry and retry succeeds', (tester) async {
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

      await tester.enterText(
        find.byKey(const Key('coach-input')),
        'hello?',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('coach-send')));
      await pumpUntil(tester, find.byKey(const Key('coach-error')));

      // Details are hidden until expanded.
      expect(find.byKey(const Key('coach-error-details')), findsNothing);
      await tester.tap(find.byKey(const Key('coach-error-details-toggle')));
      await tester.pump();
      expect(
        find.byKey(const Key('coach-error-details')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<Text>(find.byKey(const Key('coach-error-details')))
            .data,
        'socket errno=13',
      );
      // The category never leaks the key.
      expect(
        tester
            .widget<Text>(find.byKey(const Key('coach-error-details')))
            .data,
        isNot(contains(testKey)),
      );

      await disposeApp(tester);
    });

    testWidgets('period switch changes the context sent', (tester) async {
      transport.postQueue.add(replyJson());
      transport.postQueue.add(replyJson());
      await pumpCoach(tester, key: testKey);
      await pumpUntil(tester, find.byKey(const Key('coach-period')));

      // Week (default): context range starts Monday 2026-03-09.
      await tester.tap(find.text('How was my week?'));
      await pumpUntil(tester, find.text(replyText));
      expect(
        transport.posts.last.body,
        contains('week 2026-03-09..2026-03-11'),
      );

      // Switch to 30 days and ask again.
      await tester.tap(find.text('30 days'));
      await tester.pump(const Duration(milliseconds: 32));
      await tester.enterText(
        find.byKey(const Key('coach-input')),
        'And the month?',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('coach-send')));
      // Wait for the second request to actually be recorded.
      for (var i = 0; i < 40 && transport.posts.length < 2; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pump(const Duration(milliseconds: 32));

      expect(transport.posts, hasLength(2));
      expect(
        transport.posts.last.body,
        contains('30 days 2026-02-10..2026-03-11'),
      );

      await disposeApp(tester);
    });
  });
}
