import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/core/theme/orbit_theme.dart';
import 'package:orbit/features/coach/domain/coach_card_tags.dart';
import 'package:orbit/features/coach/ui/coach_cards.dart';

/// Fixed instant: 2026-03-10 18:16 UTC = 2026-03-11 00:01 NPT (Wednesday).
final fixedInstant = DateTime.utc(2026, 3, 10, 18, 16);

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  /// Each card on a 280dp-wide column — the narrowest a reply bubble gets on
  /// a 360dp phone — with an empty database.
  Future<void> pumpCard(WidgetTester tester, CoachCardId card) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => fixedInstant),
          nowTickProvider.overrideWith((ref) => Stream.value(fixedInstant)),
        ],
        child: MaterialApp(
          theme: buildOrbitTheme(),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 280,
                child: SingleChildScrollView(
                  child: CoachCardTile(card: card),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    // No sleeps: a few frames for the providers to emit, then assert.
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  group('empty data', () {
    testWidgets('every card renders on 280dp without overflow', (tester) async {
      for (final card in CoachCardId.values) {
        await pumpCard(tester, card);
        expect(tester.takeException(), isNull, reason: card.tag);
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      await tester.runAsync(() => db.close());
      db = AppDatabase.test(NativeDatabase.memory());
    });

    testWidgets('the area cards say plainly that there is nothing yet', (
      tester,
    ) async {
      await pumpCard(tester, CoachCardId.habitsWeek);
      expect(find.text('No habits yet. Tap to add your first.'), findsOneWidget);

      await pumpCard(tester, CoachCardId.fuelToday);
      expect(find.text('Nothing logged yet. Tap to add food.'), findsOneWidget);

      await pumpCard(tester, CoachCardId.walletMonth);
      expect(find.text('Nothing spent this month yet.'), findsOneWidget);

      await pumpCard(tester, CoachCardId.budgetStatus);
      expect(find.text('No budget set for this month.'), findsOneWidget);

      await pumpCard(tester, CoachCardId.planToday);
      expect(find.text('Nothing left today'), findsOneWidget);

      await pumpCard(tester, CoachCardId.weightTrend);
      expect(find.text('No weigh-ins in the last 30 days.'), findsOneWidget);

      await pumpCard(tester, CoachCardId.nextExam);
      expect(find.text('No exam in the next 30 days.'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      await tester.runAsync(() => db.close());
      db = AppDatabase.test(NativeDatabase.memory());
    });
  });

  group('routes', () {
    test('each card opens the tab that owns its data', () {
      expect(CoachCardTile.routeOf(CoachCardId.habitsWeek), '/today');
      expect(CoachCardTile.routeOf(CoachCardId.fuelToday), '/fuel');
      expect(CoachCardTile.routeOf(CoachCardId.weightTrend), '/fuel/weight');
      expect(CoachCardTile.routeOf(CoachCardId.walletMonth), '/wallet');
      expect(CoachCardTile.routeOf(CoachCardId.budgetStatus), '/wallet');
      expect(CoachCardTile.routeOf(CoachCardId.planToday), '/plan');
      expect(CoachCardTile.routeOf(CoachCardId.nextExam), '/plan');
    });
  });
}
