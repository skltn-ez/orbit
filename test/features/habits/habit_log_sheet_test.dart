import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/features/habits/data/habit_repository.dart';
import 'package:orbit/features/habits/ui/habit_log_sheet.dart';

import '../../helpers/orbit_test_harness.dart';

/// Widget tests for the redesigned count/duration log sheet: slider,
/// steppers, chips, header and semantics — no TextField anywhere.
///
/// Fixed instant: 2026-03-10 18:16 UTC = 2026-03-11 00:01 NPT (Wednesday).
void main() {
  setUp(useOrbitReducedMotion);
  final fixedInstant = DateTime.utc(2026, 3, 10, 18, 16);
  const today = '2026-03-11';

  late AppDatabase db;
  late HabitRepository repo;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(() => fixedInstant),
      ],
    );
    repo = container.read(habitRepositoryProvider);
    addTearDown(container.dispose);
  });

  Future<Habit> seedHabit({
    String name = 'Water',
    String kind = 'count',
    int? target = 8,
    String? unit = 'glasses',
  }) async {
    final id = await repo.createHabit(
      name: name,
      kind: kind,
      target: target,
      unit: unit,
      scheduleMask: 127,
    );
    return (await repo.getHabits()).firstWhere((h) => h.id == id);
  }

  /// Pumps a tiny opener that pushes the sheet as a real route, so Save
  /// and Clear can pop it like they do in the app.
  Future<void> pumpSheet(
    WidgetTester tester,
    Habit habit, {
    String day = today,
    HabitLog? log,
    bool animationsEnabled = false,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => fixedInstant),
        ],
        child: orbitTestFrame(
          animationsEnabled: animationsEnabled,
          child: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => Scaffold(
                      body: HabitLogSheet(
                        habit: habit,
                        day: day,
                        existingLog: log,
                      ),
                    ),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  /// Unmount + flush drift timers + close the DB (DECISIONS #21). Must be
  /// the last call in every testWidgets.
  Future<void> disposeSheet(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await tester.runAsync(() => db.close());
  }

  SemanticsProperties sliderProps(WidgetTester tester) =>
      tester.widget<Semantics>(find.byKey(const Key('log-slider'))).properties;

  /// The leading integer of the slider's semantics value ("12 of 20 ...").
  int sliderValue(WidgetTester tester) =>
      int.parse(sliderProps(tester).value!.split(' ').first);

  CustomPainter sliderPainter(WidgetTester tester) => tester
      .widget<CustomPaint>(
        find.descendant(
          of: find.byKey(const Key('log-slider-track')),
          matching: find.byType(CustomPaint),
        ),
      )
      .painter!;

  group('header', () {
    testWidgets('shows glyph, name, Today and target — no TextField', (
      tester,
    ) async {
      final habit = await seedHabit();
      await pumpSheet(tester, habit);

      expect(find.text('Water'), findsOneWidget);
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('/ 8 glasses'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Cancel'), findsNothing);
      expect(find.byKey(const Key('log-sheet-close')), findsOneWidget);
      await disposeSheet(tester);
    });

    testWidgets('a non-today day reads "Sat 14 Mar", never a raw key', (
      tester,
    ) async {
      final habit = await seedHabit();
      // 2026-03-14 is a Saturday.
      await pumpSheet(tester, habit, day: '2026-03-14');

      expect(find.text('Sat 14 Mar'), findsOneWidget);
      expect(find.text('2026-03-14'), findsNothing);
      expect(find.text('Today'), findsNothing);
      await disposeSheet(tester);
    });
  });

  group('value controls', () {
    testWidgets('− / + buttons step the value and clamp at zero', (
      tester,
    ) async {
      final habit = await seedHabit();
      await pumpSheet(tester, habit);

      await tester.tap(find.byKey(const Key('log-plus')));
      await tester.pump();
      expect(sliderValue(tester), 1);

      await tester.tap(find.byKey(const Key('log-minus')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('log-minus')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('log-minus')));
      await tester.pump();
      expect(sliderValue(tester), 0);
      await disposeSheet(tester);
    });

    testWidgets('long-press on + repeats and accelerates', (tester) async {
      final habit = await seedHabit();
      await pumpSheet(tester, habit);

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('log-plus'))),
      );
      // Long-press fires at ~500 ms; the first repeat lands ~300 ms later.
      await tester.pump(const Duration(milliseconds: 900));
      final afterStart = sliderValue(tester);
      expect(afterStart, greaterThan(1));

      await tester.pump(const Duration(milliseconds: 600));
      expect(sliderValue(tester), greaterThan(afterStart));

      await gesture.up();
      await tester.pump();
      final settled = sliderValue(tester);
      await tester.pump(const Duration(seconds: 2));
      expect(sliderValue(tester), settled);
      await disposeSheet(tester);
    });

    testWidgets('chips add amounts; Hit target lands exactly on target', (
      tester,
    ) async {
      final habit = await seedHabit();
      await pumpSheet(tester, habit);

      await tester.tap(find.byKey(const Key('log-chip-+5')));
      await tester.pump();
      expect(sliderValue(tester), 5);

      await tester.tap(find.byKey(const Key('log-chip-target')));
      await tester.pump();
      expect(sliderValue(tester), 8);
      expect(find.text('Done'), findsOneWidget);
      await disposeSheet(tester);
    });

    testWidgets('past the target the fill switches to the done colour', (
      tester,
    ) async {
      final habit = await seedHabit();
      await pumpSheet(tester, habit);

      await tester.tap(find.byKey(const Key('log-chip-target')));
      await tester.pump();
      var painter = sliderPainter(tester) as LogSliderPainter;
      expect(painter.pastTarget, isFalse);

      // Target 8, slider max 16: two +10 chips -> 28, pinned at the end.
      await tester.tap(find.byKey(const Key('log-chip-+10')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('log-chip-+10')));
      await tester.pump();
      expect(sliderValue(tester), 28);

      painter = sliderPainter(tester) as LogSliderPainter;
      expect(painter.pastTarget, isTrue);
      expect(painter.valueFraction, 1.0);
      expect(find.text('Done'), findsOneWidget);
      await disposeSheet(tester);
    });

    testWidgets('slider drag jumps to the value; duration snaps to 5', (
      tester,
    ) async {
      final habit = await seedHabit(
        name: 'Read',
        kind: 'duration',
        target: 30,
        unit: 'min',
      );
      await pumpSheet(tester, habit);

      // max = max(30*2, 30+30) = 60. Aim for raw ~32 -> snaps to 30.
      final rect = tester.getRect(find.byKey(const Key('log-slider-track')));
      const thumb = 28.0;
      final travel = rect.width - thumb;
      final endX = rect.left + thumb / 2 + (32 / 60) * travel;
      await tester.dragFrom(Offset(endX - 60, rect.center.dy), Offset(60, 0));
      await tester.pump();

      expect(sliderValue(tester), 30);
      expect(sliderProps(tester).value, '30 of 30 min');
      await disposeSheet(tester);
    });

    testWidgets('slider exposes value and increase/decrease semantics', (
      tester,
    ) async {
      final habit = await seedHabit();
      await pumpSheet(tester, habit);
      await tester.tap(find.byKey(const Key('log-chip-+5')));
      await tester.pump();

      final props = sliderProps(tester);
      expect(props.slider, isTrue);
      expect(props.value, '5 of 8 glasses');
      expect(props.onIncrease, isNotNull);
      expect(props.onDecrease, isNotNull);
      await disposeSheet(tester);
    });
  });

  group('save / clear', () {
    testWidgets('Save stores the slider value', (tester) async {
      final habit = await seedHabit();
      await pumpSheet(tester, habit);

      await tester.tap(find.byKey(const Key('log-chip-+10')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('log-save')));
      await tester.pumpAndSettle();

      final logs = await (db.select(
        db.habitLogs,
      )..where((t) => t.habitId.equals(habit.id))).get();
      expect(logs.single.day, today);
      expect(logs.single.value, 10);
      await disposeSheet(tester);
    });

    testWidgets('Clear deletes the existing log and closes', (tester) async {
      final habit = await seedHabit();
      await repo.upsertHabitLog(habitId: habit.id, day: today, value: 4);
      final log = (await db.select(db.habitLogs).get()).single;
      await pumpSheet(tester, habit, log: log);

      await tester.tap(find.byKey(const Key('log-clear')));
      await tester.pumpAndSettle();

      expect(await db.select(db.habitLogs).get(), isEmpty);
      expect(find.byType(HabitLogSheet), findsNothing);
      await disposeSheet(tester);
    });

    testWidgets('Clear is disabled without an existing log', (tester) async {
      final habit = await seedHabit();
      await pumpSheet(tester, habit);

      final clear = tester.widget<InkWell>(
        find.ancestor(of: find.text('Clear'), matching: find.byType(InkWell)),
      );
      expect(clear.onTap, isNull);
      await tester.tap(find.text('Clear'), warnIfMissed: false);
      await tester.pump();
      expect(find.byType(HabitLogSheet), findsOneWidget);
      await disposeSheet(tester);
    });
  });

  group('layout', () {
    testWidgets('fits 320px at 1.3x text scale without overflow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final habit = await seedHabit();
      await pumpSheet(tester, habit);

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('log-slider')), findsOneWidget);
      await disposeSheet(tester);
    });

    testWidgets('reduced motion: the slider still updates instantly', (
      tester,
    ) async {
      // useOrbitReducedMotion is the suite default; this pins that the
      // slider has no animation to wait for.
      final habit = await seedHabit();
      await pumpSheet(tester, habit);

      await tester.tap(find.byKey(const Key('log-plus')));
      await tester.pump();
      expect(sliderValue(tester), 1);
      await disposeSheet(tester);
    });
  });
}
