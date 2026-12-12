import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/db/app_database.dart';
import '../../../core/haptics.dart';
import '../../../core/theme/orbit_colors.dart';
import '../../../core/theme/orbit_sizes.dart';
import '../../../core/theme/orbit_space.dart';
import '../../../core/theme/orbit_text.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/time/day_key.dart';
import '../../../core/time/kathmandu_day.dart';
import '../../../core/widgets/orbit_sheet.dart';
import '../domain/note_body.dart';
import '../providers/notes_providers.dart';

/// Full-screen note editor behind `/notes/new` and `/notes/:id`
/// (docs/redesign notes editor). One screen serves both modes: [noteId]
/// null = new note, otherwise the existing note is loaded live.
///
/// Notes stay on this phone: this screen never logs its fields and
/// nothing here reaches `coachContext`.
class NoteEditorScreen extends ConsumerWidget {
  const NoteEditorScreen({this.noteId, super.key});

  /// Null = new note; otherwise the note id from `/notes/:id`.
  final int? noteId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = noteId;
    if (id == null) return const NoteEditor(note: null);
    return ref.watch(noteByIdProvider(id)).when(
      loading: () => Scaffold(
        backgroundColor: context.orbitColors.ground,
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (error, _) => Scaffold(
        backgroundColor: context.orbitColors.ground,
        body: Center(child: Text('$error')),
      ),
      data: (note) => note == null
          ? const _NoteNotFound()
          : NoteEditor(note: note, key: ValueKey(note.id)),
    );
  }
}

class _NoteNotFound extends StatelessWidget {
  const _NoteNotFound();

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    return Scaffold(
      backgroundColor: colors.ground,
      body: Center(
        child: Text('Note not found', style: text.body.copyWith(color: colors.muted)),
      ),
    );
  }
}

/// One editable body line: a plain text line or a checklist item.
class _EditLine {
  _EditLine({
    required this.isItem,
    this.checked = false,
    String text = '',
    required this.id,
  }) : controller = TextEditingController(text: text),
       focusNode = FocusNode();

  final int id;
  final TextEditingController controller;
  final FocusNode focusNode;
  bool isItem;
  bool checked;

  void dispose() {
    controller.dispose();
    focusNode.dispose();
  }
}

/// The editor body: borderless title + note fields, tappable checklist
/// lines, tag chips and the bottom toolbar.
class NoteEditor extends ConsumerStatefulWidget {
  const NoteEditor({required this.note, super.key});

  /// Null = new note.
  final Note? note;

  @override
  ConsumerState<NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends ConsumerState<NoteEditor> {
  late final TextEditingController _titleController;
  late final List<_EditLine> _lines;
  late bool _pinned;
  int? _habitId;
  String? _dayKey;
  bool _saving = false;
  int _nextLineId = 1;

  bool get _isEdit => widget.note != null;

  @override
  void initState() {
    super.initState();
    final note = widget.note;
    _titleController = TextEditingController(text: note?.title ?? '');
    _pinned = note?.pinned == 1;
    _habitId = note?.habitId;
    _dayKey = note?.dayKey;
    final parsed = parseNoteBody(note?.body ?? '');
    _lines = parsed.isEmpty
        ? [_newLine()]
        : [for (final line in parsed) _newLine(line: line)];
  }

  _EditLine _newLine({
    NoteLine? line,
    bool isItem = false,
    bool checked = false,
    String text = '',
  }) {
    final parsed = line;
    final editLine = _EditLine(
      id: _nextLineId++,
      isItem: parsed?.isItem ?? isItem,
      checked: parsed?.checked ?? checked,
      text: parsed?.text ?? text,
    );
    editLine.controller.addListener(() => _onLineChanged(editLine));
    return editLine;
  }

  @override
  void dispose() {
    _titleController.dispose();
    for (final line in _lines) {
      line.dispose();
    }
    super.dispose();
  }

  String _serializeBody() {
    return _lines
        .map(
          (line) => serializeNoteLine(
            NoteLine(
              text: line.controller.text,
              checked: line.isItem ? line.checked : null,
            ),
          ),
        )
        .join('\n');
  }

  /// Saves the note. Returns true when a row was written; an empty NEW
  /// note is discarded silently (returns false, nothing written).
  Future<bool> _persist() async {
    final title = _titleController.text.trim();
    final body = _serializeBody().trim();
    final note = widget.note;
    if (note == null && title.isEmpty && body.isEmpty) return false;
    final repo = ref.read(notesRepositoryProvider);
    if (note == null) {
      await repo.createNote(
        title: title,
        body: body,
        pinned: _pinned,
        habitId: _habitId,
        dayKey: _dayKey,
      );
    } else {
      await repo.updateNote(
        note.id,
        title: title,
        body: body,
        pinned: _pinned,
        habitId: _habitId,
        dayKey: _dayKey,
      );
    }
    return true;
  }

  /// Back (app-bar button, system back via PopScope): autosave, no
  /// snackbar. An empty new note is discarded silently.
  Future<void> _onBack() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await _persist();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    if (mounted) Navigator.of(context).pop();
  }

  /// Save pill: persist, snackbar "Note saved", pop.
  Future<void> _onSave() async {
    if (_saving) return;
    await orbitHaptic(ref, HapticFeedback.selectionClick);
    setState(() => _saving = true);
    bool saved;
    try {
      saved = await _persist();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    if (!mounted) return;
    if (saved) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Note saved')),
      );
    }
    Navigator.of(context).pop();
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

  /// Enter (or a pasted newline) inside a line field: split the text at
  /// the first '\n'. On a non-empty checklist line the new line inherits
  /// the item marker; on an EMPTY checklist line Enter ends the list
  /// (the line becomes plain). Other new lines are parsed literally.
  void _onLineChanged(_EditLine line) {
    final text = line.controller.text;
    if (!text.contains('\n')) {
      setState(() {});
      return;
    }
    final parts = [
      for (final part in text.split('\n'))
        part.endsWith('\r') ? part.substring(0, part.length - 1) : part,
    ];
    line.controller.value = TextEditingValue(
      text: parts.first,
      selection: TextSelection.collapsed(offset: parts.first.length),
    );

    final index = _lines.indexOf(line);
    final wasItem = line.isItem;
    final emptyItem = wasItem && parts.first.trim().isEmpty;
    if (emptyItem) {
      line.isItem = false;
      line.checked = false;
    }

    final additions = <_EditLine>[
      for (var i = 1; i < parts.length; i++)
        if (i == 1 && wasItem && !emptyItem)
          _newLine(isItem: true, text: parts[i])
        else
          _newLineFromText(parts[i]),
    ];
    _lines.insertAll(index + 1, additions);
    setState(() {});
    if (additions.isNotEmpty) _focusLine(additions.first);
  }

  _EditLine _newLineFromText(String text) {
    final parsed = parseNoteBody(text);
    return parsed.isEmpty
        ? _newLine(text: '')
        : _newLine(
            isItem: parsed.first.isItem,
            checked: parsed.first.checked ?? false,
            text: parsed.first.text,
          );
  }

  /// "+ List item": appends an unchecked checklist line and focuses it.
  void _addListItem() {
    final line = _newLine(isItem: true);
    _lines.add(line);
    setState(() {});
    _focusLine(line);
  }

  void _focusLine(_EditLine line, {int offset = 0}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      line.focusNode.requestFocus();
      final length = line.controller.text.length;
      line.controller.selection = TextSelection.collapsed(
        offset: offset.clamp(0, length),
      );
    });
  }

  Future<void> _pickHabit() async {
    List<Habit> habits;
    try {
      habits = await ref.read(noteHabitChoicesProvider.future);
    } catch (_) {
      habits = const [];
    }
    if (!mounted) return;
    if (habits.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No habits yet.')),
      );
      return;
    }
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final picked = await showOrbitSheet<int>(
      context,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            space.space5,
            space.space4,
            space.space5,
            space.space4,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Tag habit',
                style: text.sheetTitle.copyWith(color: colors.ink),
              ),
              SizedBox(height: space.space3),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final habit in habits)
                      ListTile(
                        key: Key('note-habit-${habit.id}'),
                        dense: true,
                        title: Text(
                          habit.name,
                          style: text.body.copyWith(color: colors.ink),
                        ),
                        onTap: () =>
                            Navigator.of(sheetContext).pop(habit.id),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (picked != null && mounted) {
      setState(() => _habitId = picked);
    }
  }

  Future<void> _pickDay() async {
    final today = ref.read(dayKeyProvider);
    final current =
        KathmanduDay.fromDayKey(_dayKey ?? today) ??
        KathmanduDay.fromDayKey(today) ??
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
    final today = ref.watch(dayKeyProvider);
    final habits = ref.watch(noteHabitChoicesProvider).value;
    String? habitName;
    if (_habitId != null) {
      for (final habit in habits ?? const <Habit>[]) {
        if (habit.id == _habitId) {
          habitName = habit.name;
          break;
        }
      }
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Scaffold(
        backgroundColor: colors.ground,
        resizeToAvoidBottomInset: false,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(
                  space.space4,
                  space.space2,
                  space.space4,
                  space.space2,
                ),
                child: Row(
                  children: [
                    _TopBarButton(
                      key: const Key('note-editor-back'),
                      icon: LucideIcons.chevronLeft,
                      label: 'Back',
                      filled: false,
                      iconColor: colors.ink,
                      onTap: _onBack,
                    ),
                    const Spacer(),
                    _TopBarButton(
                      key: const Key('note-pin'),
                      icon: _pinned ? LucideIcons.pin : LucideIcons.pinOff,
                      label: 'Pin note',
                      filled: true,
                      iconColor: _pinned ? colors.ink : colors.text3,
                      onTap: () {
                        unawaited(
                          orbitHaptic(ref, HapticFeedback.selectionClick),
                        );
                        setState(() => _pinned = !_pinned);
                      },
                    ),
                    SizedBox(width: space.space2),
                    _SavePill(onTap: _onSave, saving: _saving),
                    if (_isEdit) ...[
                      SizedBox(width: space.space2),
                      _TopBarMenu(onTap: _delete),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.fromLTRB(
                    space.space4,
                    space.space2,
                    space.space4,
                    space.space6,
                  ),
                  children: [
                    TextField(
                      key: const Key('note-title'),
                      controller: _titleController,
                      autofocus: !_isEdit,
                      style: text.compactTitle.copyWith(color: colors.ink),
                      decoration: InputDecoration(
                        hintText: 'Title',
                        hintStyle: text.compactTitle.copyWith(
                          color: colors.text3,
                        ),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                    SizedBox(height: space.space3),
                    for (final line in _lines) _buildLine(line, text, colors, space),
                    if (_habitId != null || _dayKey != null) ...[
                      SizedBox(height: space.space3),
                      Wrap(
                        spacing: space.space2,
                        runSpacing: space.space2,
                        children: [
                          if (_habitId != null)
                            _TagChip(
                              key: const Key('note-tag-habit-chip'),
                              label: habitName ?? 'Habit',
                              onClear: () =>
                                  setState(() => _habitId = null),
                            ),
                          if (_dayKey != null)
                            _TagChip(
                              key: const Key('note-tag-day-chip'),
                              label: _dayLabel(_dayKey!, today),
                              onClear: () =>
                                  setState(() => _dayKey = null),
                            ),
                        ],
                      ),
                    ],
                    SizedBox(height: space.space2),
                    _AddListItemRow(onTap: _addListItem),
                  ],
                ),
              ),
              _EditorToolbar(
                onAddItem: _addListItem,
                onTagHabit: _pickHabit,
                onTagDay: _pickDay,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLine(
    _EditLine line,
    OrbitText text,
    OrbitColors colors,
    OrbitSpace space,
  ) {
    final field = TextField(
      key: Key('note-line-${line.id}'),
      controller: line.controller,
      focusNode: line.focusNode,
      keyboardType: TextInputType.multiline,
      minLines: 1,
      style: text.rowTitle.copyWith(
        fontWeight: FontWeight.w500,
        color: colors.ink,
      ),
      decoration: InputDecoration(
        hintText: line.isItem ? 'List item' : null,
        hintStyle: text.rowTitle.copyWith(
          fontWeight: FontWeight.w500,
          color: colors.text3,
        ),
        border: InputBorder.none,
        isDense: true,
        contentPadding: EdgeInsets.symmetric(vertical: space.space1),
      ),
    );
    if (!line.isItem) return field;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ChecklistToggle(
          checked: line.checked,
          onTap: () {
            unawaited(orbitHaptic(ref, HapticFeedback.selectionClick));
            setState(() => line.checked = !line.checked);
          },
        ),
        SizedBox(width: space.space2),
        Expanded(child: field),
      ],
    );
  }
}

/// 44 px square top-bar button. [filled] gives the surface tile used by
/// the pin toggle and overflow; the back button stays transparent.
class _TopBarButton extends StatelessWidget {
  const _TopBarButton({
    required this.icon,
    required this.label,
    required this.filled,
    required this.iconColor,
    required this.onTap,
    super.key,
  });

  final IconData icon;
  final String label;
  final bool filled;
  final Color iconColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final radius = context.orbitRadius;
    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: filled ? colors.surface : Colors.transparent,
        shape: orbitShape(radius.iconTile),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: OrbitSizes.controlCompact,
            height: OrbitSizes.controlCompact,
            child: Icon(icon, size: OrbitSizes.iconLarge, color: iconColor),
          ),
        ),
      ),
    );
  }
}

/// The overflow ("more") button for existing notes; opens the Delete
/// menu. Same 44 px surface tile as the pin toggle.
class _TopBarMenu extends StatelessWidget {
  const _TopBarMenu({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final radius = context.orbitRadius;
    return PopupMenuButton<String>(
      key: const Key('note-overflow'),
      tooltip: 'Note options',
      onSelected: (value) {
        if (value == 'delete') onTap();
      },
      itemBuilder: (context) => [
        PopupMenuItem<String>(
          value: 'delete',
          child: Text(
            'Delete',
            style: text.label.copyWith(color: colors.alert),
          ),
        ),
      ],
      child: Material(
        color: colors.surface,
        shape: orbitShape(radius.iconTile),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          width: OrbitSizes.controlCompact,
          height: OrbitSizes.controlCompact,
          child: Icon(
            LucideIcons.moreVertical,
            size: OrbitSizes.iconLarge,
            color: colors.text2,
          ),
        ),
      ),
    );
  }
}

/// Accent "Save" pill: check icon + label, 44 px tall, radius 12.
class _SavePill extends StatelessWidget {
  const _SavePill({required this.onTap, required this.saving});

  final VoidCallback onTap;
  final bool saving;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    return Material(
      key: const Key('note-save'),
      color: colors.accent,
      shape: orbitShape(radius.fab),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: saving ? null : onTap,
        child: SizedBox(
          height: OrbitSizes.controlCompact,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: space.space3),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  LucideIcons.check,
                  size: OrbitSizes.iconSmall,
                  color: colors.onAccent,
                ),
                SizedBox(width: space.space1),
                Text(
                  'Save',
                  style: text.label.copyWith(color: colors.onAccent),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A set tag chip ("Morning Run ×", "Fri 12 Dec ×"); the x clears it.
class _TagChip extends StatelessWidget {
  const _TagChip({
    required this.label,
    required this.onClear,
    super.key,
  });

  final String label;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: space.space2 + space.space1,
        vertical: space.space1,
      ),
      decoration: ShapeDecoration(
        color: colors.surface2,
        shape: orbitShape(radius.chip),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: text.label.copyWith(color: colors.text2),
          ),
          SizedBox(width: space.space1),
          GestureDetector(
            onTap: onClear,
            child: Icon(
              LucideIcons.x,
              size: OrbitSizes.iconSmall,
              color: colors.text3,
            ),
          ),
        ],
      ),
    );
  }
}

/// "+ List item" row under the body.
class _AddListItemRow extends StatelessWidget {
  const _AddListItemRow({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Material(
      key: const Key('note-add-item'),
      color: colors.surface,
      shape: orbitShape(radius.card),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: OrbitSizes.controlCompact,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: space.space3),
            child: Row(
              children: [
                Icon(
                  LucideIcons.listPlus,
                  size: OrbitSizes.iconSmall,
                  color: colors.text2,
                ),
                SizedBox(width: space.space2),
                Text(
                  '+ List item',
                  style: text.label.copyWith(color: colors.text2),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Tappable checklist checkbox: filled square when done, outline when
/// open. 32 px tap target around a 20 px glyph.
class _ChecklistToggle extends StatelessWidget {
  const _ChecklistToggle({required this.checked, required this.onTap});

  final bool checked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    return Semantics(
      button: true,
      label: checked ? 'Uncheck item' : 'Check item',
      child: GestureDetector(
        onTap: onTap,
        child: SizedBox(
          width: 32,
          height: 32,
          child: Icon(
            checked ? LucideIcons.checkSquare : LucideIcons.square,
            size: OrbitSizes.iconLarge,
            color: checked ? colors.done : colors.text3,
          ),
        ),
      ),
    );
  }
}

/// Bottom toolbar pinned above the keyboard (or the safe area when the
/// keyboard is closed): List item, Tag habit, Tag day.
class _EditorToolbar extends StatelessWidget {
  const _EditorToolbar({
    required this.onAddItem,
    required this.onTagHabit,
    required this.onTagDay,
  });

  final VoidCallback onAddItem;
  final VoidCallback onTagHabit;
  final VoidCallback onTagDay;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final space = context.orbitSpace;
    final viewInsets = MediaQuery.viewInsetsOf(context).bottom;
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    final bottomInset = viewInsets > safeBottom ? viewInsets : safeBottom;

    return Container(
      key: const Key('note-toolbar'),
      color: colors.ground,
      padding: EdgeInsets.fromLTRB(
        space.space4,
        space.space2,
        space.space4,
        bottomInset + space.space2,
      ),
      child: Row(
        children: [
          _ToolButton(
            key: const Key('note-tool-item'),
            icon: LucideIcons.listPlus,
            label: 'List item',
            onTap: onAddItem,
          ),
          SizedBox(width: space.space2),
          _ToolButton(
            key: const Key('note-tool-habit'),
            icon: LucideIcons.tag,
            label: 'Tag habit',
            onTap: onTagHabit,
          ),
          SizedBox(width: space.space2),
          _ToolButton(
            key: const Key('note-tool-day'),
            icon: LucideIcons.calendarDays,
            label: 'Tag day',
            onTap: onTagDay,
          ),
        ],
      ),
    );
  }
}

/// 44 px surface toolbar icon button, radius 10.
class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.icon,
    required this.label,
    required this.onTap,
    super.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final radius = context.orbitRadius;
    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: colors.surface,
        shape: orbitShape(radius.card),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: OrbitSizes.controlCompact,
            height: OrbitSizes.controlCompact,
            child: Icon(icon, size: OrbitSizes.iconLarge, color: colors.ink),
          ),
        ),
      ),
    );
  }
}
