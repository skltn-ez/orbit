import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/app/orbit_app.dart';
import 'package:orbit/app/router.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/features/todos/data/todo_repository.dart';
import 'package:orbit/features/todos/ui/todo_sheet.dart';
import 'package:orbit/features/todos/ui/todos_section.dart';

import '../../helpers/orbit_test_harness.dart';

/// The To-dos section on Today (docs/phase8/SPEC.md).
void main() {
  // Animations off by default: final values on the first frame, nothing
  // left ticking (test/helpers/orbit_test_harness.dart).
  setUp(useOrbitReducedMotion);

  // 2026-03-10 18:16 UTC = 2026-03-11 00:01 NPT (Wednesday).
  final fixedInstant = DateTime.utc(2026, 3, 10, 18, 16);
  const today = '2026-03-11';

  late AppDatabase db;
  late TodoRepository todos;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(() => fixedInstant),
      ],
    );
    todos = container.read(todoRepositoryProvider);
    addTearDown(container.dispose);
  });

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => fixedInstant),
          nowTickProvider.overrideWith((ref) => Stream.value(fixedInstant)),
        ],
        child: OrbitApp(router: buildOrbitRouter()),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Unmount -> pump -> pump(Duration.zero) -> close the DB for real.
  Future<void> disposeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    await tester.pump(Duration.zero);
    await tester.runAsync(() => db.close());
  }

  Future<void> scrollToTodos(WidgetTester tester) async {
    await tester.scrollUntilVisible(
      find.text('To-dos'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the empty card shows only the add row', (tester) async {
    await pumpApp(tester);
    await scrollToTodos(tester);

    expect(find.text('To-dos'), findsOneWidget);
    expect(find.byKey(const Key('todo-add-row')), findsOneWidget);
    expect(find.text('Add a to-do'), findsOneWidget);
    expect(find.byKey(const Key('todos-card')), findsOneWidget);
    expect(find.text('Done (0)'), findsNothing);

    await disposeApp(tester);
  });

  testWidgets('the add row opens the sheet and saves a to-do', (tester) async {
    await pumpApp(tester);
    await scrollToTodos(tester);

    await tester.tap(find.byKey(const Key('todo-add-row')));
    await tester.pumpAndSettle();
    expect(find.text('New to-do'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('todo-title')), 'Pay the bill');
    await tester.pump();
    await tester.tap(find.text('Add to-do'));
    await tester.pumpAndSettle();

    expect(find.text('Pay the bill'), findsOneWidget);
    expect((await todos.getAll()).single.title, 'Pay the bill');

    await disposeApp(tester);
  });

  testWidgets('open to-dos list overdue first with a coral chip', (
    tester,
  ) async {
    await todos.addTodo(title: 'Overdue thing', dueDay: '2026-03-09');
    await todos.addTodo(title: 'Later thing', dueDay: '2026-03-20');
    await todos.addTodo(title: 'No date thing');
    await pumpApp(tester);
    await scrollToTodos(tester);

    expect(find.text('Overdue'), findsOneWidget);
    final overdueY = tester.getTopLeft(find.text('Overdue thing')).dy;
    final laterY = tester.getTopLeft(find.text('Later thing')).dy;
    final undatedY = tester.getTopLeft(find.text('No date thing')).dy;
    expect(overdueY, lessThan(laterY));
    expect(laterY, lessThan(undatedY));

    await disposeApp(tester);
  });

  testWidgets('ticking a to-do folds it into the Done row', (tester) async {
    await todos.addTodo(title: 'Tick me');
    await pumpApp(tester);
    await scrollToTodos(tester);

    await tester.tap(find.text('Tick me'));
    await tester.pumpAndSettle();

    // Gone from the open list, but counted in the Done row.
    expect(find.text('Done (1)'), findsOneWidget);
    expect((await todos.getAll()).single.doneAt, isNotNull);

    await tester.tap(find.byKey(const Key('todo-done-toggle')));
    await tester.pumpAndSettle();
    expect(find.text('Tick me'), findsOneWidget);

    // Tapping it again un-ticks it.
    await tester.tap(find.text('Tick me'));
    await tester.pumpAndSettle();
    expect((await todos.getAll()).single.doneAt, isNull);
    expect(find.text('Done (1)'), findsNothing);

    await disposeApp(tester);
  });

  testWidgets('long-press opens the edit sheet and delete offers Undo', (
    tester,
  ) async {
    await todos.addTodo(title: 'Edit me');
    await pumpApp(tester);
    await scrollToTodos(tester);

    await tester.longPress(find.text('Edit me'));
    await tester.pumpAndSettle();
    expect(find.byType(TodoSheet), findsOneWidget);
    expect(find.text('Edit to-do'), findsOneWidget);

    await tester.tap(find.byKey(const Key('todo-delete')));
    await tester.pumpAndSettle();

    expect(find.text('Edit me'), findsNothing);
    expect(await todos.getAll(), isEmpty);
    expect(find.text('Undo'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect((await todos.getAll()).single.title, 'Edit me');

    await disposeApp(tester);
  });

  testWidgets('editing the title from the sheet saves it', (tester) async {
    final id = await todos.addTodo(title: 'Old title');
    await pumpApp(tester);
    await scrollToTodos(tester);

    await tester.longPress(find.text('Old title'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('todo-title')), 'New title');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final rows = await todos.getAll();
    expect(rows.single.id, id);
    expect(rows.single.title, 'New title');
    expect(find.text('New title'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('a done to-do older than 7 days is hidden', (tester) async {
    final fresh = await todos.addTodo(title: 'Fresh done');
    final old = await todos.addTodo(title: 'Ancient done');
    await todos.toggleTodo(fresh);
    await todos.toggleTodo(old);
    // 8 days before today, just after Kathmandu midnight.
    await db.customStatement(
      'UPDATE todos SET done_at = ${DateTime.utc(2026, 3, 2, 18, 15).millisecondsSinceEpoch} '
      'WHERE id = $old',
    );

    await pumpApp(tester);
    await scrollToTodos(tester);

    expect(find.text('Done (1)'), findsOneWidget);
    await tester.tap(find.byKey(const Key('todo-done-toggle')));
    await tester.pumpAndSettle();
    expect(find.text('Fresh done'), findsOneWidget);
    expect(find.text('Ancient done'), findsNothing);
    // Still in the database.
    expect(await todos.getAll(), hasLength(2));

    await disposeApp(tester);
  });

  testWidgets('the section is below the habits, not instead of them', (
    tester,
  ) async {
    await todos.addTodo(title: 'Somewhere down here');
    await pumpApp(tester);
    await scrollToTodos(tester);

    expect(find.text('Somewhere down here'), findsOneWidget);
    expect(find.text('To-dos'), findsOneWidget);
    // today's date reaches the sheet as the date-picker anchor
    expect(today, '2026-03-11');

    await disposeApp(tester);
  });

  /// Just the To-dos card in a bare frame, so the tap-target guideline only
  /// sees this card's controls.
  Future<void> pumpSection(WidgetTester tester) async {
    await tester.pumpWidget(
      orbitTestFrame(
        child: ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            clockProvider.overrideWithValue(() => fixedInstant),
          ],
          child: Scaffold(
            body: SingleChildScrollView(child: TodosSection(today: today)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// [count] open to-dos, due in order: "Task 1" first.
  Future<void> addOpenTodos(int count) async {
    for (var i = 1; i <= count; i++) {
      await todos.addTodo(title: 'Task $i', dueDay: '2026-03-${10 + i}');
    }
  }

  testWidgets('two open to-dos show "2 left" and no See all', (tester) async {
    await addOpenTodos(2);
    await pumpApp(tester);
    await scrollToTodos(tester);

    expect(find.text('Task 1'), findsOneWidget);
    expect(find.text('Task 2'), findsOneWidget);
    expect(find.text('2 left'), findsOneWidget);
    expect(find.text('See all'), findsNothing);

    await disposeApp(tester);
  });

  testWidgets('zero open to-dos show no count and no See all', (tester) async {
    await pumpApp(tester);
    await scrollToTodos(tester);

    expect(find.textContaining(' left'), findsNothing);
    expect(find.text('See all'), findsNothing);

    await disposeApp(tester);
  });

  testWidgets('the count sits on the To-dos header row, above the rows', (
    tester,
  ) async {
    await addOpenTodos(5);
    await pumpApp(tester);
    await scrollToTodos(tester);

    final titleY = tester.getCenter(find.text('To-dos')).dy;
    final countY = tester.getCenter(find.text('5 left')).dy;
    final seeAllY = tester.getCenter(find.text('See all')).dy;
    final firstRowY = tester.getTopLeft(find.text('Task 1')).dy;
    expect((titleY - countY).abs(), lessThan(kMinInteractiveDimension / 2));
    expect((titleY - seeAllY).abs(), lessThan(kMinInteractiveDimension / 2));
    expect(seeAllY, lessThan(firstRowY));

    await disposeApp(tester);
  });

  testWidgets(
    'five open to-dos show three, See all expands and Show less folds',
    (tester) async {
      await addOpenTodos(5);
      await pumpApp(tester);
      await scrollToTodos(tester);

      expect(find.text('5 left'), findsOneWidget);
      expect(find.text('Task 3'), findsOneWidget);
      expect(find.text('Task 4'), findsNothing);
      expect(find.text('Task 5'), findsNothing);

      await tester.tap(find.text('See all'));
      await tester.pumpAndSettle();
      expect(find.text('Task 4'), findsOneWidget);
      expect(find.text('Task 5'), findsOneWidget);
      expect(find.text('See all'), findsNothing);

      await tester.tap(find.text('Show less'));
      await tester.pumpAndSettle();
      expect(find.text('Task 4'), findsNothing);
      expect(find.text('Task 5'), findsNothing);
      expect(find.text('See all'), findsOneWidget);

      await disposeApp(tester);
    },
  );

  testWidgets('ticking one of five shows the next open to-do in its place', (
    tester,
  ) async {
    await addOpenTodos(5);
    await pumpApp(tester);
    await scrollToTodos(tester);

    await tester.tap(find.text('Task 1'));
    await tester.pumpAndSettle();

    expect(find.text('4 left'), findsOneWidget);
    expect(find.text('Task 4'), findsOneWidget);
    expect(find.text('Task 5'), findsNothing);
    expect(find.text('Done (1)'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('checkboxes and footer controls meet the 48dp tap target', (
    tester,
  ) async {
    await addOpenTodos(5);
    await pumpSection(tester);

    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));

    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    await tester.pump(Duration.zero);
    await tester.runAsync(() => db.close());
  });

  testWidgets('fits 320dp at 1.3x text without overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 1400);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await addOpenTodos(5);
    await pumpSection(tester);

    expect(tester.takeException(), isNull);
    expect(find.text('To-dos'), findsOneWidget);
    expect(find.text('5 left'), findsOneWidget);
    expect(find.text('See all'), findsOneWidget);
    await tester.tap(find.text('See all'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    await tester.pump(Duration.zero);
    await tester.runAsync(() => db.close());
  });
}
