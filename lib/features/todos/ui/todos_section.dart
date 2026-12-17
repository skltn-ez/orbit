import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/db/app_database.dart';
import '../../../core/haptics.dart';
import '../../../core/motion/orbit_motion.dart';
import '../../../core/theme/orbit_sizes.dart';
import '../../../core/time/clock.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/pop_on_change.dart';
import '../data/todo_repository.dart';
import '../providers/todo_providers.dart';
import 'todo_format.dart';
import 'todo_sheet.dart';

/// The "To-dos" section on Today: one card with the open to-dos, an
/// "Add a to-do" row that opens the add sheet, and a "Done (n)" row that
/// expands the last 7 days.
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
  bool _showDone = false;

  /// "See all" expands the card to every open to-do; "Show less" folds it.
  bool _expanded = false;

  /// To-dos ticked in the last few frames. `watchOpen` drops a row the
  /// instant `doneAt` is set, which would unmount it before [PopOnChange]
  /// can play — these stay rendered as done for one pop, then fold into
  /// "Done (n)".
  final Map<int, _JustDone> _justDone = {};
  Timer? _justDoneTimer;

  /// Open to-dos shown on the card before "See all".
  static const int visibleOpenCount = 3;

  /// Row padding from the approved mockup.
  static const double rowVerticalPadding = 12;

  /// Checkbox size and ring.
  static const double checkboxSize = OrbitSizes.iconXXLarge;
  static const double ringWidth = OrbitSizes.quoteRuleWidth;

  @override
  void dispose() {
    _justDoneTimer?.cancel();
    super.dispose();
  }

  Future<void> _toggle(Todo todo) async {
    // Where the row sits now, so a just-ticked row keeps its place for the pop.
    final openNow = ref.read(todoBoardProvider).value?.open ?? const <Todo>[];
    final index = openNow.indexWhere((t) => t.id == todo.id);
    final nowDone = await ref.read(todoRepositoryProvider).toggleTodo(todo.id);
    if (!mounted) return;
    if (nowDone) {
      await orbitHaptic(ref, HapticFeedback.lightImpact);
      setState(() {
        _justDone[todo.id] = _JustDone(
          todo.copyWith(
            doneAt: Value(ref.read(clockProvider)().millisecondsSinceEpoch),
          ),
          index < 0 ? 0 : index,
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

  void _openSheet([Todo? todo]) {
    TodoSheet.show(context, today: widget.today, todo: todo);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final board = ref.watch(todoBoardProvider).value;
    final open = [...?board?.open];
    final justDone = _justDone.values.toList()
      ..sort((a, b) => a.index.compareTo(b.index));
    for (final entry in justDone) {
      if (!open.any((t) => t.id == entry.todo.id)) {
        open.insert(
          entry.index > open.length ? open.length : entry.index,
          entry.todo,
        );
      }
    }
    final done = [
      for (final t in board?.done ?? const <Todo>[])
        if (!_justDone.containsKey(t.id)) t,
    ];

    final openCount = board?.open.length ?? 0;
    final canToggle = openCount > visibleOpenCount;

    final rows = <Widget>[
      for (final todo in _expanded ? open : open.take(visibleOpenCount))
        _TodoRow(
          todo: todo,
          today: widget.today,
          onToggle: () => _toggle(todo),
          onEdit: () => _openSheet(todo),
        ),
      if (_showDone)
        for (final todo in done)
          _TodoRow(
            todo: todo,
            today: widget.today,
            onToggle: () => _toggle(todo),
            onEdit: () => _openSheet(todo),
          ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'To-dos',
              style: text.rowTitle.copyWith(
                color: colors.ink,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (openCount > 0)
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: _CardHeaderCount(
                    left: openCount,
                    expanded: _expanded,
                    canToggle: canToggle,
                    onToggle: () => setState(() => _expanded = !_expanded),
                  ),
                ),
              ),
          ],
        ),
        SizedBox(height: space.space2),

        // ---- one card: rows, add row, done rows ----
        Material(
          key: const Key('todos-card'),
          color: colors.surface,
          shape: orbitShape(radius.card),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                if (i > 0) _divider(context),
                rows[i],
              ],
              if (rows.isNotEmpty) _divider(context),
              _AddRow(onTap: () => _openSheet()),
            ],
          ),
        ),

        // ---- done (last 7 days) ----
        if (done.isNotEmpty) ...[
          SizedBox(height: space.space1),
          InkWell(
            key: const Key('todo-done-toggle'),
            onTap: () => setState(() => _showDone = !_showDone),
            borderRadius: BorderRadius.circular(radius.radiusSm),
            child: SizedBox(
              height: OrbitSizes.controlCompact,
              child: Row(
                children: [
                  Text(
                    'Done (${done.length})',
                    style: text.caption.copyWith(color: colors.muted),
                  ),
                  SizedBox(width: space.space1),
                  Icon(
                    _showDone
                        ? LucideIcons.chevronDown
                        : LucideIcons.chevronRight,
                    size: OrbitSizes.iconSmall,
                    color: colors.muted,
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  /// 1 px hairline divider, inset 16 from both edges of the card.
  Widget _divider(BuildContext context) {
    final colors = context.orbitColors;
    final space = context.orbitSpace;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: space.space4),
      child: Container(height: OrbitSizes.hairline, color: colors.hairline),
    );
  }
}

/// "n left" on the card header row, plus "· See all" or "· Show less" when
/// there are more than [_TodosSectionState.visibleOpenCount] open. The count
/// may ellipsize; the header title beside it never does.
class _CardHeaderCount extends StatelessWidget {
  const _CardHeaderCount({
    required this.left,
    required this.expanded,
    required this.canToggle,
    required this.onToggle,
  });

  final int left;
  final bool expanded;
  final bool canToggle;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final caption = text.caption;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(
            '$left left',
            style: caption.copyWith(color: colors.text3),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (canToggle) ...[
          Text(' · ', style: caption.copyWith(color: colors.text3)),
          InkWell(
            key: const Key('todo-see-all'),
            onTap: onToggle,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: kMinInteractiveDimension,
                minWidth: kMinInteractiveDimension,
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  expanded ? 'Show less' : 'See all',
                  style: caption.copyWith(
                    color: colors.text2,
                    fontWeight: FontWeight.w700,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// "Add a to-do" — the last row of the card. Opens the add sheet, where the
/// title and the due date are picked.
class _AddRow extends StatelessWidget {
  const _AddRow({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;

    return InkWell(
      key: const Key('todo-add-row'),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: kMinInteractiveDimension),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: space.space4,
            vertical: _TodosSectionState.rowVerticalPadding,
          ),
          child: Row(
            children: [
              Icon(
                LucideIcons.plus,
                size: OrbitSizes.iconMedium,
                color: colors.muted,
              ),
              SizedBox(width: space.space2),
              Text(
                'Add a to-do',
                style: text.body.copyWith(color: colors.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One to-do row: circle → done, long-press → edit. The due day is a quiet
/// caption, or the coral "Overdue" chip. Coral is used for that chip only.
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
      child: InkWell(
        onTap: onToggle,
        onLongPress: onEdit,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: kMinInteractiveDimension,
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: space.space4,
              vertical: _TodosSectionState.rowVerticalPadding,
            ),
            child: Row(
              children: [
                SizedBox(
                  width: _TodosSectionState.checkboxSize,
                  height: _TodosSectionState.checkboxSize,
                  child: done
                      ? Icon(
                          LucideIcons.checkCircle2,
                          size: _TodosSectionState.checkboxSize,
                          color: colors.done,
                        )
                      : DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: colors.muted,
                              width: _TodosSectionState.ringWidth,
                            ),
                          ),
                        ),
                ),
                SizedBox(width: space.space3),
                Expanded(
                  child: Text(
                    todo.title,
                    style: text.rowTitle.copyWith(
                      color: done ? colors.muted : colors.ink,
                      decoration: done ? TextDecoration.lineThrough : null,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (dueDay != null) ...[
                  SizedBox(width: space.space2),
                  if (overdue)
                    _OverdueChip(radius: radius.radiusMd)
                  else
                    Text(
                      todoDueLabel(dueDay, today),
                      style: text.caption.copyWith(color: colors.text3),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A just-ticked to-do kept on the card for one pop, at its old [index].
class _JustDone {
  const _JustDone(this.todo, this.index);

  final Todo todo;
  final int index;
}

/// The coral "Overdue" pill: `alert` fill, `on-block` text, 10 px radius.
class _OverdueChip extends StatelessWidget {
  const _OverdueChip({required this.radius});

  /// Unused by design (the chip keeps its own 10 px corner); kept so the
  /// caller states where it sits in the radius scale.
  final double radius;

  static const double chipRadius = 10;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: space.space2,
        vertical: space.space1,
      ),
      decoration: BoxDecoration(
        color: colors.alert,
        borderRadius: BorderRadius.circular(chipRadius),
      ),
      child: Text(
        'Overdue',
        style: text.caption.copyWith(color: colors.onBlock),
      ),
    );
  }
}
