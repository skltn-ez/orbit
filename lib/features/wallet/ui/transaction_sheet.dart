import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/db/app_database.dart';
import '../../../core/money/paisa.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/kathmandu_day.dart';
import '../../../core/theme/orbit_colors.dart';
import '../../../core/theme/orbit_radius.dart';
import '../../../core/theme/orbit_text.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/orbit_sheet.dart';
import '../../../core/widgets/segmented_selector.dart';
import '../data/wallet_repository.dart';
import '../providers/wallet_providers.dart';
import 'wallet_format.dart';

/// Bottom sheet for adding or editing one transaction.
///
/// [day] is the default 'YYYY-MM-DD' (today when adding). [existing]
/// non-null switches to edit mode (prefills, shows Delete).
class TransactionSheet extends ConsumerStatefulWidget {
  const TransactionSheet({required this.day, this.existing, super.key});

  final String day;
  final Transaction? existing;

  static Future<void> show(
    BuildContext context, {
    required String day,
    Transaction? existing,
  }) {
    return showOrbitSheet<void>(
      context,
      builder: (_) => TransactionSheet(day: day, existing: existing),
    );
  }

  @override
  ConsumerState<TransactionSheet> createState() => _TransactionSheetState();
}

class _TransactionSheetState extends ConsumerState<TransactionSheet> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  String _kind = 'expense';
  int? _categoryId;
  late String _day;
  String? _error;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _day = e?.day ?? widget.day;
    if (e != null) {
      _kind = e.kind;
      _categoryId = e.categoryId;
      // amountPaisa -> rupee text for the field.
      final rupees = e.amountPaisa ~/ 100;
      final frac = e.amountPaisa % 100;
      _amount.text = frac == 0
          ? rupees.toString()
          : '$rupees.${frac.toString().padLeft(2, '0')}';
      _note.text = e.note ?? '';
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  List<MoneyCategory> _categoriesFor(
    String kind,
    List<MoneyCategory> all,
  ) => [for (final c in all) if (c.kind == kind) c];

  void _setKind(String kind) {
    setState(() {
      _kind = kind;
      // The old category may belong to the other kind — reset if so.
      final all = ref.read(walletCategoriesProvider).value ?? const [];
      final valid = _categoriesFor(kind, all).any((c) => c.id == _categoryId);
      if (!valid) _categoryId = null;
      _error = null;
    });
  }

  Future<void> _save() async {
    final paisa = parsePaisa(_amount.text);
    if (paisa == null) {
      setState(
        () => _error =
            'Enter an amount above Rs 0 (max 2 decimals, up to Rs 1 crore).',
      );
      return;
    }
    if (_categoryId == null) {
      setState(() => _error = 'Pick a category.');
      return;
    }
    final note = _note.text.trim();
    final repo = ref.read(walletRepositoryProvider);
    final existing = widget.existing;
    if (existing != null) {
      await repo.updateTransaction(
        existing.id,
        day: _day,
        amountPaisa: paisa,
        kind: _kind,
        categoryId: _categoryId,
        note: Value(note.isEmpty ? null : note),
      );
    } else {
      await repo.addTransaction(
        day: _day,
        amountPaisa: paisa,
        kind: _kind,
        categoryId: _categoryId!,
        note: note.isEmpty ? null : note,
      );
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final existing = widget.existing;
    if (existing == null) return;
    // Grab the messenger before popping — the sheet's context dies with it.
    final messenger = ScaffoldMessenger.of(context);
    final repo = ref.read(walletRepositoryProvider);
    await repo.deleteTransaction(existing.id);
    if (mounted) Navigator.of(context).pop();
    messenger.showSnackBar(
      SnackBar(
        content: const Text('Transaction deleted'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => repo.addTransaction(
            day: existing.day,
            amountPaisa: existing.amountPaisa,
            kind: existing.kind,
            categoryId: existing.categoryId,
            note: existing.note,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final today = KathmanduDay.dayKey(ref.watch(clockProvider)());
    final allCategories =
        ref.watch(walletCategoriesProvider).value ?? const <MoneyCategory>[];
    final categories = _categoriesFor(_kind, allCategories);

    return Padding(
      padding: EdgeInsets.only(
        left: space.space5,
        right: space.space5,
        top: space.space4,
        bottom: MediaQuery.of(context).viewInsets.bottom + space.space5,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _isEdit ? 'Edit transaction' : 'Add transaction',
              style: text.rowTitle.copyWith(color: colors.ink),
            ),
            SizedBox(height: space.space4),

            // Expense / Income toggle.
            SegmentedSelector(
              segments: const [
                OrbitSegment(label: 'Expense', icon: LucideIcons.arrowUpRight),
                OrbitSegment(label: 'Income', icon: LucideIcons.arrowDownLeft),
              ],
              selectedIndex: _kind == 'expense' ? 0 : 1,
              accentColor: colors.money,
              onSelected: (i) => _setKind(i == 0 ? 'expense' : 'income'),
            ),
            SizedBox(height: space.space4),

            _field(
              key: const Key('txn-amount'),
              controller: _amount,
              hint: 'Amount (Rs)',
              colors: colors,
              text: text,
              radius: radius,
              number: true,
            ),
            SizedBox(height: space.space1),
            Text(
              formatPaisaPreview(_amount.text),
              style: text.caption.copyWith(color: colors.muted),
            ),
            SizedBox(height: space.space3),

            // Category chips.
            Wrap(
              spacing: space.space2,
              runSpacing: space.space2,
              children: [
                for (final c in categories)
                  ChoiceChip(
                    label: Text(
                      c.name,
                      style: text.caption.copyWith(
                        color: _categoryId == c.id
                            ? colors.onBlock
                            : colors.ink,
                      ),
                    ),
                    selected: _categoryId == c.id,
                    selectedColor: colors.money,
                    backgroundColor: colors.ground,
                    side: BorderSide(color: colors.hairline),
                    onSelected: (_) => setState(() {
                      _categoryId = c.id;
                      _error = null;
                    }),
                  ),
              ],
            ),
            SizedBox(height: space.space3),

            _field(
              key: const Key('txn-note'),
              controller: _note,
              hint: 'Note (optional)',
              colors: colors,
              text: text,
              radius: radius,
              maxLength: 60,
            ),
            SizedBox(height: space.space3),

            // Date stepper — past allowed, never future.
            Row(
              children: [
                IconButton(
                  key: const Key('txn-day-prev'),
                  icon: Icon(LucideIcons.chevronLeft, color: colors.ink),
                  onPressed: () =>
                      setState(() => _day = walletAddDays(_day, -1)),
                ),
                Expanded(
                  child: Center(
                    child: Column(
                      children: [
                        Text(
                          walletDayLabel(_day, today),
                          style: text.rowTitle.copyWith(color: colors.ink),
                        ),
                        if (_day != today)
                          TextButton(
                            key: const Key('txn-day-today'),
                            onPressed: () => setState(() => _day = today),
                            child: const Text('Today'),
                          ),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  key: const Key('txn-day-next'),
                  icon: Icon(
                    LucideIcons.chevronRight,
                    color: _day == today ? colors.hairline : colors.ink,
                  ),
                  onPressed: _day == today
                      ? null
                      : () => setState(() => _day = walletAddDays(_day, 1)),
                ),
              ],
            ),
            if (_error != null) ...[
              SizedBox(height: space.space2),
              Text(_error!, style: text.caption.copyWith(color: colors.alert)),
            ],
            SizedBox(height: space.space4),

            Row(
              children: [
                if (_isEdit) ...[
                  _SheetButton(
                    label: 'Delete',
                    color: colors.alert,
                    onPressed: _delete,
                  ),
                  SizedBox(width: space.space3),
                ],
                Expanded(
                  child: _SheetButton(
                    label: 'Save',
                    color: colors.money,
                    onPressed: _save,
                  ),
                ),
              ],
            ),
            SizedBox(height: space.space2),
            Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(
                  'Cancel',
                  style: text.body.copyWith(color: colors.muted),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _field({
    Key? key,
    required TextEditingController controller,
    required String hint,
    required OrbitColors colors,
    required OrbitText text,
    required OrbitRadius radius,
    bool number = false,
    int? maxLength,
  }) {
    return TextField(
      key: key,
      controller: controller,
      keyboardType: number
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      inputFormatters: [
        if (number) FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
        if (maxLength != null) LengthLimitingTextInputFormatter(maxLength),
      ],
      style: text.body.copyWith(color: colors.ink),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: text.body.copyWith(color: colors.muted),
        counterText: '',
        filled: true,
        fillColor: colors.ground,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius.radiusMd),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }
}

/// Live preview under the amount field: "Rs 1,250.50" or a hint.
String formatPaisaPreview(String text) {
  final paisa = parsePaisa(text);
  if (paisa == null) return '';
  return formatPaisa(paisa);
}

class _SheetButton extends StatelessWidget {
  const _SheetButton({
    required this.label,
    required this.color,
    required this.onPressed,
  });

  final String label;
  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Material(
      color: color,
      borderRadius: BorderRadius.circular(radius.radiusMd),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(radius.radiusMd),
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: space.space3),
          child: Center(
            child: Text(
              label,
              style: text.label.copyWith(color: colors.onBlock),
            ),
          ),
        ),
      ),
    );
  }
}
