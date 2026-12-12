import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/db/app_database.dart';
import '../../../core/money/paisa.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/emoji_icon_picker.dart';
import '../../../core/widgets/orbit_card.dart';
import '../../../core/widgets/orbit_glyph.dart';
import '../data/wallet_repository.dart';
import '../providers/wallet_providers.dart';
import 'wallet_icons.dart';

/// Categories & budgets manager — pushed route from the Wallet overflow.
///
/// Categories: add / rename / re-icon / archive / delete-when-unused.
/// Budgets: overall + per expense category for the CURRENT month, with a
/// "copy last month" shortcut.
class WalletManageScreen extends ConsumerWidget {
  const WalletManageScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final catsAsync = ref.watch(allWalletCategoriesProvider);
    final month = ref.watch(currentMonthProvider);
    final budgetsAsync = ref.watch(walletBudgetsManageProvider(month));

    return Scaffold(
      backgroundColor: colors.ground,
      appBar: AppBar(
        backgroundColor: colors.ground,
        foregroundColor: colors.ink,
        title: Text(
          'Categories & budgets',
          style: text.screenTitle.copyWith(color: colors.ink),
        ),
      ),
      body: catsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (cats) {
          final expense = [
            for (final c in cats)
              if (c.kind == 'expense') c,
          ];
          final income = [
            for (final c in cats)
              if (c.kind == 'income') c,
          ];
          return ListView(
            padding: EdgeInsets.symmetric(
              horizontal: space.space5,
              vertical: space.space4,
            ),
            children: [
              _SectionHeader('Expense categories'),
              for (final c in expense) _CategoryRow(category: c),
              _AddCategoryButton(kind: 'expense'),
              SizedBox(height: space.space5),
              _SectionHeader('Income categories'),
              for (final c in income) _CategoryRow(category: c),
              _AddCategoryButton(kind: 'income'),
              SizedBox(height: space.space5),
              _SectionHeader('Budgets — ${monthLabel(month)}'),
              budgetsAsync.when(
                loading: () => Center(
                  child: Padding(
                    padding: EdgeInsets.all(space.space4),
                    child: const CircularProgressIndicator(),
                  ),
                ),
                error: (e, _) => Text('$e'),
                data: (budgets) => _BudgetsSection(
                  month: month,
                  budgets: budgets,
                  expenseCategories: expense,
                ),
              ),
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

// ---------------------------------------------------------------------------
// Category row: icon, name, archive state, actions
// ---------------------------------------------------------------------------

class _CategoryRow extends ConsumerWidget {
  const _CategoryRow({required this.category});

  final MoneyCategory category;

  Future<void> _tryDelete(BuildContext context, WidgetRef ref) async {
    final repo = ref.read(walletRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await repo.deleteCategory(category.id);
    } catch (_) {
      // FK restrict — blocked by transactions OR by per-category budgets
      // (or both). The message must be accurate for either blocker, so it
      // names both instead of guessing.
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            '"${category.name}" is used by transactions or budgets — '
            'archive it instead?',
          ),
          action: SnackBarAction(
            label: 'Archive',
            onPressed: () => repo.archiveCategory(category.id),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final archived = category.archivedAt != null;

    return Padding(
      padding: EdgeInsets.only(bottom: space.space2),
      child: Material(
        color: colors.surface,
        borderRadius: BorderRadius.circular(radius.radiusMd),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: space.space4,
            vertical: space.space2,
          ),
          child: Row(
            children: [
              OrbitGlyph(
                icon: category.icon,
                fallback: LucideIcons.tag,
                size: 20,
                color: archived ? colors.muted : colors.money,
              ),
              SizedBox(width: space.space3),
              Expanded(
                child: Text(
                  category.name,
                  key: Key('cat-name-${category.id}'),
                  style: text.body.copyWith(
                    color: archived ? colors.muted : colors.ink,
                  ),
                ),
              ),
              if (archived)
                TextButton(
                  onPressed: () => ref
                      .read(walletRepositoryProvider)
                      .unarchiveCategory(category.id),
                  child: const Text('Unarchive'),
                )
              else ...[
                IconButton(
                  icon: Icon(LucideIcons.pencil, size: 18, color: colors.muted),
                  tooltip: 'Rename / icon',
                  onPressed: () => _editCategoryDialog(context, ref, category),
                ),
                IconButton(
                  icon: Icon(
                    LucideIcons.archive,
                    size: 18,
                    color: colors.muted,
                  ),
                  tooltip: 'Archive',
                  onPressed: () => ref
                      .read(walletRepositoryProvider)
                      .archiveCategory(category.id),
                ),
                IconButton(
                  icon: Icon(LucideIcons.trash2, size: 18, color: colors.alert),
                  tooltip: 'Delete',
                  onPressed: () => _tryDelete(context, ref),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The Icons tab of the category picker: the bundled Lucide grid.
class _CategoryIconGrid extends StatelessWidget {
  const _CategoryIconGrid({
    required this.selected,
    required this.dialogRadius,
    required this.onSelected,
  });

  final String selected;
  final double dialogRadius;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final space = context.orbitSpace;
    return Wrap(
      spacing: space.space2,
      runSpacing: space.space2,
      children: [
        for (final i in walletCategoryIcons)
          InkWell(
            key: Key('wallet-icon-$i'),
            onTap: () => onSelected(i),
            borderRadius: BorderRadius.circular(dialogRadius / 2),
            child: Container(
              padding: EdgeInsets.all(space.space2),
              decoration: BoxDecoration(
                color: selected == i ? colors.money : colors.ground,
                borderRadius: BorderRadius.circular(dialogRadius / 2),
              ),
              child: Icon(
                walletIconFor(i),
                size: 18,
                color: selected == i ? colors.onBlock : colors.ink,
              ),
            ),
          ),
      ],
    );
  }
}

Future<void> _editCategoryDialog(
  BuildContext context,
  WidgetRef ref,
  MoneyCategory category,
) {
  final nameController = TextEditingController(text: category.name);
  var icon = category.icon ?? 'tag';
  return showDialog<void>(
    context: context,
    builder: (dialogContext) {
      final colors = dialogContext.orbitColors;
      final text = dialogContext.orbitText;
      final space = dialogContext.orbitSpace;
      final dialogRadius = dialogContext.orbitRadius.radiusSm;
      return StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: colors.surface,
          title: Text(
            'Edit category',
            style: text.rowTitle.copyWith(color: colors.ink),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  key: const Key('cat-name'),
                  controller: nameController,
                  maxLength: 30,
                  style: text.body.copyWith(color: colors.ink),
                  decoration: InputDecoration(
                    hintText: 'Name',
                    counterText: '',
                    filled: true,
                    fillColor: colors.ground,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(dialogRadius),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                SizedBox(height: space.space3),
                EmojiIconPicker(
                  selected: icon,
                  onSelected: (value) => setDialogState(() => icon = value),
                  iconBuilder: (context, selected) => _CategoryIconGrid(
                    selected: selected,
                    dialogRadius: dialogRadius,
                    onSelected: (value) => setDialogState(() => icon = value),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final name = nameController.text.trim();
                if (name.isEmpty) return;
                await ref
                    .read(walletRepositoryProvider)
                    .updateCategory(category.id, name: name, icon: icon);
                if (dialogContext.mounted) {
                  Navigator.of(dialogContext).pop();
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      );
    },
  );
}

class _AddCategoryButton extends ConsumerWidget {
  const _AddCategoryButton({required this.kind});

  final String kind;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    return TextButton.icon(
      key: Key('add-category-$kind'),
      onPressed: () => _addCategoryDialog(context, ref, kind),
      icon: Icon(LucideIcons.plus, size: 18, color: colors.money),
      label: Text(
        'Add ${kind == 'expense' ? 'expense' : 'income'} category',
        style: text.body.copyWith(color: colors.money),
      ),
    );
  }
}

Future<void> _addCategoryDialog(
  BuildContext context,
  WidgetRef ref,
  String kind,
) {
  final nameController = TextEditingController();
  var icon = 'tag';
  return showDialog<void>(
    context: context,
    builder: (dialogContext) {
      final colors = dialogContext.orbitColors;
      final text = dialogContext.orbitText;
      final space = dialogContext.orbitSpace;
      final dialogRadius = dialogContext.orbitRadius.radiusSm;
      return StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: colors.surface,
          title: Text(
            'New ${kind == 'expense' ? 'expense' : 'income'} category',
            style: text.rowTitle.copyWith(color: colors.ink),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  key: const Key('new-cat-name'),
                  controller: nameController,
                  maxLength: 30,
                  autofocus: true,
                  style: text.body.copyWith(color: colors.ink),
                  decoration: InputDecoration(
                    hintText: 'Name',
                    counterText: '',
                    filled: true,
                    fillColor: colors.ground,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(dialogRadius),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                SizedBox(height: space.space3),
                EmojiIconPicker(
                  selected: icon,
                  onSelected: (value) => setDialogState(() => icon = value),
                  iconBuilder: (context, selected) => _CategoryIconGrid(
                    selected: selected,
                    dialogRadius: dialogRadius,
                    onSelected: (value) => setDialogState(() => icon = value),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final name = nameController.text.trim();
                if (name.isEmpty) return;
                await ref
                    .read(walletRepositoryProvider)
                    .addCategory(name: name, kind: kind, icon: icon);
                if (dialogContext.mounted) {
                  Navigator.of(dialogContext).pop();
                }
              },
              child: const Text('Add'),
            ),
          ],
        ),
      );
    },
  );
}

// ---------------------------------------------------------------------------
// Budgets section
// ---------------------------------------------------------------------------

/// Overall + per-category budgets for one month, plus last-month copy.
class _BudgetsSection extends ConsumerWidget {
  const _BudgetsSection({
    required this.month,
    required this.budgets,
    required this.expenseCategories,
  });

  final String month;
  final WalletManageBudgets budgets;
  final List<MoneyCategory> expenseCategories;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final repo = ref.read(walletRepositoryProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        OrbitCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Overall budget',
                      style: text.body.copyWith(color: colors.ink),
                    ),
                  ),
                  Text(
                    budgets.overallPaisa == null
                        ? 'Not set'
                        : formatPaisa(budgets.overallPaisa!),
                    style: text.body.copyWith(color: colors.muted),
                  ),
                  IconButton(
                    key: const Key('edit-overall-budget'),
                    icon: Icon(
                      LucideIcons.pencil,
                      size: 18,
                      color: colors.money,
                    ),
                    onPressed: () => _budgetDialog(
                      context,
                      ref,
                      title: 'Overall monthly budget',
                      initialPaisa: budgets.overallPaisa,
                      onSave: (paisa) => paisa == null
                          ? repo.deleteMonthlyBudget(month)
                          : repo.setMonthlyBudget(
                              month: month,
                              amountPaisa: paisa,
                            ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        SizedBox(height: space.space3),
        for (final c in expenseCategories)
          Padding(
            padding: EdgeInsets.only(bottom: space.space2),
            child: OrbitCard(
              child: Row(
                children: [
                  OrbitGlyph(
                    icon: c.icon,
                    fallback: LucideIcons.tag,
                    size: 20,
                    color: colors.money,
                  ),
                  SizedBox(width: space.space3),
                  Expanded(
                    child: Text(
                      c.name,
                      style: text.body.copyWith(color: colors.ink),
                    ),
                  ),
                  Text(
                    budgets.categoryPaisa[c.id] == null
                        ? '—'
                        : formatPaisa(budgets.categoryPaisa[c.id]!),
                    style: text.body.copyWith(color: colors.muted),
                  ),
                  IconButton(
                    icon: Icon(
                      LucideIcons.pencil,
                      size: 18,
                      color: colors.money,
                    ),
                    onPressed: () => _budgetDialog(
                      context,
                      ref,
                      title: '${c.name} budget',
                      initialPaisa: budgets.categoryPaisa[c.id],
                      onSave: (paisa) => paisa == null
                          ? repo.deleteCategoryBudget(
                              month: month,
                              categoryId: c.id,
                            )
                          : repo.setCategoryBudget(
                              month: month,
                              categoryId: c.id,
                              amountPaisa: paisa,
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        SizedBox(height: space.space2),
        Center(
          child: TextButton.icon(
            key: const Key('copy-last-month'),
            onPressed: () => _copyLastMonth(context, ref),
            icon: Icon(LucideIcons.copy, size: 16, color: colors.money),
            label: Text(
              "Copy last month's budgets",
              style: text.body.copyWith(color: colors.money),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _copyLastMonth(BuildContext context, WidgetRef ref) async {
    final repo = ref.read(walletRepositoryProvider);
    final previous = addMonths(month, -1);
    final prevOverall = await repo.getMonthlyBudget(previous);
    final prevCats = await repo.getCategoryBudgets(previous);
    if (prevOverall != null) {
      await repo.setMonthlyBudget(
        month: month,
        amountPaisa: prevOverall.amountPaisa,
      );
    }
    for (final b in prevCats) {
      await repo.setCategoryBudget(
        month: month,
        categoryId: b.categoryId,
        amountPaisa: b.amountPaisa,
      );
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Copied last month's budgets.")),
      );
    }
  }
}

/// Dialog to set or clear one budget. Empty field = clear the budget.
Future<void> _budgetDialog(
  BuildContext context,
  WidgetRef ref, {
  required String title,
  required int? initialPaisa,
  required Future<void> Function(int? paisa) onSave,
}) {
  final controller = TextEditingController(
    text: initialPaisa == null
        ? ''
        : (initialPaisa % 100 == 0
              ? (initialPaisa ~/ 100).toString()
              : formatPaisa(initialPaisa).replaceAll(',', '')),
  );
  String? error;
  return showDialog<void>(
    context: context,
    builder: (dialogContext) {
      final colors = dialogContext.orbitColors;
      final text = dialogContext.orbitText;
      final space = dialogContext.orbitSpace;
      final dialogRadius = dialogContext.orbitRadius.radiusSm;
      return StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: colors.surface,
          title: Text(title, style: text.rowTitle.copyWith(color: colors.ink)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const Key('budget-amount'),
                controller: controller,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                ],
                autofocus: true,
                style: text.body.copyWith(color: colors.ink),
                decoration: InputDecoration(
                  hintText: 'Amount (Rs) — empty clears',
                  hintStyle: text.body.copyWith(color: colors.muted),
                  errorText: error,
                  filled: true,
                  fillColor: colors.ground,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(dialogRadius),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              SizedBox(height: space.space1),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final raw = controller.text.trim();
                int? paisa;
                if (raw.isNotEmpty) {
                  // Budgets may be zero? No — 0 is meaningless; use
                  // parsePaisa rules but allow clearing via empty.
                  paisa = parsePaisa(raw);
                  if (paisa == null) {
                    setDialogState(
                      () => error = 'Enter a valid amount (max 2 decimals).',
                    );
                    return;
                  }
                }
                await onSave(paisa);
                if (dialogContext.mounted) {
                  Navigator.of(dialogContext).pop();
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      );
    },
  );
}
