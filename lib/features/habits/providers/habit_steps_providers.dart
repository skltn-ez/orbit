import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart';
import '../../habits/data/steps_repository.dart';

/// Live checklists and their per-day checkmarks (schema v5).
///
/// A "steps" habit is still `kind = 'count'`: these providers feed the habit
/// editor (the list of steps), the Today tile ("2/4") and the steps sheet.
/// They never leave the phone — step titles are not part of the Coach context.
final habitStepsProvider = StreamProvider.family<List<HabitStep>, int>(
  (ref, habitId) => ref.watch(stepsRepositoryProvider).watchSteps(habitId),
);

/// Step ids already checked for one habit on one day.
final habitCheckedStepsProvider =
    StreamProvider.family<Set<int>, ({int habitId, String day})>(
      (ref, params) => ref.watch(stepsRepositoryProvider).watchCheckedStepIds(
        habitId: params.habitId,
        day: params.day,
      ),
    );

/// Ids of habits that currently have at least one active step — the Today
/// tile uses this to decide between the plain count tap and the checklist
/// sheet, without opening a stream per habit.
final habitIdsWithStepsProvider = StreamProvider<Set<int>>((ref) {
  return ref
      .watch(stepsRepositoryProvider)
      .watchAllSteps()
      .map((steps) => {for (final step in steps) step.habitId});
});

/// Combines three watch streams "latest of each" (the two-stream helper is
/// `_combineLatest` in habit_providers.dart; this is the 3-input form for
/// habits + logs + steps).
Stream<R> combineLatest3<A, B, C, R>(
  Stream<A> streamA,
  Stream<B> streamB,
  Stream<C> streamC,
  R Function(A a, B b, C c) combine,
) {
  late StreamController<R> controller;
  late StreamSubscription<A> subA;
  late StreamSubscription<B> subB;
  late StreamSubscription<C> subC;
  A? valueA;
  B? valueB;
  C? valueC;
  var hasA = false;
  var hasB = false;
  var hasC = false;

  void tryEmit() {
    if (hasA && hasB && hasC) {
      controller.add(combine(valueA as A, valueB as B, valueC as C));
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
      subC = streamC.listen((v) {
        valueC = v;
        hasC = true;
        tryEmit();
      });
    },
    onCancel: () async {
      await subA.cancel();
      await subB.cancel();
      await subC.cancel();
    },
  );
  return controller.stream;
}
