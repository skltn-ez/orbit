import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/db/app_database.dart';
import '../../../core/theme/orbit_sizes.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/time/kathmandu_day.dart';
import '../../../core/widgets/orbit_sheet.dart';
import '../../../core/widgets/segmented_selector.dart';
import '../providers/notes_providers.dart';

/// The optional tag on a note (docs/redesign/REDESIGN-SPEC.md §6): none,
/// one habit, or one day.
enum _TagKind { none, habit, day }

/// Add or edit one note. Opened from the Notes FAB, a note row, the Today
/// speed dial and the habit detail "Notes on this habit" section.
///
/// Notes stay on this phone: this sheet never logs its fields and nothing
/// here reaches `coachContext`.
class NoteSheet extends ConsumerStatefulWidget {
  const NoteSheet({required this.today, this.note, super.key});

  /// Today's 'YYYY-MM-DD' — the day tag's default and the picker anchor.
  final String today;

  /// Null = add mode.
  final Note? note;

  static Future<void> show(
    BuildContext context, {
    required String today,
    Note? note,
  }) {
    return showOrbitSheet<void>(
      context,
      builder: (_) => NoteSheet(today: today, note: note),
    );
  }

  @override
  ConsumerState<NoteSheet> createState() => _NoteSheetState();
}

class _NoteSheetState extends ConsumerState<NoteSheet> {
  late final TextEditingController _titleController;
  late final TextEditingController _bodyController;
  late bool _pinned;
  late _TagKind _tag;
  int? _habitId;
  late String _dayKey;
  bool _saving = false;

  bool get _isEdit => widget.note != null;

  @override
  void initState() {
    super.initState();
    final note = widget.note;
    _titleController = TextEditingController(text: note?.title ?? '');
    _bodyController = TextEditingController(text: note?.body ?? '');
    _pinned = note?.pinned == 1;
    _habitId = note?.habitId;
    _dayKey = note?.dayKey ?? widget.today;
    _tag = note?.habitId != null
        ? _TagKind.habit
        : note?.dayKey != null
        ? _TagKind.day
        : _TagKind.none;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  bool get _isValid =>
      _titleController.text.trim().isNotEmpty ||
      _bodyController.text.trim().isNotEmpty;

  Future<void> _pickDay() async {
    final current = KathmanduDay.fromDayKey(_dayKey) ??
        KathmanduDay.fromDayKey(widget.today) ??
        DateTime(2000);
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(current.year - 5),
      lastDate: DateTime(current.year + 5),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _dayKey =
          '${picked.year.toString().padLeft(4, '0')}-'
          '${picked.month.toString().padLeft(2, '0')}-'
          '${picked.day.toString().padLeft(2, '0')}';
    });
  }

  void _selectTag(int index) {
    final tag = _TagKind.values[index];
    setState(() {
      _tag = tag;
      if (tag == _TagKind.habit && _habitId == null) {
        final habits = ref.read(noteHabitChoicesProvider).value;
        if (habits != null && habits.isNotEmpty) {
          _habitId = habits.first.id;
        }
      }
    });
  }

  Future<void> _save() async {
    if (!_isValid || _saving) return;
    setState(() => _saving = true);
    final repo = ref.read(notesRepositoryProvider);
    final title = _titleController.text.trim();
    final body = _bodyController.text.trim();
    final habitId = _tag == _TagKind.habit ? _habitId : null;
    final dayKey = _tag == _TagKind.day ? _dayKey : null;
    try {
      final note = widget.note;
      if (note == null) {
        await repo.createNote(
          title: title,
          body: body,
          pinned: _pinned,
          habitId: habitId,
          dayKey: dayKey,
        );
      } else {
        await repo.updateNote(
          note.id,
          title: title,
          body: body,
          pinned: _pinned,
          habitId: habitId,
          dayKey: dayKey,
        );
      }
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final note = widget.note;
    if (note == null) return;
    final colors = context.orbitColors;
    final text = context.orbitText;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: colors.surface,
        title: Text('Delete note?', style: text.rowTitle),
        content: Text(
          'This note is removed from this phone.',
          style: text.body.copyWith(color: colors.muted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text('Cancel', style: text.body),
          ),
          TextButton(
            key: const Key('note-delete-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(
              'Delete',
              style: text.label.copyWith(color: colors.alert),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await ref.read(notesRepositoryProvider).deleteNote(note.id);
    if (mounted) Navigator.of(context).pop();
  }

  static String _dayLabel(String dayKey, String today) {
    if (dayKey == today) return 'Today';
    final d = KathmanduDay.fromDayKey(dayKey);
    if (d == null) return dayKey;
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = [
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
    return '${weekdays[d.weekday - 1]} ${d.day} ${months[d.month - 1]}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final habitsAsync = ref.watch(noteHabitChoicesProvider);

    return Padding(
      padding: EdgeInsets.only(
        left: space.space5,
        right: space.space5,
        top: space.space3,
        bottom: MediaQuery.of(context).viewInsets.bottom + space.space5,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: OrbitSizes.sheetHandleWidth,
                height: OrbitSizes.sheetHandleHeight,
                margin: EdgeInsets.only(bottom: space.space3),
                decoration: BoxDecoration(
                  color: colors.line,
                  borderRadius: BorderRadius.circular(radius.chip),
                ),
              ),
            ),
            Text(
              _isEdit ? 'Edit note' : 'New note',
              style: text.sheetTitle.copyWith(color: colors.ink),
            ),
            SizedBox(height: space.space3),
            Text('Title', style: text.labelS.copyWith(color: colors.text2)),
            SizedBox(height: space.space1),
            TextField(
              key: const Key('note-title'),
              controller: _titleController,
              autofocus: !_isEdit,
              textInputAction: TextInputAction.next,
              style: text.body.copyWith(color: colors.ink),
              decoration: InputDecoration(
                hintText: 'e.g. Run felt easy',
                hintStyle: text.body.copyWith(color: colors.text3),
                filled: true,
                fillColor: colors.surface2,
                isDense: true,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: space.space4,
                  vertical: OrbitSizes.fieldPaddingVertical,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(radius.card),
                  borderSide: BorderSide(
                    color: colors.line,
                    width: OrbitSizes.fieldBorder,
                  ),
                ),
              ),
              onChanged: (_) => setState(() {}),
            ),
            SizedBox(height: space.space3),
            Text('Body', style: text.labelS.copyWith(color: colors.text2)),
            SizedBox(height: space.space1),
            TextField(
              key: const Key('note-body'),
              controller: _bodyController,
              minLines: 4,
              maxLines: 8,
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.newline,
              style: text.body.copyWith(color: colors.ink),
              decoration: InputDecoration(
                hintText: 'Write it down…',
                hintStyle: text.body.copyWith(color: colors.text3),
                filled: true,
                fillColor: colors.surface2,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: space.space4,
                  vertical: OrbitSizes.fieldPaddingVertical,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(radius.card),
                  borderSide: BorderSide(
                    color: colors.line,
                    width: OrbitSizes.fieldBorder,
                  ),
                ),
              ),
              onChanged: (_) => setState(() {}),
            ),
            SizedBox(height: space.space3),
            _ToggleRow(
              key: const Key('note-pin'),
              icon: LucideIcons.pin,
              label: 'Pin note',
              value: _pinned,
              onTap: () => setState(() => _pinned = !_pinned),
            ),
            SizedBox(height: space.space3),
            Text('Tag', style: text.labelS.copyWith(color: colors.text2)),
            SizedBox(height: space.space1),
            SegmentedSelector(
              segments: const [
                OrbitSegment(label: 'None'),
                OrbitSegment(label: 'Habit'),
                OrbitSegment(label: 'Day'),
              ],
              selectedIndex: _tag.index,
              accentColor: colors.accent,
              onSelected: _selectTag,
            ),
            if (_tag == _TagKind.habit) ...[
              SizedBox(height: space.space2),
              habitsAsync.when(
                loading: () => const SizedBox.shrink(),
                error: (e, _) => Text(
                  '$e',
                  style: text.caption.copyWith(color: colors.alert),
                ),
                data: (habits) => habits.isEmpty
                    ? Text(
                        'No habits yet.',
                        style: text.caption.copyWith(color: colors.muted),
                      )
                    : Wrap(
                        spacing: space.space2,
                        runSpacing: space.space2,
                        children: [
                          for (final habit in habits)
                            _SelectChip(
                              key: Key('note-habit-${habit.id}'),
                              label: habit.name,
                              selected: _habitId == habit.id,
                              onTap: () =>
                                  setState(() => _habitId = habit.id),
                            ),
                        ],
                      ),
              ),
            ],
            if (_tag == _TagKind.day) ...[
              SizedBox(height: space.space2),
              _SelectChip(
                key: const Key('note-day'),
                label: _dayLabel(_dayKey, widget.today),
                icon: LucideIcons.calendarDays,
                selected: true,
                onTap: _pickDay,
              ),
            ],
            SizedBox(height: space.space4),
            _SaveButton(
              enabled: _isValid && !_saving,
              onTap: _save,
            ),
            SizedBox(height: space.space2),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(
                    'Cancel',
                    style: text.body.copyWith(color: colors.muted),
                  ),
                ),
                if (_isEdit)
                  TextButton(
                    key: const Key('note-delete'),
                    onPressed: _delete,
                    child: Text(
                      'Delete',
                      style: text.label.copyWith(color: colors.alert),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Surface toggle row (pin).
class _ToggleRow extends StatelessWidget {
  const _ToggleRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
    super.key,
  });

  final IconData icon;
  final String label;
  final bool value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Material(
      color: colors.surface2,
      shape: orbitShape(radius.chip),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: space.space3,
            vertical: space.space2,
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: OrbitSizes.iconSmall,
                color: value ? colors.ink : colors.text2,
              ),
              SizedBox(width: space.space2),
              Expanded(
                child: Text(
                  label,
                  style: text.label.copyWith(
                    color: value ? colors.ink : colors.text2,
                  ),
                ),
              ),
              Icon(
                value ? LucideIcons.check : LucideIcons.plus,
                size: OrbitSizes.iconSmall,
                color: value ? colors.ink : colors.text3,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A habit choice in the Tag → Habit picker.
class _SelectChip extends StatelessWidget {
  const _SelectChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Material(
      color: selected ? colors.accent : colors.surface2,
      shape: orbitShape(radius.chip),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: space.space3,
            vertical: space.space2,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: OrbitSizes.iconSmall,
                  color: selected ? colors.onAccent : colors.text2,
                ),
                SizedBox(width: space.space1),
              ],
              Text(
                label,
                style: text.label.copyWith(
                  color: selected ? colors.onAccent : colors.text2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Full-width Save CTA: accent when enabled, surface when not.
class _SaveButton extends StatelessWidget {
  const _SaveButton({required this.enabled, required this.onTap});

  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final radius = context.orbitRadius;

    return Material(
      key: const Key('note-save'),
      color: enabled ? colors.accent : colors.surface2,
      shape: orbitShape(radius.card),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: enabled ? onTap : null,
        child: SizedBox(
          height: OrbitSizes.controlTall,
          child: Center(
            child: Text(
              'Save',
              style: text.label.copyWith(
                color: enabled ? colors.onAccent : colors.text3,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
