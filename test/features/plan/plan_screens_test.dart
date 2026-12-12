import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/prefs/prefs_repository.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/features/plan/data/plan_repository.dart';
import 'package:orbit/features/plan/ui/plan_item_sheet.dart';
import 'package:orbit/features/plan/ui/plan_next_up.dart';
import 'package:orbit/features/plan/ui/plan_screen.dart';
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
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(() => fixedInstant),
      ],
    );
    plan = container.read(planRepositoryProvider);
    addTearDown(container.dispose);
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null),
  );

  /// [at] moves the fixed clock (default: [fixedInstant]).
  List<Override> overrides([DateTime? at]) => [
    appDatabaseProvider.overrideWithValue(db),
    clockProvider.overrideWithValue(() => at ?? fixedInstant),
  ];

  /// 24-hour clock everywhere so the time-picker test does not depend on the
  /// AM/PM selector or the host locale.
  Widget app(Widget home, [DateTime? at]) => ProviderScope(
    overrides: overrides(at),
    child: MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
      home: Scaffold(body: home),
    ),
  );

  /// A tall surface so the add/edit sheet fits without scrolling.
  Future<void> pumpPlan(WidgetTester tester, {DateTime? at}) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(app(const PlanScreen(), at));
    await tester.pumpAndSettle();
  }

  /// Unmount + flush drift timers + close the DB for real (DECISIONS #21).
  Future<void> disposeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await tester.runAsync(() => db.close());
  }

  /// Text inside the Day timeline. The Next up hero above it repeats the next
  /// block's name and time, so timeline rows are found through their list.
  Finder inTimeline(String text) => find.descendant(
    of: find.byKey(const Key('plan-day-list')),
    matching: find.text(text),
  );

  Future<void> openSheet(WidgetTester tester) async {
    await tester.tap(find.byIcon(LucideIcons.plus));
    await tester.pumpAndSettle();
    expect(find.text('Add to plan'), findsOneWidget);
  }

  /// Opens the real Material time picker behind [key], switches it to
  /// keyboard entry (dial taps would depend on pixel geometry) and confirms
  /// [hour]:[minute].
  Future<void> pickTime(
    WidgetTester tester,
    String key, {
    required int hour,
    required int minute,
  }) async {
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
    expect(find.byType(TimePickerDialog), findsOneWidget);

    await tester.tap(find.byIcon(Icons.keyboard_outlined));
    await tester.pumpAndSettle();

    final fields = find.descendant(
      of: find.byType(TimePickerDialog),
      matching: find.byType(TextField),
    );
    expect(fields, findsNWidgets(2));
    await tester.enterText(fields.first, '$hour');
    await tester.enterText(fields.last, minute.toString().padLeft(2, '0'));
    await tester.pumpAndSettle();

    await tester.tap(
      find.descendant(
        of: find.byType(TimePickerDialog),
        matching: find.text('OK'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TimePickerDialog), findsNothing);
  }

  Future<void> tapSave(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('plan-save')));
    await tester.pumpAndSettle();
  }

  /// Taps a day chip in the scrollable strip (adjacent days are always in
  /// the visible window, so no scrolling is needed for these tests).
  Future<void> tapStripDay(WidgetTester tester, String day) async {
    await tester.tap(find.byKey(Key('plan-strip-$day')));
    await tester.pumpAndSettle();
  }

  group('kind emoji', () {
    testWidgets('a kind emoji renders in the Day view before the kind', (
      tester,
    ) async {
      await db
          .into(db.appSettings)
          .insertOnConflictUpdate(
            AppSettingsCompanion.insert(
              key: 'plan.kindEmoji.class',
              value: '🎓',
            ),
          );
      await plan.addItem(
        name: 'DBMS',
        kind: 'class',
        weekdayMask: 4,
        startMinute: 600,
        endMinute: 690,
      );
      await pumpPlan(tester);

      expect(
        find.descendant(
          of: find.byKey(const Key('plan-day-list')),
          matching: find.text('🎓'),
        ),
        findsOneWidget,
      );
      await disposeApp(tester);
    });
  });

  group('empty state', () {
    testWidgets('friendly empty text, add button and nothing-left card', (
      tester,
    ) async {
      await pumpPlan(tester);

      expect(find.text('Nothing scheduled'), findsOneWidget);
      expect(find.text('Tap + to add a class or session'), findsOneWidget);
      expect(find.text('Nothing left today'), findsOneWidget);
      expect(find.text('Today'), findsWidgets);
      await disposeApp(tester);
    });

    testWidgets('week segment shows "Free" for an empty week', (tester) async {
      await pumpPlan(tester);
      await tester.tap(find.text('Week'));
      await tester.pumpAndSettle();

      expect(find.text('Free'), findsNWidgets(7));
      await disposeApp(tester);
    });
  });

  group('adding', () {
    testWidgets('sheet at 320 px, 1.3x text, open keyboard: no overflow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1.0;
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides(),
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.3)),
              child: child!,
            ),
            home: const Scaffold(body: PlanScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await openSheet(tester);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(const Key('plan-mode-oneoff')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('plan-save')), findsOneWidget);

      await disposeApp(tester);
    });

    testWidgets('sheet keeps the day strip visible and one fixed height', (
      tester,
    ) async {
      await pumpPlan(tester);
      final stripBottom = tester
          .getBottomLeft(find.byKey(const Key('plan-strip-scroll')))
          .dy;
      await openSheet(tester);

      final sheet = find.byType(PlanItemSheet);
      final weeklyRect = tester.getRect(sheet);
      expect(weeklyRect.top, greaterThanOrEqualTo(stripBottom));

      await tester.tap(find.byKey(const Key('plan-mode-oneoff')));
      await tester.pumpAndSettle();
      final oneOffRect = tester.getRect(sheet);
      expect(oneOffRect.height, moreOrLessEquals(weeklyRect.height));
      expect(oneOffRect.top, moreOrLessEquals(weeklyRect.top));

      await disposeApp(tester);
    });

    testWidgets('weekly shows repeat days and semester; one-off shows a date', (
      tester,
    ) async {
      await pumpPlan(tester);
      await openSheet(tester);

      // Weekly (default): repeat days and the semester window, no date row.
      expect(find.text('Repeats on'), findsOneWidget);
      expect(find.byKey(const Key('plan-weekday-1')), findsOneWidget);
      expect(find.byKey(const Key('plan-valid-from')), findsOneWidget);
      expect(find.byKey(const Key('plan-date')), findsNothing);

      // One-off: the date row replaces the repeat days and the semester.
      await tester.tap(find.byKey(const Key('plan-mode-oneoff')));
      await tester.pumpAndSettle();
      expect(find.text('Date'), findsOneWidget);
      expect(find.byKey(const Key('plan-date')), findsOneWidget);
      expect(find.byKey(const Key('plan-weekday-1')), findsNothing);
      expect(find.byKey(const Key('plan-valid-from')), findsNothing);

      // Back to weekly restores the repeat days.
      await tester.tap(find.byKey(const Key('plan-mode-weekly')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('plan-weekday-1')), findsOneWidget);

      await disposeApp(tester);
    });

    testWidgets('weekly class shows on its weekdays only', (tester) async {
      await pumpPlan(tester);
      await openSheet(tester);

      await tester.enterText(find.byKey(const Key('plan-name')), 'DBMS');
      // Default weekday is today's (Wed); add Friday.
      await tester.tap(find.byKey(const Key('plan-weekday-5')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('plan-location')),
        'Room 204',
      );
      await tapSave(tester);

      // Wednesday (today): shown.
      expect(inTimeline('DBMS'), findsOneWidget);
      expect(find.text('Room 204'), findsOneWidget);
      expect(inTimeline('09:00'), findsOneWidget);
      expect(inTimeline('10:00'), findsOneWidget);
      expect(find.text('Class'), findsOneWidget);

      // Thursday: not shown.
      await tapStripDay(tester, '2026-03-12');
      expect(inTimeline('DBMS'), findsNothing);

      // Friday: shown again.
      await tapStripDay(tester, '2026-03-13');
      expect(inTimeline('DBMS'), findsOneWidget);

      await disposeApp(tester);
    });

    testWidgets('times set through the real picker are saved', (tester) async {
      await pumpPlan(tester);
      await openSheet(tester);
      await tester.enterText(find.byKey(const Key('plan-name')), 'Lab');

      await pickTime(tester, 'plan-start', hour: 8, minute: 30);
      await pickTime(tester, 'plan-end', hour: 10, minute: 15);

      // The sheet reflects the picked times before saving.
      expect(find.text('08:30'), findsOneWidget);
      expect(find.text('10:15'), findsOneWidget);

      await tapSave(tester);

      expect(inTimeline('08:30'), findsOneWidget);
      expect(inTimeline('10:15'), findsOneWidget);
      final rows = await plan.getItems();
      expect(rows.single.startMinute, 8 * 60 + 30);
      expect(rows.single.endMinute, 10 * 60 + 15);
      await disposeApp(tester);
    });

    testWidgets('one-off exam shows on its day and in upcoming exams', (
      tester,
    ) async {
      await pumpPlan(tester);
      await openSheet(tester);

      await tester.enterText(
        find.byKey(const Key('plan-name')),
        'Database exam',
      );
      await tester.tap(find.byKey(const Key('plan-kind-exam')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('plan-mode-oneoff')));
      await tester.pumpAndSettle();
      await tapSave(tester);

      // The day row and the exam strip card both carry the name.
      expect(inTimeline('Database exam'), findsNWidgets(2));
      expect(find.text('Upcoming exams'), findsOneWidget);
      // The strip card says "today · 09:00".
      expect(find.text('today · 09:00'), findsOneWidget);

      // A one-off is not repeated tomorrow: the day list is empty again (the
      // exam strip still lists it, which is the point of the strip).
      await tapStripDay(tester, '2026-03-12');
      expect(find.text('Nothing scheduled'), findsOneWidget);

      await disposeApp(tester);
    });

    testWidgets('semester window gates a weekly class', (tester) async {
      await plan.addItem(
        name: 'Semester class',
        kind: 'class',
        weekdayMask: 4, // Wednesday
        startMinute: 600,
        endMinute: 690,
        validFrom: today,
        validUntil: today,
      );
      await pumpPlan(tester);
      expect(inTimeline('Semester class'), findsOneWidget);

      await tapStripDay(tester, '2026-03-12');
      expect(inTimeline('Semester class'), findsNothing);
      await tapStripDay(tester, '2026-03-11');
      expect(inTimeline('Semester class'), findsOneWidget);
      await tapStripDay(tester, '2026-03-10');
      expect(inTimeline('Semester class'), findsNothing);

      await disposeApp(tester);
    });
  });

  group('overlaps', () {
    testWidgets('overlap warns in the sheet and still saves', (tester) async {
      await plan.addEvent(
        name: 'Existing',
        kind: 'other',
        day: today,
        startMinute: 570, // 09:30
        endMinute: 630, // 10:30
      );
      await pumpPlan(tester);
      expect(find.byKey(const Key('plan-conflict-marker')), findsNothing);

      await openSheet(tester);
      // Default 09:00–10:00 on Wednesday overlaps 09:30–10:30.
      expect(find.byKey(const Key('plan-overlap-warning')), findsOneWidget);

      await tester.enterText(find.byKey(const Key('plan-name')), 'Overlap');
      await tapSave(tester);

      expect(inTimeline('Overlap'), findsOneWidget);
      // Both rows now carry the warning marker.
      expect(find.byKey(const Key('plan-conflict-marker')), findsNWidgets(2));
      await disposeApp(tester);
    });

    testWidgets('touching times warn nothing', (tester) async {
      await plan.addEvent(
        name: 'Next block',
        kind: 'class',
        day: today,
        startMinute: 600, // starts exactly when the new one ends
        endMinute: 660,
      );
      await pumpPlan(tester);
      await openSheet(tester);

      expect(find.byKey(const Key('plan-overlap-warning')), findsNothing);

      await tester.enterText(find.byKey(const Key('plan-name')), 'Touching');
      await tapSave(tester);
      expect(inTimeline('Touching'), findsOneWidget);
      expect(find.byKey(const Key('plan-conflict-marker')), findsNothing);
      await disposeApp(tester);
    });
  });

  group('validation', () {
    testWidgets('empty name is rejected', (tester) async {
      await pumpPlan(tester);
      await openSheet(tester);
      await tapSave(tester);

      expect(find.text('Give it a name (max 40 characters).'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('a weekly entry needs at least one weekday', (tester) async {
      await pumpPlan(tester);
      await openSheet(tester);

      await tester.enterText(find.byKey(const Key('plan-name')), 'DBMS');
      // Untick today's pre-selected weekday.
      await tester.tap(find.byKey(const Key('plan-weekday-3')));
      await tester.pumpAndSettle();
      await tapSave(tester);

      expect(find.text('Pick at least one weekday.'), findsOneWidget);
      await disposeApp(tester);
    });
  });

  group('editing', () {
    testWidgets('tapping a row opens the editor and saves the change', (
      tester,
    ) async {
      await plan.addItem(
        name: 'DBMS',
        kind: 'class',
        weekdayMask: 4,
        startMinute: 600,
        endMinute: 690,
      );
      await pumpPlan(tester);

      await tester.tap(inTimeline('DBMS'));
      await tester.pumpAndSettle();
      expect(find.text('Edit entry'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('plan-name')), 'DBMS II');
      await tapSave(tester);

      expect(inTimeline('DBMS II'), findsOneWidget);
      expect(inTimeline('DBMS'), findsNothing);
      await disposeApp(tester);
    });

    testWidgets('deleting a weekly entry archives it and Undo restores it', (
      tester,
    ) async {
      await plan.addItem(
        name: 'DBMS',
        kind: 'class',
        weekdayMask: 4,
        startMinute: 600,
        endMinute: 690,
      );
      await pumpPlan(tester);

      await tester.tap(inTimeline('DBMS'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('plan-delete')));
      await tester.pumpAndSettle();

      expect(inTimeline('DBMS'), findsNothing);
      expect(find.text('DBMS removed'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(inTimeline('DBMS'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('deleting a one-off event and Undo re-inserts it', (
      tester,
    ) async {
      await plan.addEvent(
        name: 'Dentist',
        kind: 'other',
        day: today,
        startMinute: 1080,
        endMinute: 1140,
      );
      await pumpPlan(tester);

      await tester.tap(inTimeline('Dentist'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('plan-delete')));
      await tester.pumpAndSettle();
      expect(inTimeline('Dentist'), findsNothing);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(inTimeline('Dentist'), findsOneWidget);
      await disposeApp(tester);
    });
  });

  group('navigation', () {
    testWidgets('day/week switch and tapping a week day opens Day view', (
      tester,
    ) async {
      await plan.addItem(
        name: 'Gym',
        kind: 'training',
        weekdayMask: 21, // Mon + Wed + Fri
        startMinute: 1095,
        endMinute: 1155,
      );
      await pumpPlan(tester);

      await tester.tap(find.text('Week'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('plan-week-day-$today')), findsOneWidget);
      expect(find.text('Gym'), findsNWidgets(3));

      // Open Friday from the week grid.
      await tester.tap(find.text('Fri 13'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('plan-week-day-$today')), findsNothing);
      expect(find.text('Fri 13'), findsOneWidget);
      expect(find.text('Gym'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('strip chips walk days and the today chip jumps back', (
      tester,
    ) async {
      await pumpPlan(tester);
      expect(find.text('Today'), findsWidgets);

      await tapStripDay(tester, '2026-03-12');
      expect(find.text('Thu 12'), findsOneWidget);

      await tapStripDay(tester, '2026-03-13');
      expect(find.text('Fri 13'), findsOneWidget);

      // The today chip is still a normal selection while another day is
      // selected — it only opens the calendar when tapped while selected.
      await tapStripDay(tester, '2026-03-11');
      expect(find.text('Fri 13'), findsNothing);
      expect(find.text('Today'), findsWidgets);

      await tapStripDay(tester, '2026-03-10');
      expect(find.text('Tue 10'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('week view follows the strip selection', (tester) async {
      await pumpPlan(tester);
      await tester.tap(find.text('Week'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('plan-week-day-$today')), findsOneWidget);

      // A strip tap selects the day and keeps the Week segment; the week
      // grid re-anchors to that day's week.
      await tapStripDay(tester, '2026-03-16');
      expect(find.byKey(const Key('plan-week-day-$today')), findsNothing);
      expect(find.byKey(const Key('plan-week-day-2026-03-16')), findsOneWidget);
      expect(find.text('Mon 16'), findsOneWidget);

      await disposeApp(tester);
    });
  });

  group('next up while the app stays open', () {
    testWidgets('moves on by itself once a block has started', (tester) async {
      // 08:59 NPT, Wed 2026-03-11 — Assembly starts in one minute.
      var now = DateTime.utc(2026, 3, 11, 2, 59);
      await plan.addEvent(
        name: 'Assembly',
        kind: 'class',
        day: today,
        startMinute: 540, // 09:00
        endMinute: 570,
      );
      await plan.addEvent(
        name: 'Gym',
        kind: 'training',
        day: today,
        startMinute: 1095, // 18:15
        endMinute: 1155,
      );

      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            clockProvider.overrideWithValue(() => now),
          ],
          child: const MaterialApp(home: Scaffold(body: PlanScreen())),
        ),
      );
      // No pumpAndSettle: the minute tick never settles. Pump a few frames
      // until the first drift emission reaches the card.
      final hero = find.byKey(const Key('plan-next-up'));
      Finder inHero(String text) =>
          find.descendant(of: hero, matching: find.text(text));
      final assembly = inHero('Assembly');
      for (var i = 0; i < 20 && assembly.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(assembly, findsOneWidget);
      expect(inHero('Next up'), findsOneWidget);
      expect(inHero('09:00 – 09:30'), findsOneWidget);

      // 09:05 NPT — Assembly is running; the card keeps it as "Now".
      now = DateTime.utc(2026, 3, 11, 3, 20);
      await tester.pump(const Duration(minutes: 1));
      await tester.pump(const Duration(minutes: 1));
      expect(inHero('Now'), findsOneWidget);
      expect(inHero('Assembly'), findsOneWidget);

      // 09:35 NPT — Assembly has ended; Gym is next.
      now = DateTime.utc(2026, 3, 11, 3, 50);
      await tester.pump(const Duration(minutes: 1));
      await tester.pump(const Duration(minutes: 1));
      expect(inHero('Next up'), findsOneWidget);
      expect(inHero('Gym'), findsOneWidget);
      expect(inHero('18:15 – 19:15'), findsOneWidget);

      // Unmount first so the provider disposes and cancels the tick timer,
      // then close the database (DECISIONS #21).
      await disposeApp(tester);
    });
  });

  group('timeline at fixed times', () {
    // 15:20 NPT on Wed 11 Mar = 09:35 UTC.
    final at1520 = DateTime.utc(2026, 3, 11, 9, 35);

    /// Data Structures ended, FYP meeting running, Gym next.
    Future<void> addSampleDay() async {
      await plan.addEvent(
        name: 'Data Structures',
        kind: 'class',
        day: today,
        startMinute: 420, // 07:00
        endMinute: 510, // 08:30
      );
      await plan.addEvent(
        name: 'FYP meeting',
        kind: 'other',
        day: today,
        startMinute: 900, // 15:00
        endMinute: 960, // 16:00
      );
      await plan.addEvent(
        name: 'Gym',
        kind: 'training',
        day: today,
        startMinute: 1095, // 18:15
        endMinute: 1155, // 19:15
      );
    }

    testWidgets('NOW line sits between the running block and the next one', (
      tester,
    ) async {
      await addSampleDay();
      await pumpPlan(tester, at: at1520);

      final nowLine = find.byKey(const Key('plan-now-line'));
      expect(nowLine, findsOneWidget);
      expect(
        find.descendant(of: nowLine, matching: find.text('15:20')),
        findsOneWidget,
      );
      final fypTop = tester.getTopLeft(inTimeline('FYP meeting')).dy;
      final nowTop = tester.getTopLeft(nowLine).dy;
      final gymTop = tester.getTopLeft(inTimeline('Gym')).dy;
      expect(nowTop, greaterThan(fypTop));
      expect(nowTop, lessThan(gymTop));
      // Only the running block carries the NOW pill.
      expect(find.byKey(const Key('plan-now-pill')), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('ended blocks fade and the running block does not', (
      tester,
    ) async {
      await addSampleDay();
      await pumpPlan(tester, at: at1520);

      double opacityOf(String name) {
        final faded = find.ancestor(
          of: inTimeline(name),
          matching: find.byType(Opacity),
        );
        return faded.evaluate().isEmpty
            ? 1
            : tester.widget<Opacity>(faded.first).opacity;
      }

      expect(opacityOf('Data Structures'), closeTo(0.45, 1e-9));
      expect(opacityOf('FYP meeting'), 1);
      expect(opacityOf('Gym'), 1);
      await disposeApp(tester);
    });

    testWidgets(
      'countdown ring is half full 30 minutes before the next block',
      (tester) async {
        // 17:45 NPT = 12:00 UTC; Gym starts at 18:15.
        await plan.addEvent(
          name: 'Gym',
          kind: 'training',
          day: today,
          startMinute: 1095,
          endMinute: 1155,
        );
        await pumpPlan(tester, at: DateTime.utc(2026, 3, 11, 12));

        final ring = tester.widget<PlanCountdownRing>(
          find.byType(PlanCountdownRing),
        );
        expect(ring.fraction, closeTo(0.5, 1e-9));
        final hero = find.byKey(const Key('plan-next-up'));
        expect(
          find.descendant(of: hero, matching: find.text('in')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: hero, matching: find.text('30m')),
          findsOneWidget,
        );
        await disposeApp(tester);
      },
    );

    testWidgets('next-up hero is shown on Today only', (tester) async {
      await addSampleDay();
      await pumpPlan(tester, at: at1520);
      expect(find.byKey(const Key('plan-next-up')), findsOneWidget);

      await tapStripDay(tester, '2026-03-12');
      expect(find.text('Thu 12'), findsOneWidget);
      expect(find.byKey(const Key('plan-next-up')), findsNothing);
      await disposeApp(tester);
    });

    testWidgets('a full-day event renders as a strip and never as next up', (
      tester,
    ) async {
      final holidayId = await plan.addEvent(
        name: 'Public holiday',
        kind: 'other',
        day: today,
        startMinute: 0,
        endMinute: 1440,
      );
      await plan.addEvent(
        name: 'Gym',
        kind: 'training',
        day: today,
        startMinute: 1095, // 18:15
        endMinute: 1155,
      );
      await pumpPlan(tester, at: at1520);

      // Compact strip at the top of the day, not a 24-hour timeline row.
      expect(
        find.byKey(Key('plan-allday-oneOff-$holidayId-$today')),
        findsOneWidget,
      );
      expect(find.text('All day: '), findsOneWidget);
      expect(
        find.byKey(Key('plan-occ-oneOff-$holidayId-$today')),
        findsNothing,
      );
      expect(inTimeline('00:00'), findsNothing);

      // Next up skips it: Gym is next, the holiday never "running".
      final hero = find.byKey(const Key('plan-next-up'));
      expect(
        find.descendant(of: hero, matching: find.text('Gym')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: hero, matching: find.text('Public holiday')),
        findsNothing,
      );
      await disposeApp(tester);
    });

    testWidgets('320 px wide at 1.3x text: day and week fit without overflow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await plan.addEvent(
        name: 'Software Engineering exam with a very long name',
        kind: 'exam',
        day: today,
        startMinute: 540,
        endMinute: 780,
        location: 'Hall A, ground floor, north wing',
      );
      await plan.addEvent(
        name: 'Data Structures',
        kind: 'class',
        day: today,
        startMinute: 420,
        endMinute: 510,
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides(),
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.3)),
              child: child!,
            ),
            home: const Scaffold(body: PlanScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('plan-next-up')), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Week'));
      await tester.pumpAndSettle();
      expect(find.byKey(Key('plan-week-day-$today')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await disposeApp(tester);
    });
  });

  group('countdown ring fraction', () {
    test('full 60 or more minutes out, half at 30, empty at the start', () {
      double fraction(int nowMinute) => planCountdownFraction(
        running: false,
        startMinute: 1095,
        endMinute: 1155,
        nowMinute: nowMinute,
      );

      expect(fraction(1095 - 90), 1);
      expect(fraction(1095 - 60), 1);
      expect(fraction(1095 - 30), closeTo(0.5, 1e-9));
      expect(fraction(1095), 0);
    });

    test('a running block fills with its elapsed share', () {
      expect(
        planCountdownFraction(
          running: true,
          startMinute: 540,
          endMinute: 570,
          nowMinute: 555,
        ),
        closeTo(0.5, 1e-9),
      );
    });
  });

  group('week starts', () {
    testWidgets('a stored weekStart=sun does not move the strip or week view', (
      tester,
    ) async {
      // Seeds `prefs.weekStart = sun` the way the dropped Preferences row
      // (v0.21, #56) would have. Week grids must stay Monday-start
      // (QUESTIONS #15).
      await db
          .into(db.appSettings)
          .insertOnConflictUpdate(
            AppSettingsCompanion.insert(
              key: prefsWeekStartKey,
              value: 'sun',
            ),
          );
      await pumpPlan(tester);

      // The strip window covers six weeks either side of today, so both
      // ends of the shown week are always present — in day order.
      expect(
        find.byKey(const Key('plan-strip-2026-03-08')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('plan-strip-2026-03-09')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('plan-strip-2026-03-15')),
        findsOneWidget,
      );
      expect(
        tester
            .getTopLeft(find.byKey(const Key('plan-strip-2026-03-09')))
            .dx,
        lessThan(
          tester
              .getTopLeft(find.byKey(const Key('plan-strip-2026-03-10')))
              .dx,
        ),
      );

      await tester.tap(find.text('Week'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('plan-week-day-2026-03-08')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('plan-week-day-2026-03-09')),
        findsOneWidget,
      );
      await disposeApp(tester);
    });
  });

  group('day strip and month calendar', () {
    List<MethodCall> mockHaptics() {
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            calls.add(call);
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null),
      );
      return calls;
    }

    Future<void> tapSelectionControls(WidgetTester tester) async {
      await tapStripDay(tester, '2026-03-12');
      await tester.tap(find.byKey(const Key('plan-month')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('plan-cal-prev')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('plan-cal-day-2026-02-01')));
      await tester.pumpAndSettle();
    }

    /// The strip viewport is 860 px wide (900 - 2 x 20 padding), so a
    /// centred chip sits at screen x = 450.
    void expectStripCentred(WidgetTester tester, String day) {
      expect(
        tester.getCenter(find.byKey(Key('plan-strip-$day'))).dx,
        closeTo(450, 2),
      );
    }

    double stripPixels(WidgetTester tester) => tester
        .widget<SingleChildScrollView>(
          find.byKey(const Key('plan-strip-scroll')),
        )
        .controller!
        .position
        .pixels;

    testWidgets('strip opens centred on today', (tester) async {
      await pumpPlan(tester);
      expectStripCentred(tester, today);
      await disposeApp(tester);
    });

    /// The sheet title text — the header shows the same "Month Year" label
    /// behind the sheet, so assertions read the keyed widget.
    String calTitle(WidgetTester tester) => tester
        .widget<Text>(find.byKey(const Key('plan-cal-title')))
        .data!;

    testWidgets('day, month and calendar selections fire haptics', (
      tester,
    ) async {
      final calls = mockHaptics();
      await pumpPlan(tester);
      await tapSelectionControls(tester);

      expect(
        calls.where((call) => call.method == 'HapticFeedback.vibrate'),
        hasLength(3),
      );
      await disposeApp(tester);
    });

    testWidgets('Haptics Off silences day, month and date selections', (
      tester,
    ) async {
      final calls = mockHaptics();
      await db
          .into(db.appSettings)
          .insert(
            AppSettingsCompanion.insert(key: prefsHapticsKey, value: '0'),
          );
      await pumpPlan(tester);
      await tapSelectionControls(tester);

      expect(
        calls.where((call) => call.method == 'HapticFeedback.vibrate'),
        isEmpty,
      );
      await disposeApp(tester);
    });

    testWidgets('busy dots follow the items on each day', (tester) async {
      await plan.addEvent(
        name: 'Gym',
        kind: 'training',
        day: today,
        startMinute: 1095,
        endMinute: 1155,
      );
      await pumpPlan(tester);
      Color dotColor(String key) =>
          (tester.widget<Container>(find.byKey(Key(key))).decoration!
                  as BoxDecoration)
              .color!;

      expect(dotColor('plan-strip-dot-$today'), isNot(Colors.transparent));
      expect(
        dotColor('plan-strip-dot-2026-03-12'),
        Colors.transparent,
      );
      await disposeApp(tester);
    });

    testWidgets('tapping the selected chip opens the month calendar', (
      tester,
    ) async {
      await pumpPlan(tester);
      await tapStripDay(tester, today);

      expect(find.byKey(const Key('plan-cal-title')), findsOneWidget);
      expect(calTitle(tester), 'March 2026');
      expect(find.text('Jump to today'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('the month label opens the calendar too', (tester) async {
      await pumpPlan(tester);
      await tester.tap(find.byKey(const Key('plan-month')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('plan-cal-title')), findsOneWidget);
      expect(calTitle(tester), 'March 2026');
      await disposeApp(tester);
    });

    testWidgets('calendar dots match the days that have items', (
      tester,
    ) async {
      await plan.addEvent(
        name: 'Gym',
        kind: 'training',
        day: today,
        startMinute: 1095,
        endMinute: 1155,
      );
      await plan.addEvent(
        name: 'Dentist',
        kind: 'other',
        day: '2026-03-14',
        startMinute: 600,
        endMinute: 660,
      );
      await pumpPlan(tester);
      await tester.tap(find.byKey(const Key('plan-month')));
      await tester.pumpAndSettle();

      Color dotColor(String day) =>
          (tester.widget<Container>(find.byKey(Key('plan-cal-dot-$day')))
                  .decoration!
              as BoxDecoration)
              .color!;

      expect(dotColor(today), isNot(Colors.transparent));
      expect(dotColor('2026-03-14'), isNot(Colors.transparent));
      expect(dotColor('2026-03-15'), Colors.transparent);
      await disposeApp(tester);
    });

    testWidgets('month arrows move through the months', (tester) async {
      await pumpPlan(tester);
      await tester.tap(find.byKey(const Key('plan-month')));
      await tester.pumpAndSettle();
      expect(calTitle(tester), 'March 2026');

      await tester.tap(find.byKey(const Key('plan-cal-next')));
      await tester.pumpAndSettle();
      expect(calTitle(tester), 'April 2026');

      await tester.tap(find.byKey(const Key('plan-cal-prev')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('plan-cal-prev')));
      await tester.pumpAndSettle();
      expect(calTitle(tester), 'February 2026');
      await disposeApp(tester);
    });

    testWidgets('preview lists the day\'s items and the free-day text', (
      tester,
    ) async {
      await plan.addEvent(
        name: 'FYP meeting',
        kind: 'other',
        day: today,
        startMinute: 900,
        endMinute: 960,
        location: 'Library',
      );
      await pumpPlan(tester);
      await tester.tap(find.byKey(const Key('plan-month')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(Key('plan-cal-day-$today')));
      await tester.pumpAndSettle();
      final preview = find.byKey(const Key('plan-cal-preview'));
      expect(preview, findsOneWidget);
      // The day timeline behind the sheet repeats the same names and times,
      // so preview assertions are scoped to the card.
      Finder inPreview(String text) =>
          find.descendant(of: preview, matching: find.text(text));
      expect(inPreview('FYP meeting'), findsOneWidget);
      expect(inPreview('15:00'), findsOneWidget);
      expect(inPreview('Other · Library'), findsOneWidget);
      expect(inPreview('1 item'), findsOneWidget);

      await tester.tap(find.byKey(const Key('plan-cal-day-2026-03-15')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('plan-cal-free')), findsOneWidget);
      expect(
        find.text('Nothing planned. A free day.'),
        findsOneWidget,
      );
      await disposeApp(tester);
    });

    testWidgets('Open this day selects it and recentres the strip', (
      tester,
    ) async {
      await pumpPlan(tester);
      await tester.tap(find.byKey(const Key('plan-month')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('plan-cal-next')));
      await tester.pumpAndSettle();

      // 2026-04-05 is outside today's +/-21 window, so the strip recentres.
      await tester.tap(find.byKey(const Key('plan-cal-day-2026-04-05')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('plan-cal-open')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('plan-cal-title')), findsNothing);
      expect(find.text('Sun 5'), findsOneWidget);
      expectStripCentred(tester, '2026-04-05');
      // The window moved: today is no longer a strip chip.
      expect(find.byKey(Key('plan-strip-$today')), findsNothing);
      await disposeApp(tester);
    });

    testWidgets('Jump to today selects today from the sheet', (tester) async {
      await pumpPlan(tester);
      await tapStripDay(tester, '2026-03-12');
      expect(find.text('Thu 12'), findsOneWidget);

      await tester.tap(find.byKey(const Key('plan-month')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('plan-cal-today')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('plan-cal-title')), findsNothing);
      expect(find.text('Thu 12'), findsNothing);
      expect(find.text('Today'), findsWidgets);
      expectStripCentred(tester, today);
      await disposeApp(tester);
    });

    testWidgets('reduced motion jumps the strip without animating', (
      tester,
    ) async {
      // The suite default is reduced motion (useOrbitReducedMotion): the
      // scroll must land on the target in a single frame.
      await pumpPlan(tester);
      final before = stripPixels(tester);
      await tester.tap(find.byKey(const Key('plan-strip-2026-03-12')));
      await tester.pump();
      // Post-frame scroll already applied — no intermediate position.
      expect(stripPixels(tester), isNot(before));
      expectStripCentred(tester, '2026-03-12');
      await tester.pumpAndSettle();
      await disposeApp(tester);
    });

    testWidgets('with motion enabled the strip animates to the chip', (
      tester,
    ) async {
      useOrbitMotion(true);
      await pumpPlan(tester);
      final before = stripPixels(tester);
      await tester.tap(find.byKey(const Key('plan-strip-2026-03-12')));
      await tester.pump(); // rebuild + post-frame starts animateTo
      await tester.pump(); // the ticker's first tick reports elapsed 0
      await tester.pump(const Duration(milliseconds: 50));
      final mid = stripPixels(tester);
      // Still travelling — the 250 ms OrbitMotion.normal is mid-flight.
      expect(mid, isNot(before));
      expect(mid, isNot(closeTo(before + 52, 0.001)));
      await tester.pumpAndSettle();
      expectStripCentred(tester, '2026-03-12');
      await disposeApp(tester);
    });
  });
}
