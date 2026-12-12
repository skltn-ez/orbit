import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/db/app_database.dart';
import '../../../core/theme/orbit_sizes.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/time/day_key.dart';
import '../../../core/time/kathmandu_day.dart';
import '../../habits/providers/habit_providers.dart';
import '../domain/note_body.dart';
import '../providers/notes_providers.dart';

const _weekdayShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _monthShort = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// One group of notes with its uppercase heading ("Pinned", "Today", …).
typedef _NoteGroup = ({String label, List<Note> notes});

/// Notes (docs/redesign/REDESIGN-SPEC.md §6): search, All / Pinned /
/// Habits / Days filters, Pinned / Today / This week / Earlier groups, a
/// privacy line and a "New note" FAB.
///
/// [habitId] scopes the list to one habit — the habit detail "See all".
/// Notes never enter `coachContext`, logs or analytics.
class NotesScreen extends ConsumerStatefulWidget {
  const NotesScreen({this.habitId, super.key});

  final int? habitId;

  @override
  ConsumerState<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends ConsumerState<NotesScreen> {
  late final TextEditingController _searchController;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(
      text: ref.read(notesQueryProvider).search,
    );
    // A fresh visit starts from All with no search, scoped to the habit
    // route parameter. Set after the first frame so no provider is written
    // while the tree is building.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(notesQueryProvider.notifier).state = NotesQuery(
        habitId: widget.habitId,
      );
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _setSearch(String value) {
    final query = ref.read(notesQueryProvider);
    ref.read(notesQueryProvider.notifier).state = query.copyWith(search: value);
  }

  void _setFilter(NoteFilter filter) {
    final query = ref.read(notesQueryProvider);
    ref.read(notesQueryProvider.notifier).state = query.copyWith(filter: filter);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final space = context.orbitSpace;
    final today = ref.watch(dayKeyProvider);
    final query = ref.watch(notesQueryProvider);
    final notesAsync = ref.watch(notesListProvider);
    final habits = ref.watch(allHabitsProvider).value ?? const <Habit>[];
    final habitNames = {for (final habit in habits) habit.id: habit.name};

    return Scaffold(
      backgroundColor: colors.ground,
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    space.space4,
                    space.space4,
                    space.space4,
                    0,
                  ),
                  child: _Header(
                    onBack: () => Navigator.of(context).maybePop(),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    space.space4,
                    space.space3,
                    space.space4,
                    0,
                  ),
                  child: _SearchField(
                    controller: _searchController,
                    onChanged: _setSearch,
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    space.space4,
                    space.space3,
                    space.space4,
                    0,
                  ),
                  child: _FilterChips(
                    selected: query.filter,
                    onSelected: _setFilter,
                  ),
                ),
                Expanded(
                  child: notesAsync.when(
                    loading: () => const Center(
                      child: CircularProgressIndicator(),
                    ),
                    error: (e, _) => Center(child: Text('$e')),
                    data: (notes) => _NotesList(
                      notes: notes,
                      habitNames: habitNames,
                      today: today,
                      filtered:
                          query.search.trim().isNotEmpty ||
                          query.filter != NoteFilter.all,
                      onOpen: (note) =>
                          context.push('/notes/${note.id}'),
                    ),
                  ),
                ),
              ],
            ),
            Positioned(
              right: space.space5,
              bottom: space.space5 + space.space2,
              child: _NotesFab(
                onTap: () => context.push('/notes/new'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Back chevron + "Notes" title.
class _Header extends StatelessWidget {
  const _Header({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Row(
      children: [
        Semantics(
          button: true,
          label: 'Back',
          child: Material(
            color: Colors.transparent,
            shape: orbitShape(radius.iconTile),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: const Key('notes-back'),
              onTap: onBack,
              child: SizedBox(
                width: OrbitSizes.controlCompact,
                height: OrbitSizes.controlCompact,
                child: Icon(
                  LucideIcons.chevronLeft,
                  size: OrbitSizes.iconLarge,
                  color: colors.ink,
                ),
              ),
            ),
          ),
        ),
        SizedBox(width: space.space1),
        Text('Notes', style: text.pageTitle.copyWith(color: colors.ink)),
      ],
    );
  }
}

/// 48 px search field with the magnifier at the left.
class _SearchField extends StatelessWidget {
  const _SearchField({required this.controller, required this.onChanged});

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return SizedBox(
      height: OrbitSizes.controlHeight,
      child: TextField(
        key: const Key('notes-search'),
        controller: controller,
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
        style: text.bodyStrong.copyWith(color: colors.ink),
        decoration: InputDecoration(
          hintText: 'Search notes',
          hintStyle: text.bodyStrong.copyWith(color: colors.text3),
          filled: true,
          fillColor: colors.surface,
          isDense: true,
          contentPadding: EdgeInsets.symmetric(
            horizontal: space.space3 + space.space1,
          ),
          prefixIcon: Icon(
            LucideIcons.search,
            size: OrbitSizes.iconSmall,
            color: colors.text3,
          ),
          prefixIconConstraints: BoxConstraints(
            minWidth: space.space5 + space.space4,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(radius.card),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }
}

/// All / Pinned / Habits / Days, horizontally scrollable.
class _FilterChips extends StatelessWidget {
  const _FilterChips({required this.selected, required this.onSelected});

  final NoteFilter selected;
  final ValueChanged<NoteFilter> onSelected;

  static const _labels = {
    NoteFilter.all: 'All',
    NoteFilter.pinned: 'Pinned',
    NoteFilter.habits: 'Habits',
    NoteFilter.days: 'Days',
  };

  @override
  Widget build(BuildContext context) {
    final space = context.orbitSpace;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final filter in NoteFilter.values) ...[
            if (filter != NoteFilter.values.first)
              SizedBox(width: space.space2),
            _FilterChip(
              key: Key('notes-filter-${filter.name}'),
              label: _labels[filter]!,
              selected: selected == filter,
              onTap: () => onSelected(filter),
            ),
          ],
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Material(
      color: selected ? colors.accent : colors.surface,
      shape: orbitShape(radius.chip),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: OrbitSizes.segmentHeight,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: space.space3 + space.space1),
            child: Center(
              child: Text(
                label,
                style: text.label.copyWith(
                  color: selected ? colors.onAccent : colors.text2,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The grouped rows, the privacy line, and the empty states.
class _NotesList extends StatelessWidget {
  const _NotesList({
    required this.notes,
    required this.habitNames,
    required this.today,
    required this.filtered,
    required this.onOpen,
  });

  final List<Note> notes;
  final Map<int, String> habitNames;
  final String today;
  final bool filtered;
  final ValueChanged<Note> onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;

    final groups = _groupNotes(notes, today);

    return ListView(
      padding: EdgeInsets.fromLTRB(
        space.space4,
        space.space2,
        space.space4,
        space.space6 * 2,
      ),
      children: [
        if (notes.isEmpty)
          Padding(
            padding: EdgeInsets.only(top: space.space6),
            child: Column(
              children: [
                Text(
                  filtered ? 'No notes match' : 'No notes yet',
                  style: text.section.copyWith(color: colors.ink),
                  textAlign: TextAlign.center,
                ),
                if (!filtered) ...[
                  SizedBox(height: space.space1),
                  Text(
                    'Tap + to write one.',
                    style: text.body.copyWith(color: colors.muted),
                    textAlign: TextAlign.center,
                  ),
                ],
              ],
            ),
          )
        else
          for (final group in groups) ...[
            Padding(
              padding: EdgeInsets.fromLTRB(
                space.space1,
                space.space4,
                space.space1,
                space.space2,
              ),
              child: Text(
                group.label.toUpperCase(),
                style: text.small.copyWith(
                  color: colors.text3,
                  letterSpacing: 1.2,
                ),
              ),
            ),
            for (final note in group.notes) ...[
              _NoteRow(
                note: note,
                habitName: habitNames[note.habitId],
                today: today,
                onTap: () => onOpen(note),
              ),
              SizedBox(height: space.space2),
            ],
          ],
        SizedBox(height: space.space4),
        const _PrivacyLine(key: Key('notes-privacy')),
      ],
    );
  }

  /// Pinned first, then non-pinned by edited day: today, the last seven
  /// days, and everything older ("Earlier" so notes never vanish).
  static List<_NoteGroup> _groupNotes(List<Note> notes, String today) {
    final pinned = <Note>[];
    final todayNotes = <Note>[];
    final week = <Note>[];
    final earlier = <Note>[];
    final weekStart = _addDays(today, -6);

    for (final note in notes) {
      if (note.pinned == 1) {
        pinned.add(note);
        continue;
      }
      final day = _noteDay(note);
      if (day == today) {
        todayNotes.add(note);
      } else if (day.compareTo(weekStart) >= 0 && day.compareTo(today) < 0) {
        week.add(note);
      } else {
        earlier.add(note);
      }
    }

    return [
      if (pinned.isNotEmpty) (label: 'Pinned', notes: pinned),
      if (todayNotes.isNotEmpty) (label: 'Today', notes: todayNotes),
      if (week.isNotEmpty) (label: 'This week', notes: week),
      if (earlier.isNotEmpty) (label: 'Earlier', notes: earlier),
    ];
  }
}

class _NoteRow extends StatelessWidget {
  const _NoteRow({
    required this.note,
    required this.habitName,
    required this.today,
    required this.onTap,
  });

  final Note note;
  final String? habitName;
  final String today;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final when = _whenLabel(note, today);
    final tag = _tagLabel(note, habitName);
    final title = note.title.trim().isEmpty ? 'Untitled' : note.title;
    final preview = notePreviewText(note.body).trim();
    final checklist = noteChecklistStats(note.body);

    return Material(
      color: colors.surface,
      shape: orbitShape(radius.card),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('note-row-${note.id}'),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.all(space.space3 + space.space1),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: text.rowTitle.copyWith(color: colors.ink),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  SizedBox(width: space.space2),
                  Text(
                    when,
                    style: text.small.copyWith(color: colors.text3),
                  ),
                  if (note.pinned == 1) ...[
                    SizedBox(width: space.space1),
                    Icon(
                      LucideIcons.pin,
                      size: OrbitSizes.iconSmall,
                      color: colors.text2,
                    ),
                  ],
                ],
              ),
              if (preview.isNotEmpty) ...[
                SizedBox(height: space.space1),
                Text(
                  preview,
                  style: text.body.copyWith(
                    color: colors.text2,
                    height: 1.45,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              if (checklist != null) ...[
                SizedBox(height: space.space1),
                Row(
                  children: [
                    Icon(
                      LucideIcons.listChecks,
                      size: OrbitSizes.iconSmall,
                      color: colors.text3,
                    ),
                    SizedBox(width: space.space1),
                    Text(
                      '${checklist.done}/${checklist.total}',
                      style: text.small.copyWith(color: colors.text3),
                    ),
                  ],
                ),
              ],
              if (tag != null) ...[
                SizedBox(height: space.space2),
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: space.space2,
                    vertical: space.space1,
                  ),
                  decoration: ShapeDecoration(
                    color: colors.surface2,
                    shape: orbitShape(radius.segment),
                  ),
                  child: Text(
                    tag,
                    style: text.small.copyWith(color: colors.text2),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Lock icon + the privacy promise at the end of the list.
class _PrivacyLine extends StatelessWidget {
  const _PrivacyLine({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;

    // No horizontal padding here: the ListView already pads space4, and
    // the extra inset clipped the line at 320 px / 1.3x text.
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          LucideIcons.lock,
          size: OrbitSizes.iconSmall,
          color: colors.text3,
        ),
        SizedBox(width: space.space1 + 2),
        Flexible(
          child: Text(
            'Notes stay on this phone. Coach never sees them.',
            style: text.caption.copyWith(color: colors.text3),
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }
}

/// 56 px accent FAB with a plus ("New note").
class _NotesFab extends StatelessWidget {
  const _NotesFab({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final size = OrbitSizes.controlTall + space.space1;

    return Semantics(
      button: true,
      label: 'New note',
      child: Material(
        key: const Key('notes-new'),
        color: colors.accent,
        shape: orbitShape(radius.fab),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(
              LucideIcons.plus,
              size: space.space6,
              color: colors.onAccent,
            ),
          ),
        ),
      ),
    );
  }
}

/// 'YYYY-MM-DD' + n days (n may be negative).
String _addDays(String dayKey, int n) {
  final d = KathmanduDay.fromDayKey(dayKey);
  if (d == null) return dayKey;
  final shifted = DateTime(d.year, d.month, d.day + n);
  return '${shifted.year.toString().padLeft(4, '0')}-'
      '${shifted.month.toString().padLeft(2, '0')}-'
      '${shifted.day.toString().padLeft(2, '0')}';
}

/// Kathmandu day key of a note's last edit.
String _noteDay(Note note) =>
    KathmanduDay.dayKey(DateTime.fromMillisecondsSinceEpoch(note.updatedAt));

String _weekdayOf(DateTime wall) => _weekdayShort[wall.weekday - 1];

/// "07:10" for today, "Wed" inside the last seven days, "9 Dec" (plus the
/// year when it differs from today's) for older notes.
String _whenLabel(Note note, String today) {
  final instant = DateTime.fromMillisecondsSinceEpoch(note.updatedAt);
  final wall = KathmanduDay.wallClock(instant);
  final day = KathmanduDay.dayKey(instant);
  if (day == today) {
    final hh = wall.hour.toString().padLeft(2, '0');
    final mm = wall.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }
  final weekStart = _addDays(today, -6);
  if (day.compareTo(weekStart) >= 0 && day.compareTo(today) < 0) {
    return _weekdayOf(wall);
  }
  final base = '${wall.day} ${_monthShort[wall.month - 1]}';
  final todayYear = KathmanduDay.fromDayKey(today)?.year ?? wall.year;
  return wall.year == todayYear ? base : '$base ${wall.year}';
}

/// The tag chip text: habit name, or "Fri 11 Dec" for a day tag.
String? _tagLabel(Note note, String? habitName) {
  if (note.habitId != null) return habitName ?? 'Habit';
  final day = note.dayKey;
  if (day == null) return null;
  final wall = KathmanduDay.fromDayKey(day);
  if (wall == null) return day;
  return '${_weekdayOf(wall)} ${wall.day} ${_monthShort[wall.month - 1]}';
}
