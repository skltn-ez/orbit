import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart';
import '../../habits/data/habit_repository.dart';
import '../data/notes_repository.dart';

export '../data/notes_repository.dart'
    show NoteFilter, NotesRepository, notesRepositoryProvider;

/// The Notes screen's current search + filter (and the optional habit
/// scope). Value-equal so watching it does not rebuild the query stream on
/// an unchanged state.
@immutable
class NotesQuery {
  const NotesQuery({
    this.search = '',
    this.filter = NoteFilter.all,
    this.habitId,
  });

  final String search;
  final NoteFilter filter;
  final int? habitId;

  NotesQuery copyWith({
    String? search,
    NoteFilter? filter,
    int? habitId,
  }) {
    return NotesQuery(
      search: search ?? this.search,
      filter: filter ?? this.filter,
      habitId: habitId ?? this.habitId,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NotesQuery &&
          other.search == search &&
          other.filter == filter &&
          other.habitId == habitId;

  @override
  int get hashCode => Object.hash(search, filter, habitId);
}

/// The Notes screen state. The screen resets it on open so a previous
/// filter never leaks into a new visit.
final notesQueryProvider = StateProvider<NotesQuery>((ref) => const NotesQuery());

/// Live notes for [notesQueryProvider], newest edit first.
final notesListProvider = StreamProvider<List<Note>>((ref) {
  final query = ref.watch(notesQueryProvider);
  return ref
      .watch(notesRepositoryProvider)
      .watchNotes(
        search: query.search,
        filter: query.filter,
        habitId: query.habitId,
      );
});

/// Live notes tagged to one habit (the habit detail section).
final notesForHabitProvider = StreamProvider.family<List<Note>, int>((
  ref,
  habitId,
) => ref.watch(notesRepositoryProvider).watchNotes(habitId: habitId));

/// Non-archived habits offered by the note editor's Tag habit picker.
final noteHabitChoicesProvider = StreamProvider<List<Habit>>(
  (ref) => ref.watch(habitRepositoryProvider).watchHabits(),
);

/// One note by id, live — backs the `/notes/:id` editor route.
final noteByIdProvider = StreamProvider.family<Note?, int>(
  (ref, id) => ref.watch(notesRepositoryProvider).watchNote(id),
);
