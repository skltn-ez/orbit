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
import 'package:orbit/core/widgets/nav_bar.dart';
import 'package:orbit/features/fuel/ui/fuel_screen.dart';
import 'package:orbit/features/fuel/data/fuel_repository.dart';
import 'package:orbit/features/habits/data/habit_repository.dart';
import 'package:orbit/features/habits/ui/habit_log_sheet.dart';
import '../helpers/orbit_test_harness.dart';

/// Sheets must open ABOVE the floating OrbitNavBar (root navigator), the
/// nav bar must hide while the keyboard is open, and Save must stay
/// hittable in both cases.
///
/// Fixed instant: 2026-03-10 18:16 UTC = 2026-03-11 00:01 NPT (Wednesday).
void main() {
  // Animations off by default: final values on the first frame, nothing
  // left ticking (test/helpers/orbit_test_harness.dart).
  setUp(useOrbitReducedMotion);
  final fixedInstant = DateTime.utc(2026, 3, 10, 18, 16);

  late AppDatabase db;
  late ProviderContainer container;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(() => fixedInstant),
      ],
    );
    addTearDown(container.dispose);
  });

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => fixedInstant),
        ],
        child: OrbitApp(router: buildOrbitRouter()),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> goToTab(WidgetTester tester, String label) async {
    await tester.tap(
      find.descendant(
        of: find.byType(OrbitNavBar),
        matching: find.text(label),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Unmount + flush drift timers + close the DB for real (DECISIONS #19).
  Future<void> disposeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await tester.runAsync(() => db.close());
  }

  testWidgets('food entry sheet: Save hittable above the nav bar', (
    tester,
  ) async {
    await pumpApp(tester);
    await goToTab(tester, 'Fuel');
    await tester.tap(find.byIcon(LucideIcons.plus));
    await tester.pumpAndSettle();
    expect(find.text('Log food'), findsOneWidget);
    // The bar stays mounted behind the modal; the sheet is on top of it.
    expect(find.byType(OrbitNavBar), findsOneWidget);
    // warnIfMissed (default) fails if the nav bar covered this button.
    await tester.tap(find.text('Add to dinner'));
    await tester.pumpAndSettle();
    await disposeApp(tester);
  });

  testWidgets('weight sheet: Save hittable above the nav bar', (tester) async {
    await pumpApp(tester);
    await goToTab(tester, 'Fuel');
    await tester.tap(find.text('Log weight'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('weight-kg')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('weight-kg')), '72.4');
    await tester.tap(find.text('Save weight'));
    await tester.pumpAndSettle();
    expect(find.text('72.4 kg'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('kcal target sheet: Save hittable above the nav bar', (
    tester,
  ) async {
    await pumpApp(tester);
    await goToTab(tester, 'Fuel');
    await tester.tap(find.text('Set target'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('kcal-target')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('kcal-target')), '2000');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Edit target'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('habit log sheet: Save hittable above the nav bar', (
    tester,
  ) async {
    await container
        .read(habitRepositoryProvider)
        .createHabit(
          name: 'Stretch',
          kind: 'duration',
          target: 30,
          unit: 'min',
        );
    await pumpApp(tester);
    // Today is the default tab; the card's tick opens the log sheet.
    final action = find.byKey(const Key('habit-card-tick-1'));
    await tester.ensureVisible(action);
    await tester.pumpAndSettle();
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(find.text('Stretch'), findsWidgets);
    await tester.enterText(
      find.descendant(
        of: find.byType(HabitLogSheet),
        matching: find.byType(TextField),
      ),
      '20',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final logs = await db.select(db.habitLogs).get();
    expect(logs.single.value, 20);
    await disposeApp(tester);
  });

  testWidgets('keyboard open: nav bar hides and sheet Save stays hittable', (
    tester,
  ) async {
    await pumpApp(tester);
    await goToTab(tester, 'Fuel');

    // Simulate the keyboard opening: the nav bar must disappear.
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.reset);
    await tester.pumpAndSettle();
    expect(find.byType(OrbitNavBar), findsNothing);

    await tester.tap(find.byIcon(LucideIcons.plus));
    await tester.pumpAndSettle();
    expect(find.text('Log food'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('food-name')), 'Poha');
    await tester.enterText(find.byKey(const Key('food-kcal')), '350');
    await tester.tap(find.text('Add to dinner'));
    await tester.pumpAndSettle();

    final entries = await db.select(db.foodEntries).get();
    expect(entries, hasLength(1));
    expect(entries.single.name, 'Poha');
    expect(entries.single.kcal, 350);
    await disposeApp(tester);
  });

  testWidgets('editing a food entry clears a blanked macro field', (
    tester,
  ) async {
    final fuel = container.read(fuelRepositoryProvider);
    final id = await fuel.addFoodEntry(
      day: '2026-03-11',
      meal: 'lunch',
      name: 'Dal bhat',
      kcal: 650,
      proteinG: 25,
      carbsG: 80,
      fatG: 20,
    );
    await pumpApp(tester);
    await goToTab(tester, 'Fuel');

    // The lunch row sits below the fold; the list builds lazily, so scroll
    // the Fuel list to it first.
    await tester.drag(
      find.descendant(
        of: find.byType(FuelScreen),
        matching: find.byType(ListView),
      ),
      const Offset(0, -400),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dal bhat'));
    await tester.pumpAndSettle();
    expect(find.text('Edit food'), findsOneWidget);

    // Blank the protein field; carbs/fat keep their values.
    await tester.enterText(find.byKey(const Key('food-protein')), '');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final entry = await (db.select(
      db.foodEntries,
    )..where((t) => t.id.equals(id))).getSingle();
    expect(entry.proteinG, isNull);
    expect(entry.carbsG, 80);
    expect(entry.fatG, 20);
    await disposeApp(tester);
  });
}
