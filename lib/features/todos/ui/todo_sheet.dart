import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/db/app_database.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/orbit_sheet.dart';
import '../data/todo_repository.dart';
import 'todo_format.dart';

/// Add or edit one to-do (title + optional due day), with delete in edit
/// mode. Opened from the Today quick-add row (long-press a row) and from the
/// "Create new" menu.
class TodoSheet extends ConsumerStatefulWidget {
  const TodoSheet({required this.today, this.todo, super.key});

  /// Today's 'YYYY-MM-DD' — the date picker's anchor and the due-day label.
  final String today;

  /// Null = add mode.
  final Todo? todo;

  static Future<void> show(
    BuildContext context, {
    required String today,
    Todo? todo,
  }) {
    return showOrbitSheet<void>(
      context,
      builder: (_) => TodoSheet(today: today, todo: todo),
    );
  }

  @override
  ConsumerState<TodoSheet> createState() => _TodoSheetState();
}

class _TodoSheetState extends ConsumerState<TodoSheet> {
  late final TextEditingController _controller;
  String? _dueDay;
  String? _error;
  bool _saving = false;

  bool get _isEdit => widget.todo != null;

  @override
  void initState() {
    super.initState();
    final todo = widget.todo;
    _controller = TextEditingController(text: todo?.title ?? '');
    _dueDay = todo?.dueDay;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _isValid {
    final title = _controller.text.trim();
    return title.isNotEmpty && title.length <= 120;
  }

  Future<void> _pickDueDay() async {
    final today = _parse(widget.today);
    final current = _dueDay == null ? today : _parse(_dueDay!);
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(today.year - 5),
      lastDate: DateTime(today.year + 5),
    );
    if (picked == null || !mounted) return;
    setState(() => _dueDay = dayKeyOf(picked));
  }

  Future<void> _save() async {
    if (!_isValid || _saving) return;
    setState(() => _saving = true);
    final repo = ref.read(todoRepositoryProvider);
    final title = _controller.text.trim();
    try {
      if (_isEdit) {
        await repo.editTodo(
          widget.todo!.id,
          title: title,
          dueDay: _dueDay,
          clearDueDay: _dueDay == null,
        );
      } else {
        await repo.addTodo(title: title, dueDay: _dueDay);
      }
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final todo = widget.todo;
    if (todo == null) return;
    final repo = ref.read(todoRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final deleted = await repo.deleteTodo(todo.id);
    if (!mounted) return;
    Navigator.of(context).pop();
    if (deleted == null) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text('Deleted "${deleted.title}"'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => repo.restoreTodo(deleted),
        ),
      ),
    );
  }

  static DateTime _parse(String dayKey) {
    final parts = dayKey.split('-');
    return DateTime(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final dueDay = _dueDay;

    return Padding(
      padding: EdgeInsets.only(
        left: space.space5,
        right: space.space5,
        top: space.space4,
        bottom: MediaQuery.of(context).viewInsets.bottom + space.space5,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _isEdit ? 'Edit to-do' : 'New to-do',
            style: text.rowTitle.copyWith(color: colors.ink),
          ),
          SizedBox(height: space.space1),
          Text(
            'One line. No repeats, no reminders.',
            style: text.caption.copyWith(color: colors.muted),
          ),
          SizedBox(height: space.space4),
          TextField(
            key: const Key('todo-title'),
            controller: _controller,
            autofocus: !_isEdit,
            maxLength: 120,
            textInputAction: TextInputAction.done,
            style: text.body.copyWith(color: colors.ink),
            decoration: InputDecoration(
              hintText: 'e.g. Pay the electricity bill',
              hintStyle: text.body.copyWith(color: colors.muted),
              errorText: _error,
              filled: true,
              fillColor: colors.ground,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(radius.radiusMd),
                borderSide: BorderSide.none,
              ),
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _save(),
          ),
          SizedBox(height: space.space3),
          Row(
            children: [
              _DueChip(
                key: const Key('todo-due-chip'),
                label: dueDay == null
                    ? 'No date'
                    : todoDueLabel(dueDay, widget.today),
                active: dueDay != null,
                onTap: _pickDueDay,
              ),
              if (dueDay != null) ...[
                SizedBox(width: space.space1),
                IconButton(
                  key: const Key('todo-due-clear'),
                  tooltip: 'Clear date',
                  icon: Icon(LucideIcons.x, size: 16, color: colors.muted),
                  onPressed: () => setState(() => _dueDay = null),
                ),
              ],
            ],
          ),
          SizedBox(height: space.space4),
          Material(
            color: colors.habit,
            borderRadius: BorderRadius.circular(radius.radiusMd),
            child: InkWell(
              onTap: _isValid && !_saving ? _save : null,
              borderRadius: BorderRadius.circular(radius.radiusMd),
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: space.space3),
                child: Center(
                  child: Text(
                    _isEdit ? 'Save' : 'Add to-do',
                    style: text.label.copyWith(
                      color: _isValid ? colors.onBlock : colors.muted,
                    ),
                  ),
                ),
              ),
            ),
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
                  key: const Key('todo-delete'),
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
    );
  }
}

/// The rounded "No date" / "Mar 12" chip that opens the date picker.
class _DueChip extends StatelessWidget {
  const _DueChip({
    required this.label,
    required this.active,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Semantics(
      button: true,
      label: 'Due date: $label',
      child: Material(
        color: active ? colors.train.withValues(alpha: 0.18) : colors.surface,
        borderRadius: BorderRadius.circular(radius.radiusRound),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(radius.radiusRound),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: space.space3,
              vertical: space.space1,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  LucideIcons.calendarDays,
                  size: 14,
                  color: colors.muted,
                ),
                SizedBox(width: space.space1),
                Text(
                  label,
                  style: text.caption.copyWith(
                    color: active ? colors.ink : colors.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
