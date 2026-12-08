import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/db/app_database.dart';
import '../../../core/motion/orbit_motion.dart';
import '../../../core/time/clock.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/appear_on_mount.dart';
import '../../../core/widgets/pop_on_change.dart';
import '../data/todo_repository.dart';
import '../providers/todo_providers.dart';
import 'todo_format.dart';
import 'todo_sheet.dart';

/// The "To-dos" section on Today: a quick-add row, the open to-dos, and a
/// collapsible "Done (n)" row for the last 7 days.
///
/// Tick = done (pop + light haptic), long-press = edit sheet with delete +
/// Undo. See docs/phase8/SPEC.md.
class TodosSection extends ConsumerStatefulWidget {
  const TodosSection({required this.today, super.key});

  /// Today's 'YYYY-MM-DD' from the app clock.
  final String today;

  @override
  ConsumerState<TodosSection> createState() => _TodosSectionState();
}

class _TodosSectionState extends ConsumerState<TodosSection> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  String? _dueDay;
  bool _showDone = false;

  /// To-dos ticked in the last few frames. `watchOpen` drops a row the
  /// instant `doneAt` is set, which would unmount it before [PopOnChange]
  /// can play — these stay rendered as done for one pop, then fold into
  /// "Done (n)".
  final Map<int, Todo> _justDone = {};
  Timer? _justDoneTimer;

  @override
  void dispose() {
    _justDoneTimer?.cancel();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  bool get _canAdd => _controller.text.trim().isNotEmpty;

  Future<void> _add() async {
    final title = _controller.text.trim();
    if (title.isEmpty) return;
    await ref
        .read(todoRepositoryProvider)
        .addTodo(title: title, dueDay: _dueDay);
    if (!mounted) return;
    _controller.clear();
    setState(() => _dueDay = null);
    // Keep the field focused so several to-dos can be typed in a row.
    _focusNode.requestFocus();
  }

  Future<void> _pickDueDay() async {
    final parts = widget.today.split('-');
    final today = DateTime(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    );
    final current = _dueDay == null
        ? today
        : () {
            final p = _dueDay!.split('-');
            return DateTime(
              int.parse(p[0]),
              int.parse(p[1]),
              int.parse(p[2]),
            );
          }();
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(today.year - 5),
      lastDate: DateTime(today.year + 5),
    );
    if (picked == null || !mounted) return;
    setState(() => _dueDay = dayKeyOf(picked));
  }

  Future<void> _toggle(Todo todo) async {
    final nowDone = await ref.read(todoRepositoryProvider).toggleTodo(todo.id);
    if (!mounted) return;
    if (nowDone) {
      await HapticFeedback.lightImpact();
      setState(() {
        _justDone[todo.id] = todo.copyWith(
          doneAt: Value(ref.read(clockProvider)().millisecondsSinceEpoch),
        );
      });
      _justDoneTimer?.cancel();
      _justDoneTimer = Timer(OrbitMotion.normal, () {
        if (mounted) setState(() => _justDone.clear());
      });
    } else if (_justDone.remove(todo.id) != null) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final board = ref.watch(todoBoardProvider).value;
    final open = [...?board?.open];
    for (final entry in _justDone.entries) {
      if (!open.any((t) => t.id == entry.key)) open.add(entry.value);
    }
    final done = [
      for (final t in board?.done ?? const <Todo>[])
        if (!_justDone.containsKey(t.id)) t,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'To-dos',
              style: text.label.copyWith(color: colors.muted),
            ),
            if (open.isNotEmpty) ...[
              SizedBox(width: space.space2),
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: space.space2,
                  vertical: 1,
                ),
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(radius.radiusRound),
                ),
                child: Text(
                  '${open.length}',
                  style: text.caption.copyWith(color: colors.muted),
                ),
              ),
            ],
          ],
        ),
        SizedBox(height: space.space2),

        // ---- quick add ----
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const Key('todo-quick-add'),
                controller: _controller,
                focusNode: _focusNode,
                maxLength: 120,
                textInputAction: TextInputAction.done,
                style: text.body.copyWith(color: colors.ink),
                decoration: InputDecoration(
                  hintText: 'Add a to-do',
                  hintStyle: text.body.copyWith(color: colors.muted),
                  counterText: '',
                  filled: true,
                  fillColor: colors.surface,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: space.space4,
                    vertical: space.space3,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(radius.radiusMd),
                    borderSide: BorderSide.none,
                  ),
                ),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _add(),
              ),
            ),
            SizedBox(width: space.space2),
            Semantics(
              button: true,
              label: 'Add to-do',
              child: Material(
                color: _canAdd
                    ? colors.habit
                    : colors.surface,
                borderRadius: BorderRadius.circular(radius.radiusMd),
                child: InkWell(
                  key: const Key('todo-add-button'),
                  onTap: _canAdd ? _add : null,
                  borderRadius: BorderRadius.circular(radius.radiusMd),
                  child: SizedBox(
                    width: 48,
                    height: 48,
                    child: Icon(
                      LucideIcons.plus,
                      size: 20,
                      color: _canAdd ? colors.onBlock : colors.muted,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        SizedBox(height: space.space2),
        Row(
          children: [
            _DueChip(
              key: const Key('todo-quick-due'),
              label: _dueDay == null ? 'No date' : todoDueLabel(_dueDay!, widget.today),
              active: _dueDay != null,
              onTap: _pickDueDay,
            ),
            if (_dueDay != null) ...[
              SizedBox(width: space.space1),
              IconButton(
                tooltip: 'Clear date',
                visualDensity: VisualDensity.compact,
                icon: Icon(LucideIcons.x, size: 14, color: colors.muted),
                onPressed: () => setState(() => _dueDay = null),
              ),
            ],
          ],
        ),

        if (open.isEmpty && done.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(vertical: space.space3),
            child: Text(
              'Nothing to do. Add the first one above.',
              style: text.body.copyWith(color: colors.muted),
            ),
          )
        else ...[
          SizedBox(height: space.space3),
          for (final todo in open)
            AppearOnMount(
              key: ValueKey('todo-${todo.id}'),
              child: _TodoRow(
                todo: todo,
                today: widget.today,
                onToggle: () => _toggle(todo),
                onEdit: () => TodoSheet.show(
                  context,
                  today: widget.today,
                  todo: todo,
                ),
              ),
            ),
        ],

        // ---- done (last 7 days) ----
        if (done.isNotEmpty) ...[
          SizedBox(height: space.space1),
          InkWell(
            key: const Key('todo-done-toggle'),
            onTap: () => setState(() => _showDone = !_showDone),
            borderRadius: BorderRadius.circular(radius.radiusSm),
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: space.space2),
              child: Row(
                children: [
                  Icon(
                    _showDone
                        ? LucideIcons.chevronDown
                        : LucideIcons.chevronRight,
                    size: 16,
                    color: colors.muted,
                  ),
                  SizedBox(width: space.space1),
                  Text(
                    'Done (${done.length})',
                    style: text.caption.copyWith(color: colors.muted),
                  ),
                ],
              ),
            ),
          ),
          if (_showDone)
            for (final todo in done)
              AppearOnMount(
                key: ValueKey('todo-done-${todo.id}'),
                child: _TodoRow(
                  todo: todo,
                  today: widget.today,
                  onToggle: () => _toggle(todo),
                  onEdit: () => TodoSheet.show(
                    context,
                    today: widget.today,
                    todo: todo,
                  ),
                ),
              ),
        ],
      ],
    );
  }
}

/// One to-do row: circle → done, long-press → edit.
class _TodoRow extends StatelessWidget {
  const _TodoRow({
    required this.todo,
    required this.today,
    required this.onToggle,
    required this.onEdit,
  });

  final Todo todo;
  final String today;
  final VoidCallback onToggle;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final done = todo.doneAt != null;
    final dueDay = todo.dueDay;
    final overdue = !done && todoIsOverdue(dueDay, today);

    return PopOnChange(
      trigger: done,
      child: Padding(
        padding: EdgeInsets.only(bottom: space.space2),
        child: Material(
          color: colors.surface,
          borderRadius: BorderRadius.circular(radius.radiusMd),
          child: InkWell(
            onTap: onToggle,
            onLongPress: onEdit,
            borderRadius: BorderRadius.circular(radius.radiusMd),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: space.space4,
                vertical: space.space3,
              ),
              child: Row(
                children: [
                  Icon(
                    done ? LucideIcons.checkCircle2 : LucideIcons.circle,
                    size: 20,
                    color: done ? colors.habit : colors.muted,
                  ),
                  SizedBox(width: space.space3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          todo.title,
                          style: text.rowTitle.copyWith(
                            color: done ? colors.muted : colors.ink,
                            decoration: done
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (dueDay != null) ...[
                          SizedBox(height: space.space1),
                          Row(
                            children: [
                              if (overdue) ...[
                                _OverdueChip(),
                                SizedBox(width: space.space1),
                              ],
                              Text(
                                todoDueLabel(dueDay, today),
                                style: text.caption.copyWith(
                                  color: overdue ? colors.alert : colors.muted,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The coral "Overdue" pill — `alert` is used for this and nothing else in
/// the To-dos section.
class _OverdueChip extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: space.space2, vertical: 1),
      decoration: BoxDecoration(
        color: colors.alert.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(radius.radiusRound),
      ),
      child: Text(
        'Overdue',
        style: text.caption.copyWith(color: colors.alert),
      ),
    );
  }
}

/// The rounded "No date" / "Mar 12" chip used by the quick-add row.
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
