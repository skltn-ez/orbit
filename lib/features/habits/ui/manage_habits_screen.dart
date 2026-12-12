import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/db/app_database.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/orbit_glyph.dart';
import '../data/habit_repository.dart';
import '../providers/habit_providers.dart';

/// Manage habits: drag-to-reorder active habits, unarchive archived ones.
class ManageHabitsScreen extends ConsumerWidget {
  const ManageHabitsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final habitsAsync = ref.watch(allHabitsProvider);

    return Scaffold(
      backgroundColor: colors.ground,
      body: SafeArea(
        child: habitsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('$e')),
          data: (all) {
            final active = all.where((h) => h.archivedAt == null).toList();
            final archived = all.where((h) => h.archivedAt != null).toList();
            return ListView(
              padding: EdgeInsets.symmetric(
                horizontal: space.space5,
                vertical: space.space4,
              ),
              children: [
                Row(
                  children: [
                    IconButton(
                      icon: Icon(LucideIcons.arrowLeft, color: colors.ink),
                      onPressed: () => context.pop(),
                    ),
                    Expanded(
                      child: Text(
                        'Manage habits',
                        style: text.screenTitle.copyWith(color: colors.ink),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: space.space2),
                Text(
                  'Drag to reorder. Tap a habit to edit it.',
                  style: text.caption.copyWith(color: colors.muted),
                ),
                SizedBox(height: space.space4),
                if (active.isEmpty)
                  Text(
                    'No habits yet.',
                    style: text.body.copyWith(color: colors.muted),
                  )
                else
                  _ReorderableHabitList(habits: active),
                if (archived.isNotEmpty) ...[
                  SizedBox(height: space.space6),
                  Text(
                    'Archived (${archived.length})',
                    style: text.label.copyWith(color: colors.muted),
                  ),
                  SizedBox(height: space.space2),
                  for (final habit in archived)
                    _ArchivedRow(habit: habit),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ReorderableHabitList extends ConsumerStatefulWidget {
  const _ReorderableHabitList({required this.habits});

  final List<Habit> habits;

  @override
  ConsumerState<_ReorderableHabitList> createState() =>
      _ReorderableHabitListState();
}

class _ReorderableHabitListState
    extends ConsumerState<_ReorderableHabitList> {
  late List<Habit> _items;

  @override
  void initState() {
    super.initState();
    _items = List.of(widget.habits);
  }

  @override
  void didUpdateWidget(_ReorderableHabitList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.habits != widget.habits) {
      _items = List.of(widget.habits);
    }
  }

  Future<void> _onReorder(int oldIndex, int newIndex) async {
    setState(() {
      if (newIndex > oldIndex) newIndex -= 1;
      final item = _items.removeAt(oldIndex);
      _items.insert(newIndex, item);
    });
    await ref
        .read(habitRepositoryProvider)
        .reorderHabits([for (final h in _items) h.id]);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return ReorderableListView(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      onReorder: _onReorder,
      children: [
        for (final habit in _items)
          Container(
            key: ValueKey(habit.id),
            margin: EdgeInsets.only(bottom: space.space2),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(radius.radiusMd),
            ),
            child: ListTile(
              contentPadding: EdgeInsets.symmetric(
                horizontal: space.space4,
                vertical: space.space1,
              ),
              leading: Icon(LucideIcons.gripVertical, color: colors.muted),
              title: Row(
                children: [
                  OrbitGlyph(
                    icon: habit.icon,
                    fallback: LucideIcons.repeat,
                    size: 16,
                    color: colors.ink,
                  ),
                  SizedBox(width: space.space2),
                  Expanded(
                    child: Text(
                      habit.name,
                      style: text.rowTitle.copyWith(color: colors.ink),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              subtitle: Text(
                _kindLabel(habit.kind),
                style: text.caption.copyWith(color: colors.muted),
              ),
              trailing: IconButton(
                icon: Icon(LucideIcons.pencil, color: colors.muted),
                onPressed: () => context.push('/habit/${habit.id}/edit'),
              ),
            ),
          ),
      ],
    );
  }

  static String _kindLabel(String kind) => switch (kind) {
    'check' => 'Check',
    'count' => 'Count',
    'duration' => 'Duration',
    _ => kind,
  };
}

class _ArchivedRow extends ConsumerWidget {
  const _ArchivedRow({required this.habit});

  final Habit habit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Container(
      margin: EdgeInsets.only(bottom: space.space2),
      padding: EdgeInsets.symmetric(
        horizontal: space.space4,
        vertical: space.space2,
      ),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(radius.radiusMd),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              habit.name,
              style: text.rowTitle.copyWith(color: colors.muted),
            ),
          ),
          TextButton(
            onPressed: () =>
                ref.read(habitRepositoryProvider).unarchiveHabit(habit.id),
            child: Text(
              'Unarchive',
              style: text.label.copyWith(color: colors.habit),
            ),
          ),
        ],
      ),
    );
  }
}
