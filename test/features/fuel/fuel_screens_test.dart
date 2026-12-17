import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:orbit/app/orbit_app.dart';
import 'package:orbit/app/router.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/core/widgets/add_fab.dart';
import 'package:orbit/core/widgets/animated_progress_bar.dart';
import 'package:orbit/core/widgets/nav_bar.dart';
import 'package:orbit/features/fuel/data/fuel_repository.dart';
import 'package:orbit/features/fuel/ui/fuel_screen.dart';
import 'package:orbit/features/fuel/ui/weight_chart.dart';
import 'package:orbit/features/fuel/ui/weight_screen.dart';
import 'package:orbit/features/profile/data/profile_repository.dart';
import 'package:orbit/features/settings/ui/settings_screen.dart';
import '../../helpers/orbit_test_harness.dart';

/// Fixed instant: 2026-03-10 18:16 UTC = 2026-03-11 00:01 NPT (Wednesday).
void main() {
  // Animations off by default: final values on the first frame, nothing
  // left ticking (test/helpers/orbit_test_harness.dart).
  setUp(useOrbitReducedMotion);
  final fixedInstant = DateTime.utc(2026, 3, 10, 18, 16);
  const today = '2026-03-11';

  late AppDatabase db;
  late FuelRepository fuel;
  late ProfileRepository profile;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(() => fixedInstant),
      ],
    );
    fuel = container.read(fuelRepositoryProvider);
    profile = container.read(profileRepositoryProvider);
    addTearDown(container.dispose);
  });

  List<Override> overrides() => [
    appDatabaseProvider.overrideWithValue(db),
    clockProvider.overrideWithValue(() => fixedInstant),
  ];

  Widget app(Widget home) =>
      ProviderScope(overrides: overrides(), child: MaterialApp(home: home));

  Future<void> pumpFuel(WidgetTester tester) async {
    // FuelScreen has no Scaffold of its own (the shell provides one in the
    // app); wrap it so SnackBars have somewhere to present.
    await tester.pumpWidget(
      app(Scaffold(body: const FuelScreen())),
    );
    await tester.pumpAndSettle();
  }

  /// Unmount + flush drift timers + close the DB for real (DECISIONS #19).
  Future<void> disposeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await tester.runAsync(() => db.close());
  }

  Future<void> openAddSheet(WidgetTester tester) async {
    // The FAB's plus; the meal Add rows carry their own plus icons.
    await tester.tap(
      find.descendant(
        of: find.byType(AddFab),
        matching: find.byIcon(LucideIcons.plus),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Log food'), findsOneWidget);
  }

  Future<void> fillAndSave(
    WidgetTester tester, {
    required String name,
    required String kcal,
  }) async {
    await tester.enterText(find.byKey(const Key('food-name')), name);
    await tester.enterText(find.byKey(const Key('food-kcal')), kcal);
    await tester.tap(find.text('Add to dinner'));
    await tester.pumpAndSettle();
  }

  /// Meal cards sit below the fold and the list builds lazily: scroll so
  /// the meal rows are built. Scrolling also drops the hero from the tree.
  Future<void> revealMeals(WidgetTester tester) async {
    await tester.drag(find.byType(ListView).first, const Offset(0, -600));
    await tester.pumpAndSettle();
  }

  group('kcal card', () {
    testWidgets('empty day + no-target prompt', (tester) async {
      await pumpFuel(tester);
      expect(find.text('No food logged for this day.'), findsOneWidget);
      expect(
        find.text('Set a daily calorie target to see what is left.'),
        findsOneWidget,
      );
      expect(find.text('Set target'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('add food updates eaten and remaining', (tester) async {
      await profile.saveProfile(kcalTarget: 2000);
      await pumpFuel(tester);

      await openAddSheet(tester);
      await fillAndSave(tester, name: 'Poha', kcal: '350');

      expect(find.text('1,650 kcal left'), findsOneWidget);
      await revealMeals(tester);
      expect(find.text('Poha'), findsOneWidget);
      expect(find.text('350 kcal'), findsOneWidget); // meal total
      await disposeApp(tester);
    });

    testWidgets('over target shows "over"', (tester) async {
      await profile.saveProfile(kcalTarget: 500);
      await pumpFuel(tester);
      await openAddSheet(tester);
      await fillAndSave(tester, name: 'Feast', kcal: '600');
      expect(find.text('100 kcal over'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('recent chip refills the form for one-tap re-add', (
      tester,
    ) async {
      await pumpFuel(tester);
      await openAddSheet(tester);
      await fillAndSave(tester, name: 'Poha', kcal: '350');

      await openAddSheet(tester);
      await tester.tap(find.textContaining('Poha'));
      await tester.pump();
      await tester.tap(find.text('Add to dinner'));
      await tester.pumpAndSettle();

      final entries = await db.select(db.foodEntries).get();
      expect(entries, hasLength(2));
      expect(entries.every((e) => e.name == 'Poha' && e.kcal == 350), isTrue);
      await disposeApp(tester);
    });

    testWidgets('delete shows undo snackbar that restores the entry', (
      tester,
    ) async {
      await pumpFuel(tester);
      await openAddSheet(tester);
      await fillAndSave(tester, name: 'Chips', kcal: '300');
      await revealMeals(tester);
      expect(find.text('Chips'), findsOneWidget);

      // The hero is taller now: bring the row above the nav bar first.
      await tester.ensureVisible(find.byIcon(LucideIcons.trash2));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(LucideIcons.trash2));
      await tester.pumpAndSettle();
      expect(find.text('Chips'), findsNothing);
      expect(find.text('Undo'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(find.text('Chips'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('day nav: past day is empty, forward returns to today', (
      tester,
    ) async {
      await pumpFuel(tester);
      await openAddSheet(tester);
      await fillAndSave(tester, name: 'Poha', kcal: '350');

      await tester.tap(find.byKey(const Key('day-prev')));
      await tester.pumpAndSettle();
      expect(find.text('Tuesday, 10 Mar'), findsOneWidget);
      expect(find.text('No food logged for this day.'), findsOneWidget);

      await tester.tap(find.byKey(const Key('day-next')));
      await tester.pumpAndSettle();
      expect(find.text('Wednesday, 11 Mar'), findsOneWidget);
      await revealMeals(tester);
      expect(find.text('Poha'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('food validation rejects bad kcal', (tester) async {
      await pumpFuel(tester);
      await openAddSheet(tester);
      await tester.enterText(find.byKey(const Key('food-name')), 'X');
      await tester.enterText(find.byKey(const Key('food-kcal')), '99999');
      await tester.tap(find.text('Add to dinner'));
      await tester.pumpAndSettle();
      expect(find.textContaining('1–5000'), findsOneWidget);
      expect(find.text('Log food'), findsOneWidget); // sheet still open
      await disposeApp(tester);
    });
  });

  group('restyle states', () {
    testWidgets('hero: on target within 10%, ring shows percent', (
      tester,
    ) async {
      await profile.saveProfile(kcalTarget: 2000);
      await fuel.addFoodEntry(day: today, meal: 'lunch', name: 'A', kcal: 1900);
      await pumpFuel(tester);

      expect(find.text('On target'), findsWidgets); // status + macro tile
      expect(find.text('95%'), findsOneWidget);
      expect(find.text('/ 2,000 kcal'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('hero: left and macro totals from logged entries', (
      tester,
    ) async {
      await profile.saveProfile(kcalTarget: 2000);
      await fuel.addFoodEntry(
        day: today,
        meal: 'breakfast',
        name: 'Poha',
        kcal: 420,
        proteinG: 12,
        carbsG: 62,
        fatG: 14,
      );
      await fuel.addFoodEntry(
        day: today,
        meal: 'lunch',
        name: 'Dal',
        kcal: 610,
        proteinG: 38,
        carbsG: 78.5,
        fatG: 16,
      );
      await pumpFuel(tester);

      expect(find.text('1,030 kcal'), findsNothing); // no such label
      expect(find.text('970 kcal left'), findsOneWidget);
      expect(find.text('50 g / 100 g'), findsNothing); // no protein target set
      expect(find.text('50 g'), findsOneWidget); // protein total
      expect(find.text('140.5 g'), findsOneWidget); // carbs
      expect(find.text('30 g'), findsOneWidget); // fat
      await disposeApp(tester);
    });

    testWidgets('hero: a stored protein target never shows a goal or bar', (
      tester,
    ) async {
      await profile.saveProfile(kcalTarget: 2000, proteinTargetG: 100);
      await fuel.addFoodEntry(
        day: today,
        meal: 'lunch',
        name: 'Dal',
        kcal: 610,
        proteinG: 38,
      );
      await pumpFuel(tester);

      // Grams eaten only — no "/ 100 g" and no progress fraction
      // (QUESTIONS #16).
      expect(find.text('38 g'), findsWidgets);
      expect(find.textContaining('/ 100 g'), findsNothing);
      expect(find.byType(AnimatedProgressBar), findsNothing);
      await disposeApp(tester);
    });

    testWidgets('meal Add row opens the food sheet', (tester) async {
      await pumpFuel(tester);
      await revealMeals(tester);
      await tester.tap(find.text('Add dinner'));
      await tester.pumpAndSettle();
      expect(find.text('Log food'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('meal Add row is at least 48 px tall', (tester) async {
      await pumpFuel(tester);
      await revealMeals(tester);
      final size = tester.getSize(
        find.ancestor(
          of: find.text('Add dinner'),
          matching: find.byType(InkWell),
        ).first,
      );
      expect(size.height, greaterThanOrEqualTo(48));
      await disposeApp(tester);
    });
  });

  group('7-day strip', () {
    Color cellColor(WidgetTester tester, int i) {
      final box = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: find.byKey(Key('strip-cell-$i')),
              matching: find.byType(DecoratedBox),
            )
            .last, // innermost: the coloured bar (ringed cell wraps it)
      );
      return (box.decoration as ShapeDecoration).color!;
    }

    testWidgets('on target done, off target surface2, empty line', (
      tester,
    ) async {
      await profile.saveProfile(kcalTarget: 2000);
      // Today on target (within 10%), yesterday off target, rest empty.
      await fuel.addFoodEntry(
        day: today,
        meal: 'lunch',
        name: 'Dal',
        kcal: 1900,
      );
      await fuel.addFoodEntry(
        day: '2026-03-10',
        meal: 'lunch',
        name: 'Snack',
        kcal: 500,
      );
      await pumpFuel(tester);

      expect(cellColor(tester, 6), const Color(0xFFF4F4F5)); // done
      expect(cellColor(tester, 5), const Color(0xFF26262B)); // surface2
      expect(cellColor(tester, 4), const Color(0xFF2A2A30)); // line
      expect(find.bySemanticsLabel('Last 7 days on target'), findsOneWidget);
      await disposeApp(tester);
    });
  });

  group('weight', () {
    /// Pumps the full app and switches to the Fuel tab via the nav bar.
    Future<void> pumpAppOnFuel(WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides(),
          child: OrbitApp(router: buildOrbitRouter()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(OrbitNavBar),
          matching: find.text('Fuel'),
        ),
      );
      await tester.pumpAndSettle();
      // The hero is taller now: scroll the weight card above the nav bar.
      await tester.drag(find.byType(ListView).first, const Offset(0, -300));
      await tester.pumpAndSettle();
    }

    testWidgets('log weight via card, then replace same day on history', (
      tester,
    ) async {
      await pumpAppOnFuel(tester);
      expect(find.text('Log weight'), findsOneWidget);

      await tester.tap(find.text('Log weight'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('weight-kg')), '72.4');
      await tester.tap(find.text('Save weight'));
      await tester.pumpAndSettle();
      expect(find.text('72.4 kg'), findsOneWidget);

      // Open weight history via the card, edit the row.
      await tester.tap(find.text('72.4 kg'));
      await tester.pumpAndSettle();
      expect(find.text('Weight'), findsWidgets);
      // History shows the latest value in the hero too: tap the entry row.
      await tester.tap(find.text('72.4 kg').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('weight-kg')), '72.1');
      await tester.tap(find.text('Save weight'));
      await tester.pumpAndSettle();

      final rows = await db.select(db.weightEntries).get();
      expect(rows, hasLength(1));
      expect(rows.single.weightGrams, 72100);
      await disposeApp(tester);
    });

    testWidgets('weight validation rejects out-of-range kg', (tester) async {
      await pumpAppOnFuel(tester);
      await tester.tap(find.text('Log weight'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('weight-kg')), '15');
      await tester.tap(find.text('Save weight'));
      await tester.pumpAndSettle();
      expect(find.textContaining('between 20 and 300'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('weight card tap opens weight history', (tester) async {
      await pumpAppOnFuel(tester);
      await tester.tap(find.text('Weight').first);
      await tester.pumpAndSettle();
      expect(find.text('Last 30 days'), findsOneWidget);
      await disposeApp(tester);
    });
  });

  group('weight history screen', () {
    testWidgets('renders chart with 0, 1 and many points', (tester) async {
      await tester.pumpWidget(app(const WeightScreen()));
      await tester.pumpAndSettle();
      expect(find.text('No weigh-ins in this range.'), findsOneWidget);
      expect(find.byType(WeightChart), findsNothing);

      await fuel.upsertWeightEntry(day: today, weightGrams: 70000);
      await tester.pumpAndSettle();
      expect(find.byType(WeightChart), findsOneWidget);

      for (var i = 1; i <= 10; i++) {
        await fuel.upsertWeightEntry(
          day: '2026-03-${(11 - i).toString().padLeft(2, '0')}',
          weightGrams: 70000 + i * 100,
        );
      }
      await tester.pumpAndSettle();
      expect(find.byType(WeightChart), findsOneWidget);
      expect(find.text('70.0 kg'), findsWidgets);
      await disposeApp(tester);
    });
  });

  group('history filters and layout', () {
    /// 320 px wide, 1.3x text. Overflow fails a test on its own.
    Future<void> pumpAt320(WidgetTester tester, Widget home) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides(),
          child: MaterialApp(
            home: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: const TextScaler.linear(1.3),
                ),
                child: home,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('30 / 90 / All change the range', (tester) async {
      await fuel.upsertWeightEntry(day: today, weightGrams: 70000);
      await fuel.upsertWeightEntry(day: '2026-03-01', weightGrams: 71000);
      await fuel.upsertWeightEntry(day: '2025-12-01', weightGrams: 80000);
      await tester.pumpWidget(app(const WeightScreen()));
      await tester.pumpAndSettle();

      // 30 days: the December weigh-in is outside the window.
      expect(find.text('Low 70.0 kg'), findsOneWidget);
      expect(find.text('High 71.0 kg'), findsOneWidget);

      await tester.tap(find.text('90 days'));
      await tester.pumpAndSettle();
      expect(find.text('Last 90 days'), findsOneWidget);
      expect(find.text('High 71.0 kg'), findsOneWidget);

      await tester.tap(find.text('All'));
      await tester.pumpAndSettle();
      expect(find.text('All time'), findsOneWidget);
      expect(find.text('High 80.0 kg'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('history chart draws the 7-day average legend', (
      tester,
    ) async {
      await fuel.upsertWeightEntry(day: today, weightGrams: 70000);
      await tester.pumpWidget(app(const WeightScreen()));
      await tester.pumpAndSettle();
      expect(find.text('7-day average'), findsOneWidget);
      expect(find.text('Daily'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('fuel tab fits 320 px at 1.3x text', (tester) async {
      await profile.saveProfile(kcalTarget: 2000);
      await fuel.addFoodEntry(
        day: today,
        meal: 'breakfast',
        name: 'Poha with peanuts and extra spice',
        kcal: 420,
        proteinG: 12,
        carbsG: 62,
        fatG: 14,
      );
      await fuel.upsertWeightEntry(day: today, weightGrams: 55000);
      await pumpAt320(tester, const Scaffold(body: FuelScreen()));
      await tester.drag(find.byType(ListView).first, const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await disposeApp(tester);
    });

    testWidgets('weight history fits 320 px at 1.3x text', (tester) async {
      await fuel.upsertWeightEntry(day: today, weightGrams: 55000);
      await fuel.upsertWeightEntry(day: '2026-03-10', weightGrams: 55200);
      await pumpAt320(tester, const WeightScreen());
      expect(find.text('Weight'), findsWidgets);
      expect(tester.takeException(), isNull);
      await disposeApp(tester);
    });
  });

  group('settings target', () {
    testWidgets('kcal target set in Settings updates the Fuel card', (
      tester,
    ) async {
      await tester.pumpWidget(app(const SettingsScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Not set'), findsNothing);
      expect(
        find.byKey(const Key('settings-row-value-Fuel')),
        findsNothing,
      );

      await tester.tap(find.text('Fuel'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('kcal-target')), '2000');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      await tester.pumpWidget(app(const FuelScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Set target'), findsNothing);
      expect(find.text('Edit target'), findsOneWidget);
      expect(find.textContaining('2,000'), findsWidgets);
      await disposeApp(tester);
    });
  });
}
