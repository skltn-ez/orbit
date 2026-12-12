import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/features/coach/data/coach_client.dart';
import 'package:orbit/features/coach/domain/coach_card_registry.dart';
import 'package:orbit/features/fuel/engine/fuel_engine.dart'
    show FoodEntryInfo;
import 'package:orbit/features/insights/engine/insights_engine.dart';
import 'package:orbit/features/plan/engine/plan_engine.dart'
    show PlanEventInfo;
import 'package:orbit/features/wallet/engine/wallet_engine.dart'
    show TransactionInfo;

import 'coach_fakes.dart';

const testKey = 'sk-or-v1-fakekey01';

OpenRouterCoachClient clientFor(
  FakeCoachTransport transport, {
  String? key = testKey,
}) => OpenRouterCoachClient(
  readKey: () async => key,
  transport: transport,
);

CoachRequest request({String context = 'CTX', String model = 'm/x'}) =>
    CoachRequest(
      systemPrompt: 'SYSTEM',
      contextBlock: context,
      history: const [
        CoachTurn(role: 'user', text: 'earlier question'),
        CoachTurn(role: 'assistant', text: 'earlier answer'),
      ],
      userMessage: 'How was my week?',
      model: model,
    );

void main() {
  group('send', () {
    test('posts the OpenRouter chat shape with auth and context', () async {
      final transport = FakeCoachTransport();
      final reply = await clientFor(transport).send(request());

      expect(reply.text, 'ok');
      expect(transport.posts, hasLength(1));
      final post = transport.posts.single;
      expect(post.uri.toString(), 'https://openrouter.ai/api/v1/chat/completions');
      expect(post.headers['Authorization'], 'Bearer $testKey');

      final body = jsonDecode(post.body) as Map<String, Object?>;
      expect(body['model'], 'm/x');
      final messages = body['messages'] as List<Object?>;
      expect(messages, hasLength(5));
      expect((messages[0] as Map)['role'], 'system');
      expect((messages[0] as Map)['content'], 'SYSTEM');
      expect((messages[1] as Map)['content'], contains('CTX'));
      expect((messages[2] as Map)['role'], 'user');
      expect((messages[2] as Map)['content'], 'earlier question');
      expect((messages[3] as Map)['role'], 'assistant');
      expect((messages[3] as Map)['content'], 'earlier answer');
      // The real user message is appended after history.
      final last = messages.last as Map;
      expect(last['role'], 'user');
      expect(last['content'], 'How was my week?');
    });

    test('request body never contains notes or food names', () async {
      // Real context built from an input seeded with secret markers.
      const foodSecret = 'SECRETFOODNAME';
      const txnSecret = 'SECRETTXNNOTE';
      const planSecret = 'SECRETPLANNOTE';
      final input = InsightsInput(
        today: '2026-03-11',
        foodEntries: const [
          FoodEntryInfo(
            day: '2026-03-10',
            meal: 'lunch',
            name: foodSecret,
            kcal: 500,
          ),
        ],
        transactions: const [
          TransactionInfo(
            day: '2026-03-10',
            amountPaisa: 100,
            kind: 'expense',
            categoryId: 1,
            note: txnSecret,
          ),
        ],
        categoryNames: const {1: 'Food'},
        planEvents: const [
          PlanEventInfo(
            id: 1,
            name: 'Study group',
            kind: 'class',
            day: '2026-03-10',
            startMinute: 600,
            endMinute: 660,
            note: planSecret,
          ),
        ],
      );
      final snapshot = computeInsights(input, InsightsPeriod.week);
      final context = coachContext(snapshot);
      expect(context, isNot(contains(foodSecret)));
      expect(context, isNot(contains(txnSecret)));

      final transport = FakeCoachTransport();
      await clientFor(transport).send(
        request(context: context),
      );
      final body = transport.posts.single.body;
      expect(body, isNot(contains(foodSecret)));
      expect(body, isNot(contains(txnSecret)));
      expect(body, isNot(contains(planSecret)));
      expect(body, contains('Orbit Insights'));
    });

    test('throws CoachNoKeyException when no key is stored', () async {
      final transport = FakeCoachTransport();
      await expectLater(
        clientFor(transport, key: null).send(request()),
        throwsA(isA<CoachNoKeyException>()),
      );
      await expectLater(
        clientFor(transport, key: '   ').send(request()),
        throwsA(isA<CoachNoKeyException>()),
      );
      expect(transport.posts, isEmpty);
    });

    test('401 maps to CoachAuthException', () async {
      final transport = FakeCoachTransport()
        ..postQueue.add(coachJsonResponse(401));
      await expectLater(
        clientFor(transport).send(request()),
        throwsA(isA<CoachAuthException>()),
      );
    });

    for (final status in [402, 429]) {
      test('$status maps to CoachLimitException', () async {
        final transport = FakeCoachTransport()
          ..postQueue.add(coachJsonResponse(status));
        await expectLater(
          clientFor(transport).send(request()),
          throwsA(isA<CoachLimitException>()),
        );
      });
    }

    for (final status in [500, 502, 503]) {
      test('$status maps to CoachUnavailableException', () async {
        final transport = FakeCoachTransport()
          ..postQueue.add(coachJsonResponse(status));
        await expectLater(
          clientFor(transport).send(request()),
          throwsA(isA<CoachUnavailableException>()),
        );
      });
    }

    test('other non-200 maps to generic CoachException', () async {
      final transport = FakeCoachTransport()
        ..postQueue.add(coachJsonResponse(400, '{"error":"bad"}'));
      await expectLater(
        clientFor(transport).send(request()),
        throwsA(isA<CoachExceptionGeneric>()),
      );
    });

    test('malformed JSON maps to generic CoachException', () async {
      final transport = FakeCoachTransport()
        ..postQueue.add(coachJsonResponse(200, 'not json'));
      await expectLater(
        clientFor(transport).send(request()),
        throwsA(isA<CoachExceptionGeneric>()),
      );
    });

    test('empty reply text maps to generic CoachException', () async {
      final transport = FakeCoachTransport()
        ..postQueue.add(
          coachJsonResponse(200, '{"choices":[{"message":{"content":"  "}}]}'),
        );
      await expectLater(
        clientFor(transport).send(request()),
        throwsA(isA<CoachExceptionGeneric>()),
      );
    });

    test('transport network errors propagate typed', () async {
      final transport = FakeCoachTransport()
        ..postQueue.add(const CoachOfflineException());
      await expectLater(
        clientFor(transport).send(request()),
        throwsA(isA<CoachOfflineException>()),
      );
      final t2 = FakeCoachTransport()..postQueue.add(const CoachTimeoutException());
      await expectLater(
        clientFor(t2).send(request()),
        throwsA(isA<CoachTimeoutException>()),
      );
    });

    test('error messages never contain the key', () async {
      final transport = FakeCoachTransport()..postQueue.add(coachJsonResponse(401));
      try {
        await clientFor(transport).send(request());
        fail('expected throw');
      } on CoachException catch (error) {
        expect(error.message, isNot(contains(testKey)));
        expect(error.toString(), isNot(contains(testKey)));
      }
    });
  });

  group('coachSocketError', () {
    test('EACCES/EPERM maps to CoachBlockedException with errno detail', () {
      // What Android throws in a release build without INTERNET permission.
      final denied = coachSocketError(
        SocketException(
          'Failed host lookup',
          osError: OSError('Permission denied', 13),
        ),
      );
      expect(denied, isA<CoachBlockedException>());
      expect(denied.details, contains('errno=13'));
      expect(denied.details, isNot(contains('openrouter')));

      final eperm = coachSocketError(
        SocketException('x', osError: OSError('Operation not permitted', 1)),
      );
      expect(eperm, isA<CoachBlockedException>());
    });

    test('message-only permission denied also maps to blocked', () {
      final error = coachSocketError(
        const SocketException('Permission denied'),
      );
      expect(error, isA<CoachBlockedException>());
    });

    test('DNS failure maps to offline with dns detail', () {
      final error = coachSocketError(
        const SocketException("Failed host lookup: 'openrouter.ai'"),
      );
      expect(error, isA<CoachOfflineException>());
      expect(error.details, 'dns lookup failed');
    });

    test('no route maps to offline with errno detail', () {
      final error = coachSocketError(
        SocketException(
          'Network is unreachable',
          osError: OSError('Network is unreachable', 101),
        ),
      );
      expect(error, isA<CoachOfflineException>());
      expect(error.details, contains('errno=101'));
    });

    test('unknown socket error maps to offline', () {
      final error = coachSocketError(
        SocketException('Connection reset', osError: OSError('reset', 104)),
      );
      expect(error, isA<CoachOfflineException>());
      expect(error.details, contains('errno=104'));
    });

    test('details never contain the key', () {
      final error = coachSocketError(
        SocketException(
          'Failed host lookup: $testKey',
          osError: OSError('Permission denied', 13),
        ),
      );
      expect(error.details, isNot(contains(testKey)));
      expect(error.message, isNot(contains(testKey)));
    });
  });

  group('testConnection', () {
    test('200 succeeds', () async {
      final transport = FakeCoachTransport()
        ..getQueue.add(coachJsonResponse(200, '{"data":{"label":"key"}}'));
      await clientFor(transport).testConnection();
      expect(transport.gets.single.uri.toString(),
          'https://openrouter.ai/api/v1/key');
      expect(transport.gets.single.headers['Authorization'],
          'Bearer $testKey');
    });

    test('401 maps to CoachAuthException', () async {
      final transport = FakeCoachTransport()..getQueue.add(coachJsonResponse(401));
      await expectLater(
        clientFor(transport).testConnection(),
        throwsA(isA<CoachAuthException>()),
      );
    });
  });

  group('fetchFreeModels', () {
    test('keeps only zero prompt+completion price models', () async {
      final transport = FakeCoachTransport()
        ..getQueue.add(
          coachJsonResponse(200, jsonEncode({
            'data': [
              {
                'id': 'free/b',
                'pricing': {'prompt': '0', 'completion': '0'},
              },
              {
                'id': 'paid/a',
                'pricing': {'prompt': '0.000001', 'completion': '0'},
              },
              {
                'id': 'free/a',
                'pricing': {'prompt': '0', 'completion': '0'},
              },
              {'id': 'no-pricing'},
            ],
          })),
        );
      final models = await clientFor(transport).fetchFreeModels();
      expect(models, ['free/a', 'free/b']);
    });
  });

  group('system prompt', () {
    test('lists every registered card id with its keys', () {
      expect(coachCardRegistry, isNotEmpty);
      for (final entry in coachCardRegistry) {
        expect(
          coachSystemPrompt,
          contains(coachCardTagSyntax(entry)),
          reason: entry.id.tag,
        );
        expect(coachSystemPrompt, contains(entry.prompt), reason: entry.id.tag);
      }
      // Parameterized cards document their keys in the tag line.
      expect(coachSystemPrompt, contains('days=30|90'));
      expect(coachSystemPrompt, contains('habit=name'));
      expect(coachSystemPrompt, contains('schedule=keep|change'));
    });

    test('caps cards, forbids duplicating their numbers, keeps the rules', () {
      expect(coachSystemPrompt, contains('Use at most 2 cards'));
      expect(
        coachSystemPrompt,
        contains('never write numbers that the card already shows'),
      );
      // Every existing rule survives the addition.
      expect(coachSystemPrompt, contains('Use ONLY the Orbit data'));
      expect(coachSystemPrompt, contains('not a doctor'));
      expect(coachSystemPrompt, contains('90 words'));
      expect(coachSystemPrompt, contains('plain text only'));
    });
  });

  // Live smoke test — runs ONLY when ORBIT_TEST_OPENROUTER_KEY is set in
  // the environment. The value is read into memory for this one call and
  // never written anywhere.
  test(
    'live: testConnection against OpenRouter',
    () async {
      final key = Platform.environment['ORBIT_TEST_OPENROUTER_KEY'];
      if (key == null || key.isEmpty) return;
      final client = OpenRouterCoachClient(
        readKey: () async => key,
        timeout: const Duration(seconds: 20),
      );
      await client.testConnection();
    },
    skip: Platform.environment['ORBIT_TEST_OPENROUTER_KEY'] == null
        ? 'ORBIT_TEST_OPENROUTER_KEY not set'
        : false,
  );
}
