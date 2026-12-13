import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/db/app_database.dart';
import '../../../core/haptics.dart';
import '../../../core/money/paisa.dart';
import '../../../core/theme/orbit_sizes.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/kathmandu_day.dart';
import '../../../core/widgets/animated_progress_bar.dart';
import '../../../core/widgets/emoji_icon_picker.dart';
import '../../../core/widgets/orbit_glyph.dart';
import '../../../core/widgets/orbit_sheet.dart';
import '../data/wallet_repository.dart';
import '../providers/wallet_providers.dart';
import 'wallet_icons.dart';

/// Categories & budgets manager — pushed route from the Wallet overflow.
///
/// Categories tab: expense/income grouped cards, tap a row to edit; add via
/// the dashed last row; archived categories collapse into one row.
/// Budgets tab: month nav + copy-last-month, overall usage, per-category
/// budgets. No schema change — the same providers and repository calls.
class WalletManageScreen extends ConsumerStatefulWidget {
  const WalletManageScreen({super.key});

  @override
  ConsumerState<WalletManageScreen> createState() => _WalletManageScreenState();
}

class _WalletManageScreenState extends ConsumerState<WalletManageScreen> {
  int _tab = 0;

  /// Viewed budget month 'YYYY-MM'; null = current month.
  String? _month;
  String? _copiedFrom;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final catsAsync = ref.watch(allWalletCategoriesProvider);
    final currentMonth = ref.watch(currentMonthProvider);
    final month = _month ?? currentMonth;

    return Scaffold(
      backgroundColor: colors.ground,
      appBar: AppBar(
        backgroundColor: colors.ground,
        foregroundColor: colors.ink,
        leading: BackButton(color: colors.ink),
        titleSpacing: 0,
        title: Text(
          _tab == 0 ? 'Categories' : 'Budgets',
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.clip,
          style: text.pageTitle.copyWith(color: colors.ink),
        ),
      ),
      body: catsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (cats) {
          final active = [
            for (final c in cats)
              if (c.archivedAt == null) c,
          ];
          final archived = [
            for (final c in cats)
              if (c.archivedAt != null) c,
          ];
          final expense = [
            for (final c in active)
              if (c.kind == 'expense') c,
          ];
          final income = [
            for (final c in active)
              if (c.kind == 'income') c,
          ];
          return ListView(
            padding: EdgeInsets.symmetric(
              horizontal: space.space5,
              vertical: space.space3,
            ),
            children: [
              _ManageTabs(
                selected: _tab,
                onSelected: (i) => setState(() => _tab = i),
              ),
              SizedBox(height: space.space4),
              if (_tab == 0)
                _CategoriesTab(
                  expense: expense,
                  income: income,
                  archived: archived,
                )
              else
                _BudgetsTab(
                  month: month,
                  currentMonth: currentMonth,
                  expenseCategories: expense,
                  copiedFrom: _copiedFrom,
                  onPrev: () => setState(() {
                    _month = addMonths(month, -1);
                    _copiedFrom = null;
                  }),
                  onNext: () => setState(() {
                    _month = addMonths(month, 1);
                    _copiedFrom = null;
                  }),
                  onCopy: (fromLabel) =>
                      setState(() => _copiedFrom = fromLabel),
                ),
              SizedBox(height: space.space6),
            ],
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Tabs (40 high, surface2 track, accent selected pill)
// ---------------------------------------------------------------------------

class _ManageTabs extends StatelessWidget {
  const _ManageTabs({required this.selected, required this.onSelected});

  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final radius = context.orbitRadius;
    const labels = ['Categories', 'Budgets'];

    return Container(
      height: OrbitSizes.manageTabHeight,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.surface2,
        borderRadius: BorderRadius.circular(radius.segTrack),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: GestureDetector(
                key: Key('manage-tab-$i'),
                behavior: HitTestBehavior.opaque,
                onTap: () => onSelected(i),
                child: Container(
                  decoration: BoxDecoration(
                    color: i == selected ? colors.accent : Colors.transparent,
                    borderRadius: BorderRadius.circular(radius.segment),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    labels[i],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.label.copyWith(
                      color: i == selected ? colors.onAccent : colors.muted,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Categories tab
// ---------------------------------------------------------------------------

class _CategoriesTab extends ConsumerStatefulWidget {
  const _CategoriesTab({
    required this.expense,
    required this.income,
    required this.archived,
  });

  final List<MoneyCategory> expense;
  final List<MoneyCategory> income;
  final List<MoneyCategory> archived;

  @override
  ConsumerState<_CategoriesTab> createState() => _CategoriesTabState();
}

class _CategoriesTabState extends ConsumerState<_CategoriesTab> {
  bool _showArchived = false;

  @override
  Widget build(BuildContext context) {
    final space = context.orbitSpace;
    final usage = ref.watch(walletCategoryUsageProvider).value;
    final archived = widget.archived;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionLabel('EXPENSE'),
        _GroupedCard(
          children: [
            for (final c in widget.expense)
              _CategoryRow(
                category: c,
                entriesThisMonth: usage?.entriesThisMonth(c.id) ?? 0,
              ),
            _DashedAddTile(kind: 'expense'),
          ],
        ),
        SizedBox(height: space.space5),
        const _SectionLabel('INCOME'),
        _GroupedCard(
          children: [
            for (final c in widget.income)
              _CategoryRow(
                category: c,
                entriesThisMonth: usage?.entriesThisMonth(c.id) ?? 0,
              ),
            _DashedAddTile(kind: 'income'),
          ],
        ),
        if (archived.isNotEmpty) ...[
          SizedBox(height: space.space4),
          _GroupedCard(
            children: [
              _ArchivedToggleRow(
                count: archived.length,
                expanded: _showArchived,
                onTap: () => setState(() => _showArchived = !_showArchived),
              ),
              if (_showArchived)
                for (final c in archived) _ArchivedRow(category: c),
            ],
          ),
        ],
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    return Padding(
      padding: EdgeInsets.only(
        left: space.space1,
        bottom: space.space2,
        top: space.space1,
      ),
      child: Text(
        label,
        style: text.small.copyWith(color: colors.text3, letterSpacing: 0.8),
      ),
    );
  }
}

/// One surface card whose rows are separated by 1px `line` dividers.
class _GroupedCard extends StatelessWidget {
  const _GroupedCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final radius = context.orbitRadius;
    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(radius.card),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Divider(height: 1, thickness: 1, color: colors.line),
            children[i],
          ],
        ],
      ),
    );
  }
}

String categoryUsageLabel(int entries) {
  if (entries == 0) return 'Not used this month';
  if (entries == 1) return '1 entry this month';
  return '$entries entries this month';
}

class _CategoryRow extends ConsumerWidget {
  const _CategoryRow({required this.category, required this.entriesThisMonth});

  final MoneyCategory category;
  final int entriesThisMonth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;

    return InkWell(
      key: Key('cat-row-${category.id}'),
      onTap: () => _editCategorySheet(context, ref, category),
      child: SizedBox(
        height: OrbitSizes.manageRowHeight,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: space.space4),
          child: Row(
            children: [
              _IconTile(icon: category.icon, tint: colors.ink),
              SizedBox(width: space.space3),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      category.name,
                      key: Key('cat-name-${category.id}'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.rowTitle.copyWith(color: colors.ink),
                    ),
                    Text(
                      categoryUsageLabel(entriesThisMonth),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.caption.copyWith(color: colors.text3),
                    ),
                  ],
                ),
              ),
              SizedBox(width: space.space2),
              Icon(
                LucideIcons.chevronRight,
                size: OrbitSizes.iconMedium,
                color: colors.text3,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _IconTile extends StatelessWidget {
  const _IconTile({
    required this.icon,
    required this.tint,
    this.background,
    this.size = OrbitSizes.manageTile,
    this.glyphSize = OrbitSizes.iconMedium,
    this.radiusValue = OrbitSizes.manageTileRadius,
  });

  final String? icon;
  final Color tint;
  final Color? background;
  final double size;
  final double glyphSize;
  final double radiusValue;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: background ?? colors.surface2,
        borderRadius: BorderRadius.circular(radiusValue),
      ),
      child: OrbitGlyph(
        icon: icon,
        fallback: LucideIcons.tag,
        size: glyphSize,
        color: tint,
      ),
    );
  }
}

class _ArchivedToggleRow extends StatelessWidget {
  const _ArchivedToggleRow({
    required this.count,
    required this.expanded,
    required this.onTap,
  });

  final int count;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    return InkWell(
      key: const Key('archived-toggle'),
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: space.space4,
          vertical: space.space3,
        ),
        child: Row(
          children: [
            Icon(LucideIcons.archive, size: 16, color: colors.text3),
            SizedBox(width: space.space2),
            Expanded(
              child: Text(
                'Archived ($count)',
                style: text.body.copyWith(color: colors.text2),
              ),
            ),
            Icon(
              expanded ? LucideIcons.chevronUp : LucideIcons.chevronDown,
              size: 16,
              color: colors.text3,
            ),
          ],
        ),
      ),
    );
  }
}

class _ArchivedRow extends ConsumerWidget {
  const _ArchivedRow({required this.category});

  final MoneyCategory category;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;

    return InkWell(
      key: Key('archived-row-${category.id}'),
      onTap: () => _editCategorySheet(context, ref, category),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: space.space4,
          vertical: space.space2,
        ),
        child: Row(
          children: [
            _IconTile(
              icon: category.icon,
              tint: colors.muted,
              size: OrbitSizes.manageTile,
              glyphSize: OrbitSizes.iconSmall,
            ),
            SizedBox(width: space.space3),
            Expanded(
              child: Text(
                category.name,
                key: Key('cat-name-${category.id}'),
                style: text.body.copyWith(color: colors.muted),
              ),
            ),
            TextButton(
              key: Key('unarchive-${category.id}'),
              onPressed: () => ref
                  .read(walletRepositoryProvider)
                  .unarchiveCategory(category.id),
              child: Text(
                'Unarchive',
                style: text.label.copyWith(color: colors.ink),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The dashed last row of each category card.
class _DashedAddTile extends StatelessWidget {
  const _DashedAddTile({required this.kind});

  final String kind;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Padding(
      padding: EdgeInsets.all(space.space2),
      child: InkWell(
        key: Key('add-category-$kind'),
        borderRadius: BorderRadius.circular(radius.chip),
        onTap: () => _addCategorySheet(context, kind),
        child: CustomPaint(
          painter: _DashedBorderPainter(
            color: colors.line,
            radius: radius.chip,
          ),
          child: SizedBox(
            height: OrbitSizes.controlSmall,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: space.space2),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(LucideIcons.plus, size: 16, color: colors.money),
                  SizedBox(width: space.space2),
                  Flexible(
                    child: Text(
                      kind == 'expense'
                          ? 'Add expense category'
                          : 'Add income category',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.body.copyWith(color: colors.ink),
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

class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    final path = Path()..addRRect(rect);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = OrbitSizes.hairline;
    const dash = 4.0;
    const gap = 4.0;
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        canvas.drawPath(metric.extractPath(distance, distance + dash), paint);
        distance += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBorderPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}

// ---------------------------------------------------------------------------
// Category edit / add sheet
// ---------------------------------------------------------------------------

/// Caps a sheet's height below the status bar (the default 9/16 cap would
/// hide Save behind the 7-column grid). The content scrolls inside it.
Widget _tallSheet(BuildContext sheetContext, Widget child) {
  final media = MediaQuery.of(sheetContext);
  final view = View.of(sheetContext);
  final statusBar = view.viewPadding.top / view.devicePixelRatio;
  return ConstrainedBox(
    constraints: BoxConstraints(maxHeight: media.size.height - statusBar),
    child: child,
  );
}

Future<void> _editCategorySheet(
  BuildContext context,
  WidgetRef ref,
  MoneyCategory category,
) {
  final usage = ref.read(walletCategoryUsageProvider).value;
  return showOrbitSheet<void>(
    context,
    builder: (sheetContext) => _tallSheet(
      sheetContext,
      _CategorySheet(
        category: category,
        entriesThisMonth: usage?.entriesThisMonth(category.id) ?? 0,
        inUse: usage?.isInUse(category.id) ?? false,
      ),
    ),
  );
}

Future<void> _addCategorySheet(BuildContext context, String kind) {
  return showOrbitSheet<void>(
    context,
    builder: (sheetContext) =>
        _tallSheet(sheetContext, _CategorySheet(kind: kind)),
  );
}

class _CategorySheet extends ConsumerStatefulWidget {
  const _CategorySheet({
    this.category,
    this.kind = 'expense',
    this.entriesThisMonth = 0,
    this.inUse = false,
  });

  final MoneyCategory? category;
  final String kind;
  final int entriesThisMonth;
  final bool inUse;

  @override
  ConsumerState<_CategorySheet> createState() => _CategorySheetState();
}

class _CategorySheetState extends ConsumerState<_CategorySheet> {
  late final TextEditingController _name;
  late String _icon;
  String? _error;

  bool get _editing => widget.category != null;
  bool get _archived => widget.category?.archivedAt != null;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.category?.name ?? '');
    _icon = widget.category?.icon ?? 'tag';
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Enter a name');
      return;
    }
    final repo = ref.read(walletRepositoryProvider);
    if (_editing) {
      await repo.updateCategory(widget.category!.id, name: name, icon: _icon);
    } else {
      await repo.addCategory(name: name, icon: _icon, kind: widget.kind);
    }
    unawaited(orbitHaptic(ref, HapticFeedback.selectionClick));
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _archive() async {
    await ref
        .read(walletRepositoryProvider)
        .archiveCategory(widget.category!.id);
    unawaited(orbitHaptic(ref, HapticFeedback.mediumImpact));
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _unarchive() async {
    await ref
        .read(walletRepositoryProvider)
        .unarchiveCategory(widget.category!.id);
    unawaited(orbitHaptic(ref, HapticFeedback.selectionClick));
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final repo = ref.read(walletRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await repo.deleteCategory(widget.category!.id);
      unawaited(orbitHaptic(ref, HapticFeedback.mediumImpact));
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      // FK restrict — transactions or per-category budgets still point here.
      messenger.showSnackBar(
        SnackBar(
          content: const Text('In use — archive it instead.'),
          action: SnackBarAction(
            label: 'Archive',
            onPressed: () => repo.archiveCategory(widget.category!.id),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              space.space5,
              space.space4,
              space.space5,
              space.space3,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _editing
                      ? 'Edit category'
                      : widget.kind == 'expense'
                      ? 'New expense category'
                      : 'New income category',
                  style: text.sheetTitle.copyWith(color: colors.ink),
                ),
                SizedBox(height: space.space4),
                Row(
                  children: [
                    _IconTile(
                      icon: _icon,
                      tint: colors.onAccent,
                      background: colors.accent,
                      size: OrbitSizes.controlCompact,
                      glyphSize: OrbitSizes.iconLarge,
                      radiusValue: radius.chip,
                    ),
                    SizedBox(width: space.space3),
                    Expanded(
                      child: TextField(
                        key: const Key('cat-name'),
                        controller: _name,
                        maxLength: 30,
                        autofocus: !_editing,
                        style: text.body.copyWith(color: colors.ink),
                        decoration: InputDecoration(
                          hintText: 'Name',
                          hintStyle: text.body.copyWith(color: colors.text3),
                          errorText: _error,
                          counterText: '',
                          filled: true,
                          fillColor: colors.surface2,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(radius.chip),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: space.space3),
                EmojiIconPicker(
                  selected: _icon,
                  onSelected: (value) => setState(() => _icon = value),
                  iconBuilder: (context, selected) => _IconGrid(
                    selected: selected,
                    onSelected: (value) => setState(() => _icon = value),
                  ),
                ),
                SizedBox(height: space.space3),
                Text(
                  categoryUsageLabel(widget.entriesThisMonth),
                  style: text.caption.copyWith(color: colors.text3),
                ),
                if (_editing && widget.inUse) ...[
                  SizedBox(height: space.space1),
                  Text(
                    'In use, so it can only be archived. Past entries keep it.',
                    style: text.caption.copyWith(color: colors.text3),
                  ),
                ],
                SizedBox(height: space.space2),
              ],
            ),
          ),
        ),
        Container(
          padding: EdgeInsets.fromLTRB(
            space.space5,
            space.space2,
            space.space5,
            space.space4 + bottomInset,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: OrbitSizes.controlTall,
                child: FilledButton(
                  key: const Key('cat-save'),
                  onPressed: _save,
                  style: FilledButton.styleFrom(
                    backgroundColor: colors.accent,
                    foregroundColor: colors.onAccent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(radius.chip),
                    ),
                  ),
                  child: Text(
                    _editing ? 'Save' : 'Add',
                    style: text.bodyStrong,
                  ),
                ),
              ),
              if (_editing) ...[
                SizedBox(height: space.space2),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: OrbitSizes.controlHeight,
                        child: TextButton(
                          key: const Key('cat-archive'),
                          onPressed: _archived ? _unarchive : _archive,
                          style: TextButton.styleFrom(
                            foregroundColor: colors.ink,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(radius.chip),
                            ),
                          ),
                          child: Text(_archived ? 'Unarchive' : 'Archive'),
                        ),
                      ),
                    ),
                    SizedBox(width: space.space2),
                    Expanded(
                      child: SizedBox(
                        height: OrbitSizes.controlHeight,
                        child: TextButton(
                          key: const Key('cat-delete'),
                          onPressed: widget.inUse ? null : _delete,
                          style: TextButton.styleFrom(
                            foregroundColor: colors.alert,
                            disabledForegroundColor: colors.disabled,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(radius.chip),
                            ),
                          ),
                          child: const Text('Delete'),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// 7-column Lucide grid — the existing [walletCategoryIcons] set.
class _IconGrid extends StatelessWidget {
  const _IconGrid({required this.selected, required this.onSelected});

  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return GridView.count(
      crossAxisCount: OrbitSizes.manageIconColumns,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: space.space2,
      crossAxisSpacing: space.space2,
      children: [
        for (final i in walletCategoryIcons)
          InkWell(
            key: Key('wallet-icon-$i'),
            onTap: () => onSelected(i),
            borderRadius: BorderRadius.circular(radius.chip),
            child: Container(
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected == i ? colors.accent : colors.surface2,
                borderRadius: BorderRadius.circular(radius.chip),
              ),
              child: Icon(
                walletIconFor(i),
                size: OrbitSizes.iconSmall,
                color: selected == i ? colors.onAccent : colors.ink,
              ),
            ),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Budgets tab
// ---------------------------------------------------------------------------

class _BudgetsTab extends ConsumerWidget {
  const _BudgetsTab({
    required this.month,
    required this.currentMonth,
    required this.expenseCategories,
    required this.copiedFrom,
    required this.onPrev,
    required this.onNext,
    required this.onCopy,
  });

  final String month;
  final String currentMonth;
  final List<MoneyCategory> expenseCategories;
  final String? copiedFrom;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final ValueChanged<String> onCopy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final monthAsync = ref.watch(walletMonthProvider(month));
    final budgetsAsync = ref.watch(walletBudgetsManageProvider(month));

    final spentByCategory = <int, int>{};
    for (final share in monthAsync.value?.expenseBreakdown ?? const []) {
      spentByCategory[share.categoryId] = share.amountPaisa;
    }

    return budgetsAsync.when(
      loading: () => Padding(
        padding: EdgeInsets.all(space.space4),
        child: const Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Text('$e'),
      data: (budgets) {
        final now = ref.watch(clockProvider)();
        final daysLeft = _daysLeftInMonth(month, now);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                IconButton(
                  key: const Key('budget-month-prev'),
                  icon: Icon(
                    LucideIcons.chevronLeft,
                    size: 20,
                    color: colors.ink,
                  ),
                  onPressed: onPrev,
                ),
                Expanded(
                  child: Text(
                    monthLabel(month),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.cardTitle.copyWith(color: colors.ink),
                  ),
                ),
                IconButton(
                  key: const Key('budget-month-next'),
                  icon: Icon(
                    LucideIcons.chevronRight,
                    size: 20,
                    color: colors.ink,
                  ),
                  onPressed: onNext,
                ),
                SizedBox(width: space.space1),
                _CopyChip(month: month, copiedFrom: copiedFrom, onCopy: onCopy),
              ],
            ),
            SizedBox(height: space.space3),
            _OverallBudgetCard(
              month: month,
              overallPaisa: budgets.overallPaisa,
              spent: monthAsync.value?.totals.expense ?? 0,
              daysLeft: daysLeft,
            ),
            SizedBox(height: space.space4),
            const _SectionLabel('BY CATEGORY'),
            _GroupedCard(
              children: [
                for (final c in expenseCategories)
                  _BudgetCategoryRow(
                    category: c,
                    month: month,
                    limitPaisa: budgets.categoryPaisa[c.id],
                    spentPaisa: spentByCategory[c.id] ?? 0,
                  ),
              ],
            ),
            SizedBox(height: space.space3),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: space.space1),
              child: Text(
                'Category budgets are optional. Everything still counts '
                'toward Overall.',
                style: text.caption.copyWith(color: colors.text3),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Days left after today in [month]; 0 for a past month, the whole month
/// for a future one. [now] is the injected clock instant (Kathmandu day).
int _daysLeftInMonth(String month, DateTime now) {
  final parts = month.split('-');
  final lastDay = DateTime(int.parse(parts[0]), int.parse(parts[1]) + 1, 0).day;
  final todayKey = KathmanduDay.dayKey(now);
  if (!todayKey.startsWith('$month-')) {
    return todayKey.compareTo(month) > 0 ? 0 : lastDay;
  }
  final today = int.parse(todayKey.substring(8, 10));
  return (lastDay - today).clamp(0, lastDay);
}

class _CopyChip extends ConsumerWidget {
  const _CopyChip({
    required this.month,
    required this.copiedFrom,
    required this.onCopy,
  });

  final String month;
  final String? copiedFrom;
  final ValueChanged<String> onCopy;

  Future<void> _copy(BuildContext context, WidgetRef ref) async {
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
    final short = monthLabel(previous).split(' ').first.substring(0, 3);
    unawaited(orbitHaptic(ref, HapticFeedback.selectionClick));
    onCopy(short);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final previousShort = monthLabel(
      addMonths(month, -1),
    ).split(' ').first.substring(0, 3);

    return Material(
      color: colors.surface2,
      borderRadius: BorderRadius.circular(radius.chip),
      child: InkWell(
        key: const Key('copy-last-month'),
        borderRadius: BorderRadius.circular(radius.chip),
        onTap: () => _copy(context, ref),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: space.space3,
            vertical: space.space2,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.copy, size: 14, color: colors.ink),
              SizedBox(width: space.space1),
              Text(
                copiedFrom == null
                    ? 'Copy $previousShort'
                    : 'Copied from $copiedFrom',
                style: text.labelS.copyWith(color: colors.ink),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OverallBudgetCard extends ConsumerWidget {
  const _OverallBudgetCard({
    required this.month,
    required this.overallPaisa,
    required this.spent,
    required this.daysLeft,
  });

  final String month;
  final int? overallPaisa;
  final int spent;
  final int daysLeft;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final limit = overallPaisa;
    final isOver = limit != null && spent > limit;
    final ratio = limit == null || limit <= 0
        ? 0.0
        : (spent / limit).clamp(0.0, 1.0);

    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(radius.card),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const Key('overall-budget-card'),
        onTap: () => _showBudgetSheet(
          context,
          ref,
          title: 'Overall budget',
          month: month,
          categoryId: null,
          initialPaisa: limit,
        ),
        child: Padding(
          padding: EdgeInsets.all(space.space4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Overall budget',
                style: text.label.copyWith(color: colors.text2),
              ),
              SizedBox(height: space.space2),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        formatPaisa(spent),
                        style: text.screenTitle.copyWith(color: colors.ink),
                      ),
                    ),
                  ),
                  SizedBox(width: space.space2),
                  Flexible(
                    child: Padding(
                      padding: EdgeInsets.only(bottom: space.space1),
                      child: Text(
                        limit == null
                            ? 'no budget set'
                            : 'of ${formatPaisa(limit)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.caption.copyWith(color: colors.text3),
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: space.space3),
              if (limit != null) ...[
                AnimatedProgressBar(
                  value: ratio,
                  color: isOver ? colors.alert : colors.ink,
                  trackColor: colors.surface2,
                  borderRadius: radius.chip,
                ),
                if (isOver) ...[
                  SizedBox(height: space.space2),
                  _OverBadge(overPaisa: spent - limit),
                ],
                SizedBox(height: space.space2),
                Text(
                  isOver
                      ? '$daysLeft days left · already over, so new spending '
                            'adds to it'
                      : daysLeft == 1
                      ? '1 day left'
                      : '$daysLeft days left',
                  style: text.caption.copyWith(
                    color: isOver ? colors.alert : colors.text3,
                  ),
                ),
              ] else ...[
                Text(
                  'Set an overall limit for this month.',
                  style: text.caption.copyWith(color: colors.text3),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _OverBadge extends StatelessWidget {
  const _OverBadge({required this.overPaisa});

  final int overPaisa;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: space.space3,
        vertical: space.space1,
      ),
      decoration: BoxDecoration(
        color: colors.alert.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(radius.chip),
      ),
      child: Text(
        '${formatPaisa(overPaisa)} over',
        style: text.labelS.copyWith(color: colors.alert),
      ),
    );
  }
}

class _BudgetCategoryRow extends ConsumerWidget {
  const _BudgetCategoryRow({
    required this.category,
    required this.month,
    required this.limitPaisa,
    required this.spentPaisa,
  });

  final MoneyCategory category;
  final String month;
  final int? limitPaisa;
  final int spentPaisa;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final limit = limitPaisa;
    final isOver = limit != null && spentPaisa > limit;

    return InkWell(
      key: Key('budget-row-${category.id}'),
      onTap: () => _showBudgetSheet(
        context,
        ref,
        title: '${category.name} budget',
        month: month,
        categoryId: category.id,
        initialPaisa: limit,
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: space.space4,
          vertical: space.space3,
        ),
        child: Row(
          children: [
            _IconTile(
              icon: category.icon,
              tint: colors.ink,
              size: OrbitSizes.manageTile,
              glyphSize: OrbitSizes.iconSmall,
            ),
            SizedBox(width: space.space3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    category.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.rowTitle.copyWith(color: colors.ink),
                  ),
                  if (limit != null) ...[
                    SizedBox(height: space.space2),
                    _MiniBar(
                      value: limit <= 0
                          ? 0
                          : (spentPaisa / limit).clamp(0.0, 1.0),
                      color: isOver ? colors.alert : colors.ink,
                      track: colors.surface2,
                      radius: radius.chip,
                    ),
                  ] else if (spentPaisa > 0)
                    Text(
                      '${formatPaisa(spentPaisa)} spent',
                      style: text.caption.copyWith(color: colors.text3),
                    ),
                ],
              ),
            ),
            SizedBox(width: space.space2),
            if (limit != null)
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    '${formatPaisa(spentPaisa)} / ${formatPaisa(limit)}',
                    style: text.caption.copyWith(
                      color: isOver ? colors.alert : colors.text2,
                    ),
                  ),
                ),
              )
            else
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: space.space3,
                  vertical: space.space1,
                ),
                decoration: BoxDecoration(
                  color: colors.surface2,
                  borderRadius: BorderRadius.circular(radius.chip),
                ),
                child: Text(
                  'Set',
                  style: text.labelS.copyWith(color: colors.ink),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 4px progress bar used under budgeted category names.
class _MiniBar extends StatelessWidget {
  const _MiniBar({
    required this.value,
    required this.color,
    required this.track,
    required this.radius,
  });

  final double value;
  final Color color;
  final Color track;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        height: OrbitSizes.manageCategoryBarThickness,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: track),
            Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: value.clamp(0.0, 1.0),
                heightFactor: 1,
                child: ColoredBox(color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Budget sheet
// ---------------------------------------------------------------------------

Future<void> _showBudgetSheet(
  BuildContext context,
  WidgetRef ref, {
  required String title,
  required String month,
  required int? categoryId,
  required int? initialPaisa,
}) {
  return showOrbitSheet<void>(
    context,
    builder: (sheetContext) => _tallSheet(
      sheetContext,
      _BudgetSheet(
        title: title,
        month: month,
        categoryId: categoryId,
        initialPaisa: initialPaisa,
      ),
    ),
  );
}

class _BudgetSheet extends ConsumerStatefulWidget {
  const _BudgetSheet({
    required this.title,
    required this.month,
    required this.categoryId,
    required this.initialPaisa,
  });

  final String title;
  final String month;
  final int? categoryId;
  final int? initialPaisa;

  @override
  ConsumerState<_BudgetSheet> createState() => _BudgetSheetState();
}

class _BudgetSheetState extends ConsumerState<_BudgetSheet> {
  late final TextEditingController _amount;
  String? _error;
  static const _quickChips = [1000, 2000, 5000, 10000];

  @override
  void initState() {
    super.initState();
    final initial = widget.initialPaisa;
    _amount = TextEditingController(
      text: initial == null
          ? ''
          : (initial % 100 == 0
                ? (initial ~/ 100).toString()
                : formatPaisa(
                    initial,
                  ).replaceAll(',', '').replaceAll('Rs ', '')),
    );
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  int? get _parsed => parsePaisa(_amount.text.trim());

  Future<void> _save() async {
    final paisa = _parsed;
    if (paisa == null) {
      setState(() => _error = 'Enter a valid amount');
      return;
    }
    final repo = ref.read(walletRepositoryProvider);
    final categoryId = widget.categoryId;
    if (categoryId == null) {
      await repo.setMonthlyBudget(month: widget.month, amountPaisa: paisa);
    } else {
      await repo.setCategoryBudget(
        month: widget.month,
        categoryId: categoryId,
        amountPaisa: paisa,
      );
    }
    unawaited(orbitHaptic(ref, HapticFeedback.selectionClick));
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _remove() async {
    final repo = ref.read(walletRepositoryProvider);
    final categoryId = widget.categoryId;
    if (categoryId == null) {
      await repo.deleteMonthlyBudget(widget.month);
    } else {
      await repo.deleteCategoryBudget(
        month: widget.month,
        categoryId: categoryId,
      );
    }
    unawaited(orbitHaptic(ref, HapticFeedback.mediumImpact));
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final parsed = _parsed;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        space.space5,
        space.space4,
        space.space5,
        space.space4 + bottomInset,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.title,
            style: text.sheetTitle.copyWith(color: colors.ink),
          ),
          SizedBox(height: space.space4),
          Text(
            parsed == null ? 'No budget' : formatPaisa(parsed),
            key: const Key('budget-preview'),
            maxLines: 1,
            style: text.blockNumber.copyWith(color: colors.ink),
          ),
          SizedBox(height: space.space3),
          TextField(
            key: const Key('budget-amount'),
            controller: _amount,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
            ],
            style: text.body.copyWith(color: colors.ink),
            onChanged: (_) => setState(() => _error = null),
            decoration: InputDecoration(
              hintText: 'Amount (Rs)',
              hintStyle: text.body.copyWith(color: colors.text3),
              errorText: _error,
              filled: true,
              fillColor: colors.surface2,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(radius.chip),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          SizedBox(height: space.space3),
          Wrap(
            spacing: space.space2,
            runSpacing: space.space2,
            children: [
              for (final rupees in _quickChips)
                Material(
                  color: colors.surface2,
                  borderRadius: BorderRadius.circular(radius.chip),
                  child: InkWell(
                    key: Key('budget-quick-$rupees'),
                    borderRadius: BorderRadius.circular(radius.chip),
                    onTap: () => setState(() {
                      _amount.text = '$rupees';
                      _error = null;
                    }),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: space.space3,
                        vertical: space.space2,
                      ),
                      child: Text(
                        formatPaisa(rupees * 100),
                        style: text.labelS.copyWith(color: colors.ink),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          SizedBox(height: space.space4),
          SizedBox(
            height: OrbitSizes.controlTall,
            child: FilledButton(
              key: const Key('budget-save'),
              onPressed: _save,
              style: FilledButton.styleFrom(
                backgroundColor: colors.accent,
                foregroundColor: colors.onAccent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(radius.chip),
                ),
              ),
              child: Text('Save budget', style: text.bodyStrong),
            ),
          ),
          if (widget.initialPaisa != null) ...[
            SizedBox(height: space.space2),
            SizedBox(
              height: OrbitSizes.controlHeight,
              child: TextButton(
                key: const Key('budget-remove'),
                onPressed: _remove,
                style: TextButton.styleFrom(
                  foregroundColor: colors.alert,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(radius.chip),
                  ),
                ),
                child: const Text('Remove budget'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
