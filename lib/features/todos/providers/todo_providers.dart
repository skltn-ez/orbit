import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/kathmandu_day.dart';
import '../data/todo_repository.dart';

/// Everything the Today tab's To-dos section renders.
///
/// Open to-dos come in display order (overdue first, then by due day, then
/// the undated ones oldest-first — the UI only labels the overdue ones).
/// Done ones are the last 7 days (today included), newest first; older done
/// rows stay in the database but never show up.
class TodoBoard {
  const TodoBoard({required this.open, required this.done});

  final List<Todo> open;

  /// Done within the last 7 days, newest first.
  final List<Todo> done;
}

final todoBoardProvider = StreamProvider<TodoBoard>((ref) {
  final repo = ref.watch(todoRepositoryProvider);
  final today = KathmanduDay.dayKey(ref.watch(clockProvider)());
  return _combineLatest(
    repo.watchOpen(),
    repo.watchDoneSince(_addDays(today, -6)),
    (open, done) => TodoBoard(open: open, done: done),
  );
});

/// Latest-of-each for two streams (the same rule as DECISIONS #18: never
/// `asyncExpand` — drift watch streams never complete).
Stream<R> _combineLatest<A, B, R>(
  Stream<A> streamA,
  Stream<B> streamB,
  R Function(A a, B b) combine,
) {
  late StreamController<R> controller;
  late StreamSubscription<A> subA;
  late StreamSubscription<B> subB;
  A? valueA;
  B? valueB;
  var hasA = false;
  var hasB = false;

  void tryEmit() {
    if (hasA && hasB) {
      controller.add(combine(valueA as A, valueB as B));
    }
  }

  controller = StreamController<R>(
    onListen: () {
      subA = streamA.listen((v) {
        valueA = v;
        hasA = true;
        tryEmit();
      });
      subB = streamB.listen((v) {
        valueB = v;
        hasB = true;
        tryEmit();
      });
    },
    onCancel: () async {
      await subA.cancel();
      await subB.cancel();
    },
  );
  return controller.stream;
}

String _addDays(String dayKey, int n) {
  final d = KathmanduDay.fromDayKey(dayKey)!;
  final shifted = DateTime(d.year, d.month, d.day + n);
  String two(int v) => v.toString().padLeft(2, '0');
  return '${shifted.year}-${two(shifted.month)}-${two(shifted.day)}';
}
