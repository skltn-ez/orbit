import 'dart:async';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:orbit/app/orbit_app.dart';
import 'package:orbit/app/router.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/theme/orbit_colors.dart';
import 'package:orbit/core/theme/orbit_radius.dart';
import 'package:orbit/core/theme/orbit_sizes.dart';
import 'package:orbit/core/theme/orbit_text.dart';
import 'package:orbit/core/widgets/create_menu.dart';
import 'package:orbit/core/widgets/donut_chart.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/core/widgets/nav_bar.dart';
import 'package:orbit/core/widgets/orbit_button.dart';
import 'package:orbit/core/widgets/orbit_header_button.dart';
import 'package:orbit/core/widgets/segmented_selector.dart';
import 'package:orbit/features/wallet/data/wallet_repository.dart';
import 'package:orbit/features/wallet/ui/transaction_sheet.dart';
import 'package:orbit/features/wallet/ui/wallet_summary_card.dart';
import '../../helpers/orbit_test_harness.dart';

/// Fixed instant: 2026-03-10 18:16 UTC = 2026-03-11 00:01 NPT — current
/// month '2026-03', today '2026-03-11'.
void main() {
  // Animations off by default: final values on the first frame, nothing
  // left ticking (test/helpers/orbit_test_harness.dart).
  setUp(useOrbitReducedMotion);
  final fixedInstant = DateTime.utc(2026, 3, 10, 18, 16);

  late AppDatabase db;
  late ProviderContainer container;
  late WalletRepository repo;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(() => fixedInstant),
      ],
    );
    repo = container.read(walletRepositoryProvider);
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

  Future<void> goToWallet(WidgetTester tester) async {
    await tester.tap(
      find.descendant(
        of: find.byType(OrbitNavBar),
        matching: find.text('Wallet'),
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

  // NOTE: drift watch streams don't emit inside the widget-test
  // fake-async zone — seed/lookup via direct selects, never .first.
  Future<int> categoryId(String name, {String kind = 'expense'}) async {
    final rows = await (db.select(
      db.moneyCategories,
    )..where((t) => t.kind.equals(kind) & t.name.equals(name))).get();
    return rows.single.id;
  }

  /// A dial button by its accessibility name, scoped to the CreateMenu
  /// subtree.
  Finder dialButton(String label) => find.descendant(
    of: find.byType(CreateMenu),
    matching: find.byWidgetPredicate(
      (w) =>
          w is Semantics &&
          w.properties.button == true &&
          w.properties.label == label,
    ),
  );

  /// Opens the Wallet speed dial and taps a dial button by its semantic
  /// label ("Add expense" / "Add income").
  Future<void> openAddSheet(
    WidgetTester tester, {
    String kind = 'Add expense',
  }) async {
    await tester.tap(find.byKey(const Key('create-menu-open')));
    await tester.pumpAndSettle();
    await tester.tap(dialButton(kind));
    await tester.pumpAndSettle();
    expect(find.textContaining('Add '), findsWidgets);
  }

  /// Taps the in-sheet keypad for each character of [text]: digits and
  /// '.', operators '+', '-', '×', '÷' (ASCII '*', '/' also work) and
  /// 'backspace' for ⌫. The keypad sits at the bottom of the scrolling
  /// sheet, so each key is scrolled into view first.
  Future<void> typeAmount(WidgetTester tester, String text) async {
    for (final ch in text.split('')) {
      final key = switch (ch) {
        '+' => 'calc-add',
        '-' || '−' => 'calc-sub',
        '*' || '×' => 'calc-mul',
        '/' || '÷' => 'calc-div',
        '.' => 'calc-dot',
        'backspace' => 'calc-back',
        _ => 'calc-$ch',
      };
      final f = find.byKey(Key(key));
      await tester.ensureVisible(f);
      await tester.pump();
      await tester.tap(f);
      await tester.pump();
    }
  }

  /// Long-press ⌫ clears the whole expression.
  Future<void> clearAmount(WidgetTester tester) async {
    final f = find.byKey(const Key('calc-back'));
    await tester.ensureVisible(f);
    await tester.pump();
    await tester.longPress(f);
    await tester.pump();
  }

  /// The Save button's InkWell — onTap is null while the amount is
  /// invalid.
  InkWell saveButton(WidgetTester tester) => tester.widget<InkWell>(
    find.ancestor(of: find.text('Save'), matching: find.byType(InkWell)).first,
  );

  /// The keypad pushes Category/Note/Save below the fold — scroll them
  /// into view before tapping.
  Future<void> tapCategory(WidgetTester tester, String name) async {
    final f = find.widgetWithText(ChoiceChip, name);
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pump();
  }

  Future<void> tapSave(WidgetTester tester) async {
    final f = find.text('Save');
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<void> fillExpense(
    WidgetTester tester, {
    required String amount,
    String category = 'Food',
    String? note,
  }) async {
    await typeAmount(tester, amount);
    await tapCategory(tester, category);
    if (note != null) {
      final noteField = find.byKey(const Key('txn-note'));
      await tester.ensureVisible(noteField);
      await tester.pumpAndSettle();
      await tester.enterText(noteField, note);
    }
    await tapSave(tester);
  }

  group('transactions', () {
    testWidgets('add expense shows row and updates totals', (tester) async {
      await pumpApp(tester);
      await goToWallet(tester);
      await openAddSheet(tester);
      await fillExpense(tester, amount: '250.50', note: 'Tea');

      expect(find.text('Rs 250.50'), findsWidgets); // expense stat
      expect(find.text('-Rs 250.50'), findsOneWidget); // negative net
      await tester.scrollUntilVisible(find.text('Tea'), 200);
      await tester.pumpAndSettle();
      expect(find.text('Tea'), findsOneWidget);
      // Row amount + the day's signed total in its group header.
      expect(find.text('−Rs 250.50'), findsNWidgets(2));
      await disposeApp(tester);
    });

    testWidgets('income updates income total and net stays positive', (
      tester,
    ) async {
      await pumpApp(tester);
      await goToWallet(tester);
      await openAddSheet(tester, kind: 'Add income');
      await typeAmount(tester, '85000');
      await tester.pump();
      await tapCategory(tester, 'Salary/Tuition');
      await tapSave(tester);
      await tester.pumpAndSettle();

      // Income stat is unsigned; Net shows +Rs 85,000 above, row shows it below.
      expect(find.text('Rs 85,000'), findsOneWidget);
      expect(find.text('+Rs 85,000'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Salary/Tuition'), 200);
      await tester.pumpAndSettle();
      expect(find.text('+Rs 85,000'), findsWidgets);
      await disposeApp(tester);
    });

    testWidgets('edit transaction updates amount and note', (tester) async {
      final foodId = await categoryId('Food');
      await repo.addTransaction(
        day: '2026-03-10',
        amountPaisa: 25050,
        kind: 'expense',
        categoryId: foodId,
        note: 'Tea',
      );
      await pumpApp(tester);
      await goToWallet(tester);

      await tester.scrollUntilVisible(find.text('Tea'), 200);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tea'));
      await tester.pumpAndSettle();
      expect(find.text('Edit transaction'), findsOneWidget);
      await clearAmount(tester);
      await typeAmount(tester, '300');
      final editNote = find.byKey(const Key('txn-note'));
      await tester.ensureVisible(editNote);
      await tester.pumpAndSettle();
      await tester.enterText(editNote, 'Tea + snack');
      await tapSave(tester);
      await tester.pumpAndSettle();

      expect(find.text('Tea + snack'), findsOneWidget);
      // Row amount + the day's signed total in its group header.
      expect(find.text('−Rs 300'), findsNWidgets(2));
      final rows = await db.select(db.transactions).get();
      expect(rows.single.amountPaisa, 30000);
      await disposeApp(tester);
    });

    testWidgets('delete shows undo snackbar that restores the row', (
      tester,
    ) async {
      final foodId = await categoryId('Food');
      await repo.addTransaction(
        day: '2026-03-10',
        amountPaisa: 25050,
        kind: 'expense',
        categoryId: foodId,
        note: 'Tea',
      );
      await pumpApp(tester);
      await goToWallet(tester);

      await tester.scrollUntilVisible(find.text('Tea'), 200);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tea'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Tea'), findsNothing);
      expect(find.text('Undo'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Tea'), 200);
      expect(find.text('Tea'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('month nav: past month empty, This month jumps back', (
      tester,
    ) async {
      final foodId = await categoryId('Food');
      await repo.addTransaction(
        day: '2026-03-10',
        amountPaisa: 25050,
        kind: 'expense',
        categoryId: foodId,
      );
      await pumpApp(tester);
      await goToWallet(tester);
      expect(find.text('Tea'), findsNothing);
      await tester.scrollUntilVisible(find.text('Food'), 200);
      expect(find.text('Food'), findsWidgets);

      await tester.scrollUntilVisible(
        find.byKey(const Key('month-prev')),
        -200,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('month-prev')));
      await tester.pumpAndSettle();
      expect(find.text('February 2026'), findsOneWidget);
      expect(find.byKey(const Key('month-today')), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('No transactions in February 2026.'),
        200,
      );
      expect(find.text('No transactions in February 2026.'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byKey(const Key('month-today')),
        -200,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('month-today')));
      await tester.pumpAndSettle();
      expect(find.text('March 2026'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Food'), 200);
      expect(find.text('Food'), findsWidgets);
      await disposeApp(tester);
    });

    testWidgets('amount validation disables save on bad input', (tester) async {
      await pumpApp(tester);
      await goToWallet(tester);
      await openAddSheet(tester);
      await tapCategory(tester, 'Food');

      // '0' and over-1-crore amounts leave Save disabled.
      for (final bad in ['0', '99999999']) {
        await clearAmount(tester);
        await typeAmount(tester, bad);
        await tester.pump();
        expect(saveButton(tester).onTap == null, isTrue, reason: '"$bad"');
        expect(find.text('Add expense'), findsOneWidget);
      }

      // A valid amount re-enables it and saves.
      await clearAmount(tester);
      await typeAmount(tester, '5');
      await tester.pump();
      expect(saveButton(tester).onTap != null, isTrue);
      await tapSave(tester);
      await tester.pumpAndSettle();
      final rows = await db.select(db.transactions).get();
      expect(rows.single.amountPaisa, 500);
      await disposeApp(tester);
    });
  });

  group('edit sheet', () {
    Future<void> openEditSheet(WidgetTester tester, String note) async {
      await tester.scrollUntilVisible(find.text(note), 200);
      await tester.pumpAndSettle();
      await tester.tap(find.text(note));
      await tester.pumpAndSettle();
      expect(find.text('Edit transaction'), findsOneWidget);
    }

    String amountText(WidgetTester tester) =>
        tester.widget<Text>(find.byKey(const Key('txn-amount'))).data!;

    testWidgets('has the icon switch button, no segmented control', (
      tester,
    ) async {
      final foodId = await categoryId('Food');
      await repo.addTransaction(
        day: '2026-03-10',
        amountPaisa: 25050,
        kind: 'expense',
        categoryId: foodId,
        note: 'Tea',
      );
      await pumpApp(tester);
      await goToWallet(tester);
      await openEditSheet(tester, 'Tea');

      expect(find.byType(SegmentedSelector), findsNothing);
      expect(
        tester.getSize(find.byKey(const Key('txn-switch-kind'))),
        const Size(44, 44),
      );
      expect(find.byTooltip('Switch to income'), findsOneWidget);
      // The type icon tile shows the stored kind (expense arrow).
      expect(
        find.descendant(
          of: find.byType(TransactionSheet),
          matching: find.byIcon(LucideIcons.arrowUpRight),
        ),
        findsOneWidget,
      );
      expect(find.text('Save'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('switching type in edit keeps the amount', (tester) async {
      final foodId = await categoryId('Food');
      await repo.addTransaction(
        day: '2026-03-10',
        amountPaisa: 25050,
        kind: 'expense',
        categoryId: foodId,
        note: 'Tea',
      );
      await pumpApp(tester);
      await goToWallet(tester);
      await openEditSheet(tester, 'Tea');
      expect(amountText(tester), 'Rs 250.50');

      await tester.ensureVisible(find.byTooltip('Switch to income'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Switch to income'));
      await tester.pumpAndSettle();

      expect(amountText(tester), 'Rs 250.50');
      expect(
        find.descendant(
          of: find.byType(TransactionSheet),
          matching: find.byIcon(LucideIcons.arrowDownLeft),
        ),
        findsOneWidget,
      );
      expect(find.byTooltip('Switch to expense'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Salary/Tuition'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Food'), findsNothing);
      await disposeApp(tester);
    });

    testWidgets('shows the stored category selected', (tester) async {
      // 'Other' is the last expense chip — the strip must scroll it into
      // view AND mark it selected.
      final otherId = await categoryId('Other');
      await repo.addTransaction(
        day: '2026-03-10',
        amountPaisa: 72000,
        kind: 'expense',
        categoryId: otherId,
        note: 'Fuel fill',
      );
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await pumpApp(tester);
      await goToWallet(tester);
      await openEditSheet(tester, 'Fuel fill');

      final chip = tester.widget<ChoiceChip>(
        find.descendant(
          of: find.byKey(const Key('txn-cats')),
          matching: find.widgetWithText(ChoiceChip, 'Other'),
        ),
      );
      expect(chip.selected, isTrue);
      final selected = tester.getRect(
        find.descendant(
          of: find.byKey(const Key('txn-cats')),
          matching: find.widgetWithText(ChoiceChip, 'Other'),
        ),
      );
      final strip = tester.getRect(find.byKey(const Key('txn-cats')));
      expect(selected.left, greaterThanOrEqualTo(strip.left - 1));
      expect(selected.right, lessThanOrEqualTo(strip.right + 1));
      await disposeApp(tester);
    });

    testWidgets('an archived stored category shows as a marked chip', (
      tester,
    ) async {
      // The owner bug: a Fuel transaction whose category was archived
      // showed NO selected chip, because the strip only lists unarchived
      // categories.
      final fuelId = await repo.addCategory(name: 'Fuel', kind: 'expense');
      await repo.archiveCategory(fuelId);
      await repo.addTransaction(
        day: '2026-03-10',
        amountPaisa: 72000,
        kind: 'expense',
        categoryId: fuelId,
        note: 'Fuel fill',
      );
      await pumpApp(tester);
      await goToWallet(tester);
      await openEditSheet(tester, 'Fuel fill');

      // The archived category is prepended, selected and marked.
      final fuelChip = find.widgetWithText(ChoiceChip, 'Fuel');
      expect(fuelChip, findsOneWidget);
      expect(tester.widget<ChoiceChip>(fuelChip).selected, isTrue);
      expect(
        find.descendant(
          of: fuelChip,
          matching: find.byIcon(LucideIcons.archive),
        ),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate(
          (w) => w is Semantics && w.properties.label == 'Fuel, archived',
        ),
        findsOneWidget,
      );

      // Saving without picking another chip keeps the archived category.
      await tapSave(tester);
      var rows = await db.select(db.transactions).get();
      expect(rows.single.categoryId, fuelId);

      // Picking another chip drops the archived one; saving stores it.
      await openEditSheet(tester, 'Fuel fill');
      await tapCategory(tester, 'Food');
      expect(fuelChip, findsNothing);
      await tapSave(tester);
      rows = await db.select(db.transactions).get();
      expect(rows.single.categoryId, await categoryId('Food'));
      await disposeApp(tester);
    });

    testWidgets('fits 320 px at 1.3x text without overflow', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final foodId = await categoryId('Food');
      await repo.addTransaction(
        day: '2026-03-10',
        amountPaisa: 25050,
        kind: 'expense',
        categoryId: foodId,
        note: 'Tea',
      );
      await pumpApp(tester);
      await goToWallet(tester);
      await openEditSheet(tester, 'Tea');

      expect(tester.takeException(), null);
      await disposeApp(tester);
    });
  });

  group('budgets', () {
    testWidgets('overall budget shows warn then over states', (tester) async {
      final foodId = await categoryId('Food');
      // Budget Rs 200 (20000 paisa); spend Rs 250.50 -> over.
      await repo.setMonthlyBudget(month: '2026-03', amountPaisa: 20000);
      await repo.addTransaction(
        day: '2026-03-10',
        amountPaisa: 25050,
        kind: 'expense',
        categoryId: foodId,
      );
      await pumpApp(tester);
      await goToWallet(tester);

      await tester.scrollUntilVisible(find.text('Rs 250.50 / Rs 200'), 200);
      expect(find.text('Rs 250.50 / Rs 200'), findsOneWidget);
      final overText = tester.widget<Text>(find.text('Rs 50.50 over'));
      expect(overText.style?.color, OrbitColors.dark.alert);
      await disposeApp(tester);
    });

    testWidgets('under-budget pill uses ink text on money-tinted pill', (
      tester,
    ) async {
      final foodId = await categoryId('Food');
      await repo.setMonthlyBudget(month: '2026-03', amountPaisa: 50000);
      await repo.addTransaction(
        day: '2026-03-10',
        amountPaisa: 20000,
        kind: 'expense',
        categoryId: foodId,
      );
      await pumpApp(tester);
      await goToWallet(tester);

      await tester.scrollUntilVisible(find.text('Rs 300 left'), 200);
      final leftText = tester.widget<Text>(find.text('Rs 300 left'));
      expect(leftText.style?.color, OrbitColors.dark.ink);
      await disposeApp(tester);
    });

    testWidgets('no budget shows the set-budget prompt', (tester) async {
      await pumpApp(tester);
      await goToWallet(tester);
      expect(find.text('No budget set for this month.'), findsOneWidget);
      expect(find.byKey(const Key('set-budget')), findsOneWidget);
      await disposeApp(tester);
    });
  });

  group('hero summary', () {
    testWidgets(
      'shows hero number, hides comparison chip without previous month, '
      'colours negative net alert',
      (tester) async {
        final foodId = await categoryId('Food');
        await repo.setMonthlyBudget(month: '2026-03', amountPaisa: 50000);
        await repo.addTransaction(
          day: '2026-03-11',
          amountPaisa: 25050,
          kind: 'expense',
          categoryId: foodId,
        );
        await pumpApp(tester);
        await goToWallet(tester);

        expect(find.text('Spent this month'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(WalletSummaryCard),
            matching: find.text('Rs 250.50'),
          ),
          findsOneWidget,
        );
        expect(find.text('Rs 249.50 left of Rs 500 budget'), findsOneWidget);
        // No previous month expenses -> comparison chip hidden.
        expect(find.textContaining('vs Feb'), findsNothing);
        // Net is negative and coloured alert.
        final netText = tester.widget<Text>(find.text('-Rs 250.50'));
        expect(netText.style?.color, OrbitColors.dark.alert);
        await disposeApp(tester);
      },
    );

    testWidgets(
      'shows comparison chip in onBlock when previous month has spend',
      (tester) async {
        final foodId = await categoryId('Food');
        await repo.addTransaction(
          day: '2026-02-10',
          amountPaisa: 20000,
          kind: 'expense',
          categoryId: foodId,
        );
        await repo.addTransaction(
          day: '2026-03-11',
          amountPaisa: 30000,
          kind: 'expense',
          categoryId: foodId,
        );
        await pumpApp(tester);
        await goToWallet(tester);

        expect(find.text('50% vs Feb'), findsOneWidget);
        final chipText = tester.widget<Text>(find.text('50% vs Feb'));
        // Never coloured alert even when spending increased. Mono hero is a
        // flat surface, so its on-block text is ink (not the dark onBlock).
        expect(
          chipText.style?.color,
          OrbitColors.dark.onBlockFill(OrbitColors.dark.money),
        );
        expect(
          find.descendant(
            of: find.byType(WalletSummaryCard),
            matching: find.byIcon(LucideIcons.arrowUp),
          ),
          findsOneWidget,
        );

        // Navigating to previous month switches caption to "Spent in February 2026".
        await tester.tap(find.byKey(const Key('month-prev')));
        await tester.pumpAndSettle();
        expect(find.text('Spent in February 2026'), findsOneWidget);
        await disposeApp(tester);
      },
    );
  });

  group('where it went breakdown card', () {
    testWidgets('hidden when there is no expense this month', (tester) async {
      final salaryId = await categoryId('Salary/Tuition', kind: 'income');
      await repo.addTransaction(
        day: '2026-03-10',
        amountPaisa: 500000,
        kind: 'income',
        categoryId: salaryId,
      );
      await pumpApp(tester);
      await goToWallet(tester);

      expect(find.byKey(const Key('where-it-went-card')), findsNothing);
      expect(find.text('Where it went'), findsNothing);
      await disposeApp(tester);
    });

    testWidgets('sums categories beyond top 4 into Other with 6 categories', (
      tester,
    ) async {
      final foodId = await categoryId('Food');
      final transportId = await categoryId('Transport');
      final billsId = await categoryId('Bills');
      final shoppingId = await categoryId('Shopping');
      final healthId = await categoryId('Health');
      final educationId = await categoryId('Education');

      // Top 4: Food (6000), Transport (4000), Bills (3000), Shopping (2000).
      // Remaining 2: Health (600) + Education (400) = Other (1000 Rs = 100000 paisa).
      // Total = 16000 Rs -> Rs 16K.
      await repo.addTransaction(
        day: '2026-03-01',
        amountPaisa: 600000,
        kind: 'expense',
        categoryId: foodId,
      );
      await repo.addTransaction(
        day: '2026-03-02',
        amountPaisa: 400000,
        kind: 'expense',
        categoryId: transportId,
      );
      await repo.addTransaction(
        day: '2026-03-03',
        amountPaisa: 300000,
        kind: 'expense',
        categoryId: billsId,
      );
      await repo.addTransaction(
        day: '2026-03-04',
        amountPaisa: 200000,
        kind: 'expense',
        categoryId: shoppingId,
      );
      await repo.addTransaction(
        day: '2026-03-05',
        amountPaisa: 60000,
        kind: 'expense',
        categoryId: healthId,
      );
      await repo.addTransaction(
        day: '2026-03-06',
        amountPaisa: 40000,
        kind: 'expense',
        categoryId: educationId,
      );

      await pumpApp(tester);
      await goToWallet(tester);

      await tester.scrollUntilVisible(
        find.byKey(const Key('where-it-went-card')),
        200,
      );
      await tester.pumpAndSettle();

      expect(find.text('Where it went'), findsOneWidget);
      expect(find.text('Rs 16K'), findsOneWidget);
      expect(find.text('Breakdown'), findsOneWidget);

      await tester.scrollUntilVisible(find.text('Other'), 200);
      await tester.pumpAndSettle();
      final card = find.byKey(const Key('where-it-went-card'));
      expect(
        find.descendant(of: card, matching: find.text('Other')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.text('Rs 1,000')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.text('Health')),
        findsNothing,
      );
      expect(
        find.descendant(of: card, matching: find.text('Education')),
        findsNothing,
      );
      await disposeApp(tester);
    });
  });

  group('manage screen', () {
    Future<void> openManage(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('wallet-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Manage categories & budgets'));
      await tester.pumpAndSettle();
      expect(find.text('Categories'), findsWidgets);
    }

    Future<void> openManageBudgets(WidgetTester tester) async {
      await openManage(tester);
      await tester.tap(find.byKey(const Key('manage-tab-1')));
      await tester.pumpAndSettle();
      expect(find.text('Budgets'), findsWidgets);
    }

    Future<void> openCategorySheet(WidgetTester tester, int id) async {
      final row = find.byKey(Key('cat-row-$id'));
      await tester.scrollUntilVisible(row, 200);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();
    }

    testWidgets('title fits 320 px at 1.3x text', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await pumpApp(tester);
      await goToWallet(tester);
      await openManage(tester);

      expect(find.text('Categories'), findsWidgets);
      expect(tester.takeException(), null);
      await disposeApp(tester);
    });

    testWidgets('opens with the two tabs and grouped section labels', (
      tester,
    ) async {
      await pumpApp(tester);
      await goToWallet(tester);
      await openManage(tester);

      expect(find.text('EXPENSE'), findsOneWidget);
      expect(find.text('INCOME'), findsOneWidget);
      expect(find.byKey(const Key('manage-tab-0')), findsOneWidget);
      expect(find.byKey(const Key('manage-tab-1')), findsOneWidget);
      // Every row is tappable — the per-row action icons are gone.
      final foodId = await categoryId('Food');
      expect(find.byKey(Key('cat-row-$foodId')), findsOneWidget);
      expect(find.byIcon(LucideIcons.pencil), findsNothing);
      expect(find.byIcon(LucideIcons.trash2), findsNothing);
      await disposeApp(tester);
    });

    testWidgets('a row shows its monthly entry count and opens the sheet', (
      tester,
    ) async {
      final foodId = await categoryId('Food');
      await repo.addTransaction(
        day: '2026-03-10',
        amountPaisa: 100,
        kind: 'expense',
        categoryId: foodId,
      );
      await pumpApp(tester);
      await goToWallet(tester);
      await openManage(tester);

      expect(find.text('1 entry this month'), findsOneWidget);
      await openCategorySheet(tester, foodId);
      expect(find.text('Edit category'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('add and rename a category through the sheets', (
      tester,
    ) async {
      await pumpApp(tester);
      await goToWallet(tester);
      await openManage(tester);

      await tester.scrollUntilVisible(
        find.byKey(const Key('add-category-expense')),
        200,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('add-category-expense')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('cat-name')), 'Pets');
      await tester.ensureVisible(find.byKey(const Key('cat-save')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('cat-save')));
      await tester.pumpAndSettle();
      expect(find.text('Pets'), findsWidgets);

      final petsId = await categoryId('Pets');
      final nameFinder = find.byKey(Key('settings-row-title-Pets'));
      await tester.scrollUntilVisible(nameFinder, -200);
      await tester.pumpAndSettle();
      await openCategorySheet(tester, petsId);
      await tester.enterText(find.byKey(const Key('cat-name')), 'Pet care');
      await tester.ensureVisible(find.byKey(const Key('cat-save')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('cat-save')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(Key('settings-row-title-Pet care'))).data,
        'Pet care',
      );
      await disposeApp(tester);
    });

    testWidgets('a category saved with an emoji renders it on Wallet', (
      tester,
    ) async {
      await pumpApp(tester);
      await goToWallet(tester);
      await openManage(tester);

      await tester.scrollUntilVisible(
        find.byKey(const Key('add-category-expense')),
        200,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('add-category-expense')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('cat-name')), 'Pets');
      await tester.tap(find.byKey(const Key('glyph-tab-emoji')));
      await tester.pump();
      final emojiTile = find.byKey(const Key('glyph-emoji-🐶'));
      await tester.ensureVisible(emojiTile);
      await tester.pumpAndSettle();
      await tester.tap(emojiTile);
      await tester.pump();
      await tester.ensureVisible(find.byKey(const Key('cat-save')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('cat-save')));
      await tester.pumpAndSettle();

      final petsId = await categoryId('Pets');
      final rows = await (db.select(
        db.moneyCategories,
      )..where((t) => t.id.equals(petsId))).get();
      expect(rows.single.icon, '🐶');

      // Manage row renders the emoji (OrbitGlyph), not a Lucide icon.
      final nameFinder = find.byKey(Key('cat-row-$petsId'));
      await tester.scrollUntilVisible(nameFinder, -200);
      await tester.pumpAndSettle();
      expect(find.text('🐶'), findsWidgets);
      await disposeApp(tester);
    });

    testWidgets('delete is disabled and explains why when in use', (
      tester,
    ) async {
      final foodId = await categoryId('Food');
      await repo.addTransaction(
        day: '2026-03-10',
        amountPaisa: 100,
        kind: 'expense',
        categoryId: foodId,
      );
      await pumpApp(tester);
      await goToWallet(tester);
      await openManage(tester);
      await openCategorySheet(tester, foodId);

      expect(
        find.text('In use, so it can only be archived. Past entries keep it.'),
        findsOneWidget,
      );
      final delete = tester.widget<OrbitButton>(
        find.byKey(const Key('cat-delete')),
      );
      expect(delete.onPressed, equals(null));
      // Archive stays available and keeps the category.
      expect(
        tester
            .widget<OrbitButton>(find.byKey(const Key('cat-archive')))
            .onPressed,
        isNot(equals(null)),
      );
      await tester.tap(find.byKey(const Key('cat-archive')));
      await tester.pumpAndSettle();
      expect(find.text('Archived (1)'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('delete is disabled when only a budget row uses it', (
      tester,
    ) async {
      final foodId = await categoryId('Food');
      await repo.setCategoryBudget(
        month: '2026-03',
        categoryId: foodId,
        amountPaisa: 5000,
      );
      await pumpApp(tester);
      await goToWallet(tester);
      await openManage(tester);
      await openCategorySheet(tester, foodId);

      expect(
        tester.widget<OrbitButton>(find.byKey(const Key('cat-delete'))).onPressed,
        equals(null),
      );
      await disposeApp(tester);
    });

    testWidgets('an unused category can be deleted', (tester) async {
      final tagId = await repo.addCategory(name: 'Unused', kind: 'expense');
      await pumpApp(tester);
      await goToWallet(tester);
      await openManage(tester);
      await openCategorySheet(tester, tagId);

      final delete = tester.widget<OrbitButton>(
        find.byKey(const Key('cat-delete')),
      );
      expect(delete.onPressed, isNot(equals(null)));
      await tester.tap(find.byKey(const Key('cat-delete')));
      await tester.pumpAndSettle();
      final rows = await (db.select(
        db.moneyCategories,
      )..where((t) => t.id.equals(tagId))).get();
      expect(rows, isEmpty);
      await disposeApp(tester);
    });

    testWidgets('set a category budget and remove it again', (tester) async {
      final foodId = await categoryId('Food');
      await pumpApp(tester);
      await goToWallet(tester);
      await openManageBudgets(tester);

      await tester.tap(find.byKey(Key('budget-row-$foodId')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('budget-quick-1000')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('budget-save')));
      await tester.pumpAndSettle();

      var budgets = await db.select(db.categoryBudgets).get();
      expect(budgets.single.amountPaisa, 100000);
      await tester.tap(find.byKey(Key('budget-row-$foodId')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('budget-remove')));
      await tester.pumpAndSettle();
      budgets = await db.select(db.categoryBudgets).get();
      expect(budgets, isEmpty);
      await disposeApp(tester);
    });

    testWidgets('set the overall budget from the overall card', (
      tester,
    ) async {
      await pumpApp(tester);
      await goToWallet(tester);
      await openManageBudgets(tester);

      await tester.tap(find.byKey(const Key('overall-budget-card')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('budget-amount')), '5000');
      await tester.tap(find.byKey(const Key('budget-save')));
      await tester.pumpAndSettle();

      final budgets = await db.select(db.monthlyBudgets).get();
      expect(budgets.single.amountPaisa, 500000);
      expect(find.text('of Rs 5,000'), findsOneWidget);
      expect(find.text('Rs 0'), findsWidgets);
      await disposeApp(tester);
    });

    testWidgets('copy-last-month flows through the chip label', (tester) async {
      await repo.setMonthlyBudget(month: '2026-02', amountPaisa: 15000);
      final foodId = await categoryId('Food');
      await repo.setCategoryBudget(
        month: '2026-02',
        categoryId: foodId,
        amountPaisa: 5000,
      );
      await pumpApp(tester);
      await goToWallet(tester);
      await openManageBudgets(tester);

      expect(find.text('Copy Feb'), findsOneWidget);
      await tester.tap(find.byKey(const Key('copy-last-month')));
      await tester.pumpAndSettle();
      expect(find.text('Copied from Feb'), findsOneWidget);
      expect(find.text('Rs 0 / Rs 50'), findsOneWidget);

      final overall = await db.select(db.monthlyBudgets).get();
      final march = overall.firstWhere((b) => b.month == '2026-03');
      expect(march.amountPaisa, 15000);
      await disposeApp(tester);
    });

    testWidgets('overall card shows the over badge and alert days line', (
      tester,
    ) async {
      final foodId = await categoryId('Food');
      await repo.setMonthlyBudget(month: '2026-03', amountPaisa: 20000);
      await repo.addTransaction(
        day: '2026-03-10',
        amountPaisa: 25050,
        kind: 'expense',
        categoryId: foodId,
      );
      await pumpApp(tester);
      await goToWallet(tester);
      await openManageBudgets(tester);

      final over = tester.widget<Text>(find.text('Rs 50.50 over'));
      expect(over.style?.color, OrbitColors.dark.alert);
      expect(
        find.text('20 days left · already over, so new spending adds to it'),
        findsOneWidget,
      );
      expect(find.text('Rs 250.50'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('unbudgeted row shows spent text and a Set chip', (
      tester,
    ) async {
      final foodId = await categoryId('Food');
      await repo.addTransaction(
        day: '2026-03-10',
        amountPaisa: 680000,
        kind: 'expense',
        categoryId: foodId,
      );
      await pumpApp(tester);
      await goToWallet(tester);
      await openManageBudgets(tester);

      expect(find.text('Rs 6,800 spent'), findsOneWidget);
      expect(find.text('Set'), findsWidgets);
      await disposeApp(tester);
    });

    testWidgets('no overflow at 320 px and 1.3x text', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final foodId = await categoryId('Food');
      await repo.setMonthlyBudget(month: '2026-03', amountPaisa: 20000);
      await repo.setCategoryBudget(
        month: '2026-03',
        categoryId: foodId,
        amountPaisa: 150000,
      );
      await repo.addTransaction(
        day: '2026-03-10',
        amountPaisa: 12500050,
        kind: 'expense',
        categoryId: foodId,
      );
      await pumpApp(tester);
      await goToWallet(tester);
      await openManage(tester);
      expect(tester.takeException(), null);

      await tester.tap(find.byKey(const Key('manage-tab-1')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), null);

      await tester.tap(find.byKey(Key('budget-row-$foodId')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), null);
      await disposeApp(tester);
    });
  });

  group('restyle', () {
    testWidgets('spent hero shrinks by formatted length (38/32/28 tiers)', (
      tester,
    ) async {
      final foodId = await categoryId('Food');
      // "Rs 1,25,000.50" = 14 chars -> small tier (blockNumber, 28).
      await repo.addTransaction(
        day: '2026-03-10',
        amountPaisa: 12500050,
        kind: 'expense',
        categoryId: foodId,
      );
      await pumpApp(tester);
      await goToWallet(tester);

      final big = tester.widget<Text>(
        find.descendant(
          of: find.byType(WalletSummaryCard),
          matching: find.text('Rs 1,25,000.50'),
        ),
      );
      expect(big.style?.fontSize, OrbitText.standard.blockNumber.fontSize);
      await disposeApp(tester);
    });

    testWidgets('spent hero uses the base size for a short amount', (
      tester,
    ) async {
      final foodId = await categoryId('Food');
      // "Rs 8,370" = 8 chars -> base tier (heroNumber).
      await repo.addTransaction(
        day: '2026-03-10',
        amountPaisa: 837000,
        kind: 'expense',
        categoryId: foodId,
      );
      await pumpApp(tester);
      await goToWallet(tester);

      final base = tester.widget<Text>(
        find.descendant(
          of: find.byType(WalletSummaryCard),
          matching: find.text('Rs 8,370'),
        ),
      );
      expect(base.style?.fontSize, OrbitText.standard.heroNumber.fontSize);
      await disposeApp(tester);
    });

    testWidgets('over-budget line uses alert', (tester) async {
      final foodId = await categoryId('Food');
      await repo.setMonthlyBudget(month: '2026-03', amountPaisa: 20000);
      await repo.addTransaction(
        day: '2026-03-10',
        amountPaisa: 25050,
        kind: 'expense',
        categoryId: foodId,
      );
      await pumpApp(tester);
      await goToWallet(tester);

      final overLine = tester.widget<Text>(
        find.text('Rs 50.50 over Rs 200 budget'),
      );
      expect(overLine.style?.color, OrbitColors.dark.alert);
      await disposeApp(tester);
    });

    testWidgets('donut uses grey shades in order of size, Other last', (
      tester,
    ) async {
      final colors = OrbitColors.dark;
      final foodId = await categoryId('Food');
      final transportId = await categoryId('Transport');
      final billsId = await categoryId('Bills');
      final shoppingId = await categoryId('Shopping');
      final healthId = await categoryId('Health');
      final spends = <(int, int)>[
        (foodId, 600000),
        (transportId, 400000),
        (billsId, 300000),
        (shoppingId, 200000),
        (healthId, 60000),
      ];
      for (final (categoryId, amount) in spends) {
        await repo.addTransaction(
          day: '2026-03-01',
          amountPaisa: amount,
          kind: 'expense',
          categoryId: categoryId,
        );
      }
      await pumpApp(tester);
      await goToWallet(tester);

      final donut = tester.widget<DonutChart>(
        find.descendant(
          of: find.byKey(const Key('where-it-went-card')),
          matching: find.byType(DonutChart),
        ),
      );
      expect(donut.segments.map((s) => s.color).toList(), [
        colors.ink,
        colors.text2,
        colors.text3,
        colors.disabled,
        colors.line,
      ]);
      await disposeApp(tester);
    });

    testWidgets('next-month arrow is disabled on the current month', (
      tester,
    ) async {
      await pumpApp(tester);
      await goToWallet(tester);

      final arrow = tester.widget<Icon>(
        find.descendant(
          of: find.byKey(const Key('month-next')),
          matching: find.byType(Icon),
        ),
      );
      expect(arrow.color, OrbitColors.dark.disabled);
      await disposeApp(tester);
    });

    testWidgets('renders at 320 px with 1.3x text without overflow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final foodId = await categoryId('Food');
      await repo.setMonthlyBudget(month: '2026-03', amountPaisa: 20000);
      await repo.addTransaction(
        day: '2026-03-10',
        amountPaisa: 12500050,
        kind: 'expense',
        categoryId: foodId,
        note: 'A long note that has to be cut to a single line',
      );
      await pumpApp(tester);
      await goToWallet(tester);

      expect(tester.takeException(), null);
      await disposeApp(tester);
    });

    testWidgets('amount groups lakh live and saves exact paisa', (
      tester,
    ) async {
      await pumpApp(tester);
      await goToWallet(tester);
      await openAddSheet(tester);

      await typeAmount(tester, '125000.5');
      await tester.pump();
      expect(
        tester.widget<Text>(find.byKey(const Key('txn-amount'))).data,
        'Rs 1,25,000.50',
      );

      await tapCategory(tester, 'Food');
      await tapSave(tester);
      await tester.pumpAndSettle();

      final rows = await db.select(db.transactions).get();
      expect(rows.single.amountPaisa, 12500050);
      await disposeApp(tester);
    });

    testWidgets('tapping a category chip selects only that chip', (
      tester,
    ) async {
      await pumpApp(tester);
      await goToWallet(tester);
      await openAddSheet(tester);

      await tapCategory(tester, 'Transport');

      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Transport'))
            .selected,
        isTrue,
      );
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Food'))
            .selected,
        isFalse,
      );
      await disposeApp(tester);
    });

    testWidgets('income switch swaps the chips and drops the expense pick', (
      tester,
    ) async {
      await pumpApp(tester);
      await goToWallet(tester);
      await openAddSheet(tester);

      await tapCategory(tester, 'Food');
      await tester.ensureVisible(find.byTooltip('Switch to income'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Switch to income'));
      await tester.pumpAndSettle();

      expect(find.widgetWithText(ChoiceChip, 'Food'), findsNothing);
      final salary = tester.widget<ChoiceChip>(
        find.widgetWithText(ChoiceChip, 'Salary/Tuition'),
      );
      expect(salary.selected, isFalse);
      await disposeApp(tester);
    });

    testWidgets('wallet donut has a surface2 track and a Total centre line', (
      tester,
    ) async {
      final colors = OrbitColors.dark;
      final foodId = await categoryId('Food');
      await repo.addTransaction(
        day: '2026-03-01',
        amountPaisa: 25050,
        kind: 'expense',
        categoryId: foodId,
      );
      await pumpApp(tester);
      await goToWallet(tester);

      final donut = tester.widget<DonutChart>(
        find.descendant(
          of: find.byKey(const Key('where-it-went-card')),
          matching: find.byType(DonutChart),
        ),
      );
      expect(donut.trackColor, colors.surface2);
      expect(donut.centerCaption, 'Total');
      await disposeApp(tester);
    });

    testWidgets('header More button is the shared button and opens the menu', (
      tester,
    ) async {
      await pumpApp(tester);
      await goToWallet(tester);

      final button = find.descendant(
        of: find.byKey(const Key('wallet-menu')),
        matching: find.byType(OrbitHeaderButton),
      );
      expect(button, findsOneWidget);
      // The shared button sits under IgnorePointer on purpose: the tap
      // falls through to the menu's own gesture, so the button itself is
      // not in the hit path.
      await tester.tap(button, warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(find.text('Manage categories & budgets'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('add sheet at 320 px, 1.3x text and open keyboard fits', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await pumpApp(tester);
      await goToWallet(tester);
      // Keyboard opens after navigation (the nav bar hides under it).
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      await openAddSheet(tester);

      expect(tester.takeException(), null);
      await disposeApp(tester);
    });

    Future<void> pumpSheetAt(
      WidgetTester tester,
      Size size, {
      double textScale = 1,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpApp(tester);
      await goToWallet(tester);
      await openAddSheet(tester);
    }

    for (final size in const [Size(320, 640), Size(411, 891)]) {
      testWidgets('add sheet top stays below the status bar at '
          '${size.width.toInt()}x${size.height.toInt()}', (tester) async {
        // Fake status bar: 24 logical px (viewPadding.top).
        tester.view.viewPadding = const FakeViewPadding(top: 24);
        addTearDown(tester.view.resetViewPadding);
        await pumpSheetAt(tester, size);

        final rect = tester.getRect(find.byType(TransactionSheet));
        expect(rect.top, greaterThanOrEqualTo(24));
        expect(rect.bottom, lessThanOrEqualTo(size.height));
        expect(tester.takeException(), null);
        await disposeApp(tester);
      });
    }

    testWidgets('switch pill sits in the header row next to the title', (
      tester,
    ) async {
      await pumpApp(tester);
      await goToWallet(tester);
      await openAddSheet(tester);

      final title = tester.getRect(find.text('Add expense'));
      final pill = tester.getRect(find.byKey(const Key('txn-switch-kind')));
      final close = tester.getRect(find.byKey(const Key('txn-close')));
      // Same row: vertical centres line up with the title, pill is to the
      // right of it and before close.
      expect(pill.center.dy, closeTo(title.center.dy, 1));
      expect(pill.left, greaterThan(title.right));
      expect(pill.right, lessThanOrEqualTo(close.left));
      await disposeApp(tester);
    });

    testWidgets('switch pill is an icon-only 44 px square with a tooltip', (
      tester,
    ) async {
      await pumpApp(tester);
      await goToWallet(tester);
      await openAddSheet(tester);

      expect(
        tester.getSize(find.byKey(const Key('txn-switch-kind'))),
        const Size(44, 44),
      );
      expect(find.byTooltip('Switch to income'), findsOneWidget);
      expect(find.text('Switch to income'), findsNothing);
      await disposeApp(tester);
    });

    testWidgets('title stays on one line at 320 px and 1.3x text', (
      tester,
    ) async {
      await pumpSheetAt(tester, const Size(320, 640), textScale: 1.3);

      final title = tester.getSize(find.text('Add expense'));
      final pill = tester.getSize(find.byKey(const Key('txn-switch-kind')));
      // One line of title stays well under two lines' height.
      expect(title.height, lessThan(pill.height * 1.5));
      expect(tester.takeException(), null);
      await disposeApp(tester);
    });

    testWidgets('category chips form two rows that scroll horizontally', (
      tester,
    ) async {
      await pumpSheetAt(tester, const Size(320, 640));

      // Exactly two chip rows under the strip's single Column.
      final rows = find.descendant(
        of: find.byKey(const Key('txn-cats')),
        matching: find.byType(Row),
      );
      expect(rows, findsNWidgets(2));

      final first = tester.getRect(find.widgetWithText(ChoiceChip, 'Food'));
      final second = tester.getRect(
        find.widgetWithText(ChoiceChip, 'Transport'),
      );
      final third = tester.getRect(find.widgetWithText(ChoiceChip, 'Bills'));
      expect(second.top, greaterThan(first.bottom));
      expect(third.top, closeTo(first.top, 1));
      expect(third.left, greaterThan(first.right));

      // Order preserved: top row even indices, bottom row odd indices.
      final strip = find.byKey(const Key('txn-cats'));
      expect(tester.getRect(strip).width, lessThanOrEqualTo(320));

      final before = tester.getRect(find.widgetWithText(ChoiceChip, 'Bills'));
      await tester.drag(strip, const Offset(-150, 0));
      await tester.pumpAndSettle();
      final after = tester.getRect(find.widgetWithText(ChoiceChip, 'Bills'));
      expect(after.left, lessThan(before.left));
      // Both rows moved together.
      final afterFood = tester.getRect(find.widgetWithText(ChoiceChip, 'Food'));
      expect(afterFood.left, lessThan(first.left));
      await disposeApp(tester);
    });

    testWidgets('edit mode scrolls the selected chip into view', (
      tester,
    ) async {
      // 7 expense categories on a 320px sheet leave the last chip off-screen.
      final otherId = await categoryId('Other');
      await repo.addTransaction(
        day: '2026-03-10',
        amountPaisa: 1000,
        kind: 'expense',
        categoryId: otherId,
        note: 'Last chip',
      );
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await pumpApp(tester);
      await goToWallet(tester);
      await tester.scrollUntilVisible(find.text('Last chip'), 200);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Last chip'));
      await tester.pumpAndSettle();

      final selected = tester.getRect(
        find.descendant(
          of: find.byKey(const Key('txn-cats')),
          matching: find.widgetWithText(ChoiceChip, 'Other'),
        ),
      );
      final strip = tester.getRect(find.byKey(const Key('txn-cats')));
      expect(selected.left, greaterThanOrEqualTo(strip.left - 1));
      expect(selected.right, lessThanOrEqualTo(strip.right + 1));
      await disposeApp(tester);
    });

    testWidgets('date pill opens an overlay of days with no future', (
      tester,
    ) async {
      await pumpApp(tester);
      await goToWallet(tester);
      await openAddSheet(tester);

      expect(
        find.descendant(
          of: find.byKey(const Key('txn-date')),
          matching: find.text('Today'),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('txn-date-picker')), findsNothing);

      await tester.tap(find.byKey(const Key('txn-date')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('txn-date-picker')), findsOneWidget);
      // Dates only, newest first: today is the top row, nothing after it.
      expect(find.byKey(const Key('txn-date-item-2026-03-11')), findsOneWidget);
      expect(find.byKey(const Key('txn-date-item-2026-03-12')), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('txn-date-picker')),
          matching: find.text('Today'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), null);
      await disposeApp(tester);
    });

    testWidgets('date overlay picks Yesterday and Save stores that day', (
      tester,
    ) async {
      await pumpApp(tester);
      await goToWallet(tester);
      await openAddSheet(tester);

      await tester.tap(find.byKey(const Key('txn-date')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('txn-date-item-2026-03-10')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('txn-date-picker')), findsNothing);
      expect(find.text('Yesterday'), findsOneWidget);

      await typeAmount(tester, '120');
      await tapCategory(tester, 'Food');
      await tapSave(tester);
      await tester.pumpAndSettle();

      final rows = await db.select(db.transactions).get();
      expect(rows.single.day, '2026-03-10');
      expect(rows.single.amountPaisa, 12000);
      await disposeApp(tester);
    });

    testWidgets('tapping outside the date overlay closes it without picking', (
      tester,
    ) async {
      await pumpApp(tester);
      await goToWallet(tester);
      await openAddSheet(tester);

      await tester.tap(find.byKey(const Key('txn-date')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('txn-date-picker')), findsOneWidget);

      await tester.tapAt(const Offset(6, 6));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('txn-date-picker')), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('txn-date')),
          matching: find.text('Today'),
        ),
        findsOneWidget,
      );
      await disposeApp(tester);
    });

    testWidgets('editing an entry older than the window keeps its own day', (
      tester,
    ) async {
      final foodId = await categoryId('Food');
      // Older than the 366-day window ending on 2026-03-11.
      await repo.addTransaction(
        day: '2025-01-05',
        amountPaisa: 5000,
        kind: 'expense',
        categoryId: foodId,
        note: 'Old tea',
      );
      final row = (await db.select(db.transactions).get()).single;
      await pumpApp(tester);
      await goToWallet(tester);
      final context = tester.element(find.byType(Scaffold).first);
      unawaited(TransactionSheet.show(context, day: row.day, existing: row));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('txn-date')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('txn-date')));
      await tester.pumpAndSettle();

      // The entry's own day is appended after the window, at the bottom.
      final item = find.byKey(const Key('txn-date-item-2025-01-05'));
      await tester.scrollUntilVisible(
        item,
        500,
        scrollable: find.descendant(
          of: find.byKey(const Key('txn-date-list')),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.tap(item);
      await tester.pumpAndSettle();
      await tapSave(tester);
      await tester.pumpAndSettle();

      final rows = await db.select(db.transactions).get();
      expect(rows.single.day, '2025-01-05');
      await disposeApp(tester);
    });

    testWidgets('date overlay at 1.3x text does not overflow', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await pumpApp(tester);
      await goToWallet(tester);
      await openAddSheet(tester);
      await tester.ensureVisible(find.byKey(const Key('txn-date')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('txn-date')));
      await tester.pumpAndSettle();

      expect(tester.takeException(), null);
      await disposeApp(tester);
    });

    testWidgets('date pill is 36 px and the overlay is compact', (
      tester,
    ) async {
      await pumpApp(tester);
      await goToWallet(tester);
      await openAddSheet(tester);

      final pill = tester.getRect(find.byKey(const Key('txn-date')));
      expect(pill.height, OrbitSizes.datePillHeight);

      await tester.tap(find.byKey(const Key('txn-date')));
      await tester.pumpAndSettle();

      final picker = tester.getRect(find.byKey(const Key('txn-date-picker')));
      expect(picker.width, OrbitSizes.dayPickerWidth);
      // At most five 36 px rows; never taller than the space above the
      // keypad — the whole card sits above the pill, which is above it.
      expect(picker.height, lessThanOrEqualTo(OrbitSizes.dayPickerHeight));
      expect(picker.height, greaterThan(OrbitSizes.dayPickerRow * 3));
      expect(picker.bottom, lessThanOrEqualTo(pill.top));
      expect(picker.right, closeTo(pill.right, 1.5));
      final keypadTop = tester.getRect(find.byKey(const Key('calc-0'))).top;
      expect(picker.bottom, lessThanOrEqualTo(keypadTop));

      // Rows are 36 px.
      expect(
        tester
            .getSize(find.byKey(const Key('txn-date-item-2026-03-11')))
            .height,
        OrbitSizes.dayPickerRow,
      );
      await disposeApp(tester);
    });
  });

  group('wallet FAB speed dial', () {
    testWidgets('closed it is the Add transaction FAB, icon only', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpApp(tester);
      await goToWallet(tester);

      expect(find.byKey(const Key('create-menu-open')), findsOneWidget);
      expect(find.bySemanticsLabel('Add transaction'), findsOneWidget);
      // Icon only: no floating labels while closed.
      expect(find.text('Add expense'), findsNothing);
      expect(find.text('Add income'), findsNothing);
      handle.dispose();
      await disposeApp(tester);
    });

    testWidgets('opens Expense above and Income left, both 56px', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpApp(tester);
      await goToWallet(tester);

      await tester.tap(find.byKey(const Key('create-menu-open')));
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('Add expense'), findsOneWidget);
      expect(find.bySemanticsLabel('Add income'), findsOneWidget);
      // No floating label chips on the compact dial.
      expect(find.text('Add expense'), findsNothing);
      expect(find.text('Add income'), findsNothing);

      final fab = tester.getRect(find.byKey(const Key('create-menu-open')));
      final expense = tester.getRect(dialButton('Add expense'));
      final income = tester.getRect(dialButton('Add income'));
      for (final rect in [expense, income]) {
        expect(rect.width, CreateMenu.compactDialSize);
        expect(rect.height, CreateMenu.compactDialSize);
        expect(rect.width, 56);
      }
      expect(expense.center.dx, closeTo(fab.center.dx, 1));
      expect(expense.bottom <= fab.top - CreateMenu.dialGap, isTrue);
      expect(income.center.dy, closeTo(fab.center.dy, 1));
      expect(income.right <= fab.left - CreateMenu.dialGap, isTrue);
      handle.dispose();
      await disposeApp(tester);
    });

    testWidgets('layer uses the fab radius (12)', (tester) async {
      await pumpApp(tester);
      await goToWallet(tester);
      await tester.tap(find.byKey(const Key('create-menu-open')));
      await tester.pumpAndSettle();

      final container = tester
          .widgetList<Container>(
            find.descendant(
              of: dialButton('Add expense'),
              matching: find.byType(Container),
            ),
          )
          .firstWhere(
            (c) =>
                c.decoration is ShapeDecoration &&
                (c.decoration! as ShapeDecoration).color != null,
          );
      final decoration = container.decoration! as ShapeDecoration;
      final shape = decoration.shape as RoundedSuperellipseBorder;
      expect(
        shape.borderRadius,
        BorderRadius.circular(OrbitRadius.tokenValues['fab']!),
      );
      await disposeApp(tester);
    });

    testWidgets('the scrim closes the dial without opening a sheet', (
      tester,
    ) async {
      await pumpApp(tester);
      await goToWallet(tester);
      await tester.tap(find.byKey(const Key('create-menu-open')));
      await tester.pumpAndSettle();

      await tester.tapAt(const Offset(6, 6));
      await tester.pumpAndSettle();

      expect(dialButton('Add expense'), findsNothing);
      expect(find.byKey(const Key('txn-amount')), findsNothing);
      await disposeApp(tester);
    });

    testWidgets('system Back closes the dial first', (tester) async {
      await pumpApp(tester);
      await goToWallet(tester);
      await tester.tap(find.byKey(const Key('create-menu-open')));
      await tester.pumpAndSettle();
      expect(dialButton('Add expense'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(dialButton('Add expense'), findsNothing);
      expect(find.byKey(const Key('create-menu-open')), findsOneWidget);
      expect(tester.takeException(), equals(null));
      await disposeApp(tester);
    });

    testWidgets('expense opens the sheet preset to expense', (tester) async {
      await pumpApp(tester);
      await goToWallet(tester);
      await openAddSheet(tester);

      expect(find.text('Add expense'), findsOneWidget);
      expect(find.byTooltip('Switch to income'), findsOneWidget);
      expect(find.byIcon(LucideIcons.arrowUpRight), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Food'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Salary/Tuition'), findsNothing);
      await disposeApp(tester);
    });

    testWidgets('income opens the sheet preset to income', (tester) async {
      await pumpApp(tester);
      await goToWallet(tester);
      await openAddSheet(tester, kind: 'Add income');

      expect(find.text('Add income'), findsOneWidget);
      expect(find.byTooltip('Switch to expense'), findsOneWidget);
      expect(find.byIcon(LucideIcons.arrowDownLeft), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Salary/Tuition'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Food'), findsNothing);
      await disposeApp(tester);
    });

    testWidgets('switch flips the type, header and chips', (tester) async {
      await pumpApp(tester);
      await goToWallet(tester);
      await openAddSheet(tester);

      await tester.tap(find.byTooltip('Switch to income'));
      await tester.pumpAndSettle();

      expect(find.text('Add income'), findsOneWidget);
      expect(find.byTooltip('Switch to expense'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Salary/Tuition'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Food'), findsNothing);

      await tester.tap(find.byTooltip('Switch to expense'));
      await tester.pumpAndSettle();

      expect(find.text('Add expense'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Food'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('validation is unchanged on the preset sheet', (tester) async {
      await pumpApp(tester);
      await goToWallet(tester);
      await openAddSheet(tester, kind: 'Add income');

      // Amount without a category.
      await typeAmount(tester, '500');
      await tester.pump();
      await tapSave(tester);
      expect(find.text('Pick a category.'), findsOneWidget);
      expect(find.text('Add income'), findsOneWidget);

      // Zero amount: Save is disabled, nothing is stored.
      await clearAmount(tester);
      await typeAmount(tester, '0');
      await tester.pump();
      expect(saveButton(tester).onTap == null, isTrue);
      expect(find.text('Add income'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('preset expense saves the row as an expense', (tester) async {
      await pumpApp(tester);
      await goToWallet(tester);
      await openAddSheet(tester);
      await fillExpense(tester, amount: '120', note: 'Auto');

      final rows = await db.select(db.transactions).get();
      expect(rows.single.kind, 'expense');
      await disposeApp(tester);
    });

    testWidgets('reduced motion opens and closes in a single frame', (
      tester,
    ) async {
      await pumpApp(tester);
      await goToWallet(tester);

      await tester.tap(find.byKey(const Key('create-menu-open')));
      await tester.pump();
      expect(dialButton('Add income'), findsOneWidget);
      expect(tester.hasRunningAnimations, isFalse);

      await tester.tapAt(const Offset(6, 6));
      await tester.pump();
      expect(dialButton('Add income'), findsNothing);
      expect(tester.hasRunningAnimations, isFalse);
      await disposeApp(tester);
    });
  });

  group('calculator', () {
    String amountText(WidgetTester tester) =>
        tester.widget<Text>(find.byKey(const Key('txn-amount'))).data!;

    testWidgets('450+120×2 shows the sum, Rs 690 and saves 69000 paisa', (
      tester,
    ) async {
      await pumpApp(tester);
      await goToWallet(tester);
      await openAddSheet(tester);

      await typeAmount(tester, '450+120×2');
      await tester.pump();

      expect(find.byKey(const Key('txn-expr')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('txn-expr'))).data,
        '450 + 120 × 2',
      );
      expect(amountText(tester), 'Rs 690');
      expect(find.text('Save'), findsOneWidget);
      expect(saveButton(tester).onTap != null, isTrue);

      await tapCategory(tester, 'Food');
      await tapSave(tester);
      final rows = await db.select(db.transactions).get();
      expect(rows.single.amountPaisa, 69000);
      await disposeApp(tester);
    });

    testWidgets('division by zero disables Save', (tester) async {
      await pumpApp(tester);
      await goToWallet(tester);
      await openAddSheet(tester);

      await typeAmount(tester, '5÷0');
      await tester.pump();

      expect(amountText(tester), 'Rs 0');
      expect(saveButton(tester).onTap == null, isTrue);
      await disposeApp(tester);
    });

    testWidgets('a trailing operator is ignored for the result', (
      tester,
    ) async {
      await pumpApp(tester);
      await goToWallet(tester);
      await openAddSheet(tester);

      await typeAmount(tester, '450+');
      await tester.pump();

      expect(amountText(tester), 'Rs 450');
      expect(saveButton(tester).onTap != null, isTrue);
      await disposeApp(tester);
    });

    testWidgets('switching to income keeps the typed amount', (tester) async {
      await pumpApp(tester);
      await goToWallet(tester);
      await openAddSheet(tester);

      await typeAmount(tester, '500');
      await tester.pump();
      await tester.ensureVisible(find.byTooltip('Switch to income'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Switch to income'));
      await tester.pumpAndSettle();

      expect(amountText(tester), 'Rs 500');
      expect(find.text('Save'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('edit opens the keypad with the stored amount', (tester) async {
      final foodId = await categoryId('Food');
      await repo.addTransaction(
        day: '2026-03-10',
        amountPaisa: 25050,
        kind: 'expense',
        categoryId: foodId,
        note: 'Tea',
      );
      await pumpApp(tester);
      await goToWallet(tester);

      await tester.scrollUntilVisible(find.text('Tea'), 200);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tea'));
      await tester.pumpAndSettle();

      expect(find.text('Edit transaction'), findsOneWidget);
      expect(amountText(tester), 'Rs 250.50');
      // No operator was typed, so no sum line.
      expect(find.byKey(const Key('txn-expr')), findsNothing);
      await disposeApp(tester);
    });

    testWidgets('focusing the note hides the keypad', (tester) async {
      await pumpApp(tester);
      await goToWallet(tester);
      await openAddSheet(tester);

      expect(find.byKey(const Key('calc-0')), findsOneWidget);
      final noteField = find.byKey(const Key('txn-note'));
      await tester.ensureVisible(noteField);
      await tester.pumpAndSettle();
      await tester.enterText(noteField, 'Tea');
      await tester.pump();

      expect(find.byKey(const Key('calc-0')), findsNothing);

      // Leaving the note brings the keypad back.
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('calc-0')), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('the empty note field shows the Note (optional) hint', (
      tester,
    ) async {
      await pumpApp(tester);
      await goToWallet(tester);
      await openAddSheet(tester);

      expect(
        find.descendant(
          of: find.byKey(const Key('txn-note')),
          matching: find.text('Note (optional)'),
        ),
        findsOneWidget,
      );
      await disposeApp(tester);
    });

    testWidgets('closing the system keyboard brings the keypad back', (
      tester,
    ) async {
      await pumpApp(tester);
      await goToWallet(tester);
      await openAddSheet(tester);

      final noteField = find.byKey(const Key('txn-note'));
      await tester.ensureVisible(noteField);
      await tester.pumpAndSettle();
      await tester.tap(noteField);
      await tester.pump();
      expect(find.byKey(const Key('calc-0')), findsNothing);

      // Keyboard up, then closed by Android back (insets back to zero).
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pump();
      tester.view.resetViewInsets();
      await tester.pump();
      // The unfocus runs post-frame; the rebuild it asks for lands next frame.
      await tester.pump();

      expect(find.byKey(const Key('calc-0')), findsOneWidget);
      await typeAmount(tester, '5');
      await tester.pump();
      expect(amountText(tester), 'Rs 5');
      await disposeApp(tester);
    });

    testWidgets('tapping the amount leaves the note and shows the keypad', (
      tester,
    ) async {
      await pumpApp(tester);
      await goToWallet(tester);
      await openAddSheet(tester);

      final noteField = find.byKey(const Key('txn-note'));
      await tester.ensureVisible(noteField);
      await tester.pumpAndSettle();
      await tester.tap(noteField);
      await tester.pump();
      expect(find.byKey(const Key('calc-0')), findsNothing);

      await tester.tap(find.byKey(const Key('txn-amount')));
      await tester.pump();
      expect(find.byKey(const Key('calc-0')), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('the keyboard done action leaves the note', (tester) async {
      await pumpApp(tester);
      await goToWallet(tester);
      await openAddSheet(tester);

      final noteField = find.byKey(const Key('txn-note'));
      await tester.ensureVisible(noteField);
      await tester.pumpAndSettle();
      await tester.tap(noteField);
      await tester.pump();
      expect(find.byKey(const Key('calc-0')), findsNothing);

      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(find.byKey(const Key('calc-0')), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('long-press backspace clears the expression', (tester) async {
      await pumpApp(tester);
      await goToWallet(tester);
      await openAddSheet(tester);

      await typeAmount(tester, '123');
      await tester.pump();
      expect(amountText(tester), 'Rs 123');

      await clearAmount(tester);
      expect(amountText(tester), 'Rs 0');
      expect(saveButton(tester).onTap == null, isTrue);
      await disposeApp(tester);
    });

    testWidgets('keypad keys carry semantics labels', (tester) async {
      await pumpApp(tester);
      await goToWallet(tester);
      await openAddSheet(tester);

      for (final label in [
        'divide',
        'times',
        'minus',
        'plus',
        'delete',
        'point',
      ]) {
        expect(find.bySemanticsLabel(label), findsWidgets, reason: label);
      }
      await disposeApp(tester);
    });
  });
}
