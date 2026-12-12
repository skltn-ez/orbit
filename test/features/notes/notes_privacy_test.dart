import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/core/db/providers.dart';
import 'package:orbit/core/time/clock.dart';
import 'package:orbit/features/insights/providers/insights_providers.dart';
import 'package:orbit/features/notes/data/notes_repository.dart';

/// Privacy: a note's title and body must never reach the Coach context or
/// the logs (docs/redesign/REDESIGN-SPEC.md §6).
void main() {
  final fixedInstant = DateTime.utc(2026, 3, 11, 2, 15);

  late AppDatabase db;
  late ProviderContainer container;
  late NotesRepository notes;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(() => fixedInstant),
        nowTickProvider.overrideWith((ref) => Stream.value(fixedInstant)),
      ],
    );
    notes = container.read(notesRepositoryProvider);
    addTearDown(container.dispose);
    addTearDown(db.close);
  });

  /// Runs [body] with `debugPrint` captured, so the test can prove no note
  /// text was written to the logs.
  Future<({T value, List<String> logs})> captureLogs<T>(
    Future<T> Function() body,
  ) async {
    final logs = <String>[];
    final original = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {
      if (message != null) logs.add(message);
    };
    try {
      final value = await body();
      return (value: value, logs: logs);
    } finally {
      debugPrint = original;
    }
  }

  test('coach context and logs never contain note text', () async {
    final habitId = await db
        .into(db.habits)
        .insert(
          HabitsCompanion.insert(
            name: 'Morning Run',
            kind: 'check',
            createdAt: fixedInstant.millisecondsSinceEpoch,
          ),
        );
    const secretTitle = 'SECRET_NOTE_TITLE_9f4';
    const secretBody = 'SECRET_NOTE_BODY_9f4';
    const secretUpdate = 'SECRET_UPDATED_BODY_9f4';

    final result = await captureLogs(() async {
      final id = await notes.createNote(
        title: secretTitle,
        body: secretBody,
        pinned: true,
        habitId: habitId,
        dayKey: '2026-03-11',
      );
      await notes.updateNote(
        id,
        title: secretTitle,
        body: secretUpdate,
        pinned: true,
        habitId: habitId,
        dayKey: '2026-03-11',
      );

      final snapshot = await container
          .read(
            insightsSnapshotForPeriodProvider(InsightsPeriod.week).future,
          );
      return coachContext(snapshot);
    });

    final context = result.value;
    expect(context, startsWith('Orbit Insights'));
    // The habit name may appear (it is a name, like money categories);
    // note title/body never may.
    expect(context, isNot(contains(secretTitle)));
    expect(context, isNot(contains(secretBody)));
    expect(context, isNot(contains(secretUpdate)));

    final allLogs = result.logs.join('\n');
    expect(allLogs, isNot(contains(secretTitle)));
    expect(allLogs, isNot(contains(secretBody)));
    expect(allLogs, isNot(contains(secretUpdate)));
  });

  test('deleting a note leaves the surviving notes out of the context',
      () async {
    final keep = await notes.createNote(
      title: 'KEEP_ME_TITLE',
      body: 'KEEP_ME_BODY',
    );
    final remove = await notes.createNote(
      title: 'REMOVE_ME_TITLE',
      body: 'REMOVE_ME_BODY',
    );
    await notes.deleteNote(remove);

    final result = await captureLogs(() async {
      final snapshot = await container
          .read(
            insightsSnapshotForPeriodProvider(InsightsPeriod.week).future,
          );
      return coachContext(snapshot);
    });
    expect(result.value, isNot(contains('KEEP_ME_TITLE')));
    expect(result.value, isNot(contains('KEEP_ME_BODY')));
    expect(result.value, isNot(contains('REMOVE_ME_TITLE')));
    expect(result.logs.join('\n'), isEmpty);
    expect(await notes.getNote(keep), isNotNull);
  });
}
