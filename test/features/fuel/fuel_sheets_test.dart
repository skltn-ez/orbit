import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/features/fuel/data/fuel_repository.dart';
import 'package:orbit/features/fuel/ui/fuel_screen.dart';
import 'package:orbit/features/fuel/ui/food_entry_sheet.dart';
import 'package:orbit/features/fuel/ui/kcal_target_sheet.dart';
import 'package:orbit/features/fuel/ui/weight_sheet.dart';
import 'package:orbit/features/profile/data/profile_repository.dart';
import '../../helpers/orbit_test_harness.dart';

/// Fixed instant: 2026-03-10 18:16 UTC = 2026-03-11 00:01 NPT (Wednesday).
void main() {
  // Animations off: final values on the first frame, nothing left ticking.
  setUp(useOrbitReducedMotion);

  final fixedInstant = DateTime.utc(2026, 3, 10, 18, 16);
  const today = '2026-03-11';
  const yesterday = '2026-03-10';

  late AppDatabase db;
  late FuelRepository fuel;
  late ProfileRepository profile;

  List<Override> overrides() => [
    appDatabaseProvider.overrideWithValue(db),
    clockProvider.overrideWithValue(() => fixedInstant),
  ];

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
    final container = ProviderContainer(overrides: overrides());
    fuel = container.read(fuelRepositoryProvider);
    profile = container.read(profileRepositoryProvider);
    addTearDown(container.dispose);
  });

  /// A host page with one button that opens [opener]; the sheet is opened
  /// by tapping 'open' so it sits on a real route like in the app.
  Future<void> pumpHost(
    WidgetTester tester, {
    required void Function(BuildContext) opener,
    Widget? page,
    double textScale = 1,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides(),
        child: MaterialApp(
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(textScale)),
              child:
                  page ??
                  Scaffold(
                    body: Center(
                      child: TextButton(
                        onPressed: () => opener(context),
                        child: const Text('open'),
                      ),
                    ),
                  ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  /// Unmount + flush drift timers + close the DB for real (DECISIONS #21).
  Future<void> disposeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await tester.runAsync(() => db.close());
  }

  /// The stepper button with this semantics label (Semantics wrapper).
  Finder stepper(String label) => find.byWidgetPredicate(
    (w) => w is Semantics && w.properties.label == label,
  );

  /// Phone-sized surface at 320 px, 1.3x text, with the keyboard open.
  void useSmallScreenWithKeyboard(WidgetTester tester) {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.reset);
  }

  group('log food sheet', () {
    testWidgets('meal changes the CTA label', (tester) async {
      await pumpHost(
        tester,
        opener: (c) => FoodEntrySheet.show(c, day: today, meal: 'breakfast'),
      );
      expect(find.text('Log food'), findsOneWidget);
      expect(find.text('Add to breakfast'), findsOneWidget);

      await tester.tap(find.text('Snack'));
      await tester.pump();
      expect(find.text('Add to snack'), findsOneWidget);
      expect(find.text('Add to breakfast'), findsNothing);

      await tester.tap(find.text('Lunch'));
      await tester.pump();
      expect(find.text('Add to lunch'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('no meal argument preselects dinner', (tester) async {
      await pumpHost(tester, opener: (c) => FoodEntrySheet.show(c, day: today));
      expect(find.text('Add to dinner'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('meal card Add row preselects its meal', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides(),
          child: const MaterialApp(home: Scaffold(body: FuelScreen())),
        ),
      );
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView).first, const Offset(0, -600));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Add lunch'));
      await tester.pumpAndSettle();
      expect(find.text('Add to lunch'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('macros are collapsed until opened', (tester) async {
      await pumpHost(tester, opener: (c) => FoodEntrySheet.show(c, day: today));
      expect(find.byKey(const Key('food-protein')), findsNothing);
      await tester.tap(
        find.ancestor(
          of: find.text('Macros (optional)'),
          matching: find.byType(InkWell),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('food-protein')), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('keyboard open at 320 px and 1.3x lays out cleanly', (
      tester,
    ) async {
      useSmallScreenWithKeyboard(tester);
      await pumpHost(
        tester,
        textScale: 1.3,
        opener: (c) => FoodEntrySheet.show(c, day: today, meal: 'dinner'),
      );
      await tester.tap(
        find.ancestor(
          of: find.text('Macros (optional)'),
          matching: find.byType(InkWell),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Add to dinner'), findsOneWidget);
      await disposeApp(tester);
    });
  });

  group('log weight sheet', () {
    testWidgets('steppers move by 0.1 kg and save grams', (tester) async {
      await fuel.upsertWeightEntry(day: today, weightGrams: 72400);
      await pumpHost(
        tester,
        opener: (c) => WeightSheet.show(c, day: today, existingGrams: 72400),
      );
      TextEditingController field() => tester
          .widget<TextField>(find.byKey(const Key('weight-kg')))
          .controller!;
      expect(field().text, '72.4');

      await tester.tap(stepper('Plus 0.1 kg'));
      await tester.pump();
      expect(field().text, '72.5');

      await tester.tap(stepper('Minus 0.1 kg'));
      await tester.pump();
      await tester.tap(stepper('Minus 0.1 kg'));
      await tester.pump();
      expect(field().text, '72.3');

      await tester.tap(find.text('Save weight'));
      await tester.pumpAndSettle();
      final rows = await db.select(db.weightEntries).get();
      expect(rows, hasLength(1));
      expect(rows.single.weightGrams, 72300);
      await disposeApp(tester);
    });

    testWidgets('yesterday and 7-day average tiles show provider values', (
      tester,
    ) async {
      await fuel.upsertWeightEntry(day: yesterday, weightGrams: 72800);
      await fuel.upsertWeightEntry(day: '2026-03-08', weightGrams: 72400);
      await pumpHost(tester, opener: (c) => WeightSheet.show(c, day: today));

      expect(find.text('72.8 kg'), findsOneWidget);
      expect(find.text('Yesterday'), findsOneWidget);
      // Days with an entry only: (72.8 + 72.4) / 2 = 72.6.
      expect(find.text('72.6 kg'), findsOneWidget);
      expect(find.text('7-day average'), findsOneWidget);
      expect(find.text('±0.0 kg since yesterday'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('keyboard open at 320 px and 1.3x lays out cleanly', (
      tester,
    ) async {
      useSmallScreenWithKeyboard(tester);
      await fuel.upsertWeightEntry(day: yesterday, weightGrams: 72800);
      await pumpHost(
        tester,
        textScale: 1.3,
        opener: (c) => WeightSheet.show(c, day: today),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Save weight'), findsOneWidget);
      await disposeApp(tester);
    });
  });

  group('kcal target sheet', () {
    testWidgets('keyboard open at 320 px and 1.3x lays out cleanly', (
      tester,
    ) async {
      useSmallScreenWithKeyboard(tester);
      await pumpHost(tester, textScale: 1.3, opener: KcalTargetSheet.show);
      expect(find.text('Daily calorie target'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await disposeApp(tester);
    });

    testWidgets('save writes the target and keeps the profile name', (
      tester,
    ) async {
      await profile.saveProfile(name: 'Sira', kcalTarget: 1800);
      await pumpHost(tester, opener: KcalTargetSheet.show);
      await tester.enterText(find.byKey(const Key('kcal-target')), '2100');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      final p = await profile.getProfile();
      expect(p?.kcalTarget, 2100);
      expect(p?.name, 'Sira');
      await disposeApp(tester);
    });
  });
}
