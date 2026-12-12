import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/db/app_database.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/emoji_icon_picker.dart';
import '../../../core/widgets/orbit_glyph.dart';
import '../../../core/widgets/orbit_snackbar.dart';
import '../../../core/widgets/orbit_sheet.dart';
import '../../appearance/providers/appearance_providers.dart';
import '../../calendar_sync/ui/calendar_sync_section.dart';
import '../data/plan_repository.dart';
import '../providers/plan_providers.dart';
import 'plan_format.dart';
import 'plan_sheet_actions.dart';

/// Settings -> Plan: the weekly plan items, active and archived.
///
/// Active rows open the editor sheet and can be archived (undoable).
/// Archived rows can be restored or deleted for good (behind a confirm).
class PlanManageScreen extends ConsumerWidget {
  const PlanManageScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final itemsAsync = ref.watch(planItemsProvider);
    final today = ref.watch(planTodayProvider);

    return Scaffold(
      backgroundColor: colors.ground,
      appBar: AppBar(
        backgroundColor: colors.ground,
        foregroundColor: colors.ink,
        title: Text(
          'Plan',
          style: text.screenTitle.copyWith(color: colors.ink),
        ),
      ),
      body: itemsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (all) {
          final active = [
            for (final item in all)
              if (item.archivedAt == null) item,
          ];
          final archived = [
            for (final item in all)
              if (item.archivedAt != null) item,
          ];
          return ListView(
            padding: EdgeInsets.symmetric(
              horizontal: space.space5,
              vertical: space.space4,
            ),
            children: [
              Text(
                'Weekly items, archived included.',
                style: text.caption.copyWith(color: colors.muted),
              ),
              SizedBox(height: space.space4),
              _SectionHeader('Kind emoji'),
              const _KindEmojiRows(),
              SizedBox(height: space.space6),
              _SectionHeader('Active'),
              if (active.isEmpty)
                Text(
                  'No weekly items yet.',
                  style: text.body.copyWith(color: colors.muted),
                )
              else
                for (final item in active)
                  _PlanItemRow(item: item, today: today),
              SizedBox(height: space.space6),
              _SectionHeader('Archived'),
              if (archived.isEmpty)
                Text(
                  'Nothing archived.',
                  style: text.body.copyWith(color: colors.muted),
                )
              else
                for (final item in archived)
                  _PlanItemRow(item: item, today: today, archived: true),
              SizedBox(height: space.space6),
              const CalendarSyncSection(),
              SizedBox(height: space.space6),
            ],
          );
        },
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    return Padding(
      padding: EdgeInsets.only(bottom: space.space2, top: space.space2),
      child: Text(title, style: text.caption.copyWith(color: colors.muted)),
    );
  }
}

/// One weekly item: kind dot, name, schedule line, and its actions.
class _PlanItemRow extends ConsumerWidget {
  const _PlanItemRow({
    required this.item,
    required this.today,
    this.archived = false,
  });

  final PlanItem item;
  final String today;
  final bool archived;

  Future<void> _archive(BuildContext context, WidgetRef ref) async {
    final repo = ref.read(planRepositoryProvider);
    await repo.archiveItem(item.id);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    showOrbitSnackBar(
      context,
      '${item.name} archived',
      actionLabel: 'Undo',
      onAction: () => repo.unarchiveItem(item.id),
    );
  }

  Future<void> _restore(BuildContext context, WidgetRef ref) async {
    final repo = ref.read(planRepositoryProvider);
    await repo.unarchiveItem(item.id);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    showOrbitSnackBar(
      context,
      '${item.name} restored',
      actionLabel: 'Undo',
      onAction: () => repo.archiveItem(item.id),
    );
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final repo = ref.read(planRepositoryProvider);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final colors = dialogContext.orbitColors;
        final text = dialogContext.orbitText;
        return AlertDialog(
          backgroundColor: colors.surface,
          title: Text(
            'Delete ${item.name}?',
            style: text.rowTitle.copyWith(color: colors.ink),
          ),
          content: Text(
            "This can't be undone.",
            style: text.body.copyWith(color: colors.muted),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('confirm-delete-plan-item'),
              style: FilledButton.styleFrom(backgroundColor: colors.alert),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );
    if (confirmed != true) return;
    await repo.deleteItem(item.id);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Padding(
      padding: EdgeInsets.only(bottom: space.space2),
      child: Material(
        key: Key('plan-manage-row-${item.id}'),
        color: colors.surface,
        borderRadius: BorderRadius.circular(radius.radiusMd),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            space.space4,
            space.space2,
            space.space2,
            space.space2,
          ),
          child: Row(
            children: [
              Container(
                width: space.space2,
                height: space.space2,
                decoration: BoxDecoration(
                  color: archived ? colors.muted : colors.train,
                  shape: BoxShape.circle,
                ),
              ),
              SizedBox(width: space.space3),
              Expanded(
                child: InkWell(
                  onTap: archived ? null : () => openPlanSheet(
                    context,
                    day: today,
                    item: item,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        item.name,
                        style: text.rowTitle.copyWith(
                          color: archived ? colors.muted : colors.ink,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      SizedBox(height: space.space1 / 2),
                      Text(
                        _scheduleLine(item, today),
                        style: text.caption.copyWith(color: colors.muted),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ),
              if (archived) ...[
                TextButton(
                  key: Key('restore-plan-item-${item.id}'),
                  onPressed: () => _restore(context, ref),
                  child: const Text('Restore'),
                ),
                IconButton(
                  key: Key('delete-plan-item-${item.id}'),
                  icon: Icon(
                    LucideIcons.trash2,
                    size: 18,
                    color: colors.alert,
                  ),
                  tooltip: 'Delete',
                  onPressed: () => _delete(context, ref),
                ),
              ] else
                IconButton(
                  key: Key('archive-plan-item-${item.id}'),
                  icon: Icon(
                    LucideIcons.archive,
                    size: 18,
                    color: colors.muted,
                  ),
                  tooltip: 'Archive',
                  onPressed: () => _archive(context, ref),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// "Mon, Wed · 09:00 – 10:30" plus "Until 12 Mar" when a semester
  /// window is set.
  static String _scheduleLine(PlanItem item, String today) {
    final days = [
      for (var weekday = 1; weekday <= 7; weekday++)
        if (item.weekdayMask & (1 << (weekday - 1)) != 0)
          planWeekdayShort[weekday - 1],
    ];
    final schedule = days.length == 7 ? 'Every day' : days.join(', ');
    final time = planTimeRange(item.startMinute, item.endMinute);
    final until = item.validUntil;
    final window = until == null
        ? ''
        : ' · Until ${planShortDate(until, today)}';
    return '$schedule · $time$window';
  }
}

/// One "Kind emoji" row per Plan kind: the current emoji (or a muted dot),
/// the kind label, and a tap target that opens the shared emoji picker with
/// a "None" option. Stored in `app_settings` under `plan.kindEmoji.<kind>`.
class _KindEmojiRows extends ConsumerWidget {
  const _KindEmojiRows();

  static const Map<String, PlanKind> _kinds = {
    'class': PlanKind.classSession,
    'training': PlanKind.training,
    'exam': PlanKind.exam,
    'other': PlanKind.other,
  };

  Future<void> _pick(
    BuildContext context,
    WidgetRef ref,
    String kind,
    PlanKind planKind,
    String? current,
  ) async {
    final repo = ref.read(settingsRepositoryProvider);
    final key = planKindEmojiKey(kind);
    await showOrbitSheet<void>(
      context,
      builder: (sheetContext) {
        final colors = sheetContext.orbitColors;
        final text = sheetContext.orbitText;
        final space = sheetContext.orbitSpace;
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            space.space5,
            space.space4,
            space.space5,
            space.space5,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Emoji for ${planKindLabel(planKind)}',
                style: text.cardTitle.copyWith(color: colors.ink),
              ),
              SizedBox(height: space.space3),
              EmojiIconPicker(
                selected: current,
                allowNone: true,
                onNone: () => Navigator.of(sheetContext).pop(),
                onSelected: (value) {
                  repo.set(key, value);
                  Navigator.of(sheetContext).pop();
                },
                iconBuilder: (context, selected) => const SizedBox.shrink(),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final emoji = ref.watch(planKindEmojiProvider).value ?? const {};
    final repo = ref.read(settingsRepositoryProvider);

    return Column(
      children: [
        for (final entry in _kinds.entries)
          Padding(
            padding: EdgeInsets.only(bottom: space.space2),
            child: Material(
              color: colors.surface,
              borderRadius: BorderRadius.circular(radius.radiusMd),
              child: InkWell(
                key: Key('kind-emoji-${entry.key}'),
                borderRadius: BorderRadius.circular(radius.radiusMd),
                onTap: () => _pick(
                  context,
                  ref,
                  entry.key,
                  entry.value,
                  emoji[entry.key],
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: space.space4,
                    vertical: space.space3,
                  ),
                  child: Row(
                    children: [
                      OrbitGlyph(
                        icon: emoji[entry.key],
                        fallback: LucideIcons.square,
                        size: 20,
                        color: colors.ink,
                      ),
                      SizedBox(width: space.space3),
                      Expanded(
                        child: Text(
                          planKindLabel(entry.value),
                          style: text.body.copyWith(color: colors.ink),
                        ),
                      ),
                      if (emoji[entry.key] != null)
                        TextButton(
                          key: Key('kind-emoji-clear-${entry.key}'),
                          onPressed: () =>
                              repo.remove(planKindEmojiKey(entry.key)),
                          child: const Text('None'),
                        )
                      else
                        Text(
                          'Pick',
                          style: text.label.copyWith(color: colors.muted),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
