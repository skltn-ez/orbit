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
import '../../../core/theme/orbit_sizes.dart';
import '../../../core/theme/orbit_space.dart';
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
/// non-null switches to edit mode (prefills, shows Delete). [kind]
/// presets 'expense' or 'income' when adding (the Wallet speed dial and
/// Today's Expense both pass it); edit mode always uses the row's kind.
class TransactionSheet extends ConsumerStatefulWidget {
  const TransactionSheet({
    required this.day,
    this.existing,
    this.kind,
    super.key,
  });

  final String day;
  final Transaction? existing;
  final String? kind;

  /// Expense / Income header glyph, also used by the add-sheet header.
  static IconData kindIcon(String kind) => kind == 'income'
      ? LucideIcons.arrowDownLeft
      : LucideIcons.arrowUpRight;

  static Future<void> show(
    BuildContext context, {
    required String day,
    Transaction? existing,
    String? kind,
  }) {
    return showOrbitSheet<void>(
      context,
      builder: (_) =>
          TransactionSheet(day: day, existing: existing, kind: kind),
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
    _kind = e?.kind ?? widget.kind ?? 'expense';
    if (e != null) {
      _kind = e.kind;
      _categoryId = e.categoryId;
      // amountPaisa -> rupee text for the field (grouped like typing).
      final rupees = e.amountPaisa ~/ 100;
      final frac = e.amountPaisa % 100;
      _amount.text = groupAmountText(
        frac == 0
            ? rupees.toString()
            : '$rupees.${frac.toString().padLeft(2, '0')}',
      );
      _note.text = e.note ?? '';
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  List<MoneyCategory> _categoriesFor(String kind, List<MoneyCategory> all) => [
    for (final c in all)
      if (c.kind == kind) c,
  ];

  /// "Add expense" / "Add income" while adding; edit keeps its title.
  String get _title => _isEdit
      ? 'Edit transaction'
      : 'Add ${_kind == 'income' ? 'income' : 'expense'}';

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
        top: space.space3,
        bottom: MediaQuery.of(context).viewInsets.bottom + space.space3,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header: title + close.
            Row(
              children: [
                if (!_isEdit) ...[
                  Container(
                    width: OrbitSizes.controlCompact,
                    height: OrbitSizes.controlCompact,
                    decoration: ShapeDecoration(
                      color: colors.surface2,
                      shape: orbitShape(radius.card),
                    ),
                    child: Icon(
                      TransactionSheet.kindIcon(_kind),
                      size: OrbitSizes.iconLarge,
                      color: colors.ink,
                    ),
                  ),
                  SizedBox(width: space.space3),
                ],
                Expanded(
                  child: Text(
                    _title,
                    style: text.sheetTitle.copyWith(color: colors.ink),
                  ),
                ),
                IconButton(
                  key: const Key('txn-close'),
                  tooltip: 'Close',
                  style: IconButton.styleFrom(
                    backgroundColor: colors.surface2,
                    shape: orbitShape(radius.segTrack),
                  ),
                  icon: Icon(LucideIcons.x, color: colors.ink),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            SizedBox(height: space.space3),

            // Expense / Income switch. Adding shows the small "Switch to
            // …" button; edit keeps the segmented control.
            if (_isEdit)
              SegmentedSelector(
                segments: const [
                  OrbitSegment(label: 'Expense'),
                  OrbitSegment(label: 'Income'),
                ],
                selectedIndex: _kind == 'expense' ? 0 : 1,
                accentColor: colors.accent,
                onSelected: (i) => _setKind(i == 0 ? 'expense' : 'income'),
              )
            else
              Align(
                alignment: Alignment.centerLeft,
                child: _SwitchKindButton(
                  label: _kind == 'income'
                      ? 'Switch to expense'
                      : 'Switch to income',
                  onPressed: () => _setKind(
                    _kind == 'income' ? 'expense' : 'income',
                  ),
                ),
              ),
            SizedBox(height: space.space3),

            // Big amount, centred: "Amount" label, "Rs" prefix, number.
            Column(
              children: [
                Text(
                  'Amount',
                  style: text.caption.copyWith(color: colors.text2),
                ),
                SizedBox(height: space.space1),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      'Rs',
                      style: text.sheetTitle.copyWith(color: colors.text2),
                    ),
                    SizedBox(width: space.space2),
                    SizedBox(
                      width: OrbitSizes.amountFieldWidth,
                      child: TextField(
                        key: const Key('txn-amount'),
                        controller: _amount,
                        textAlign: TextAlign.center,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [_AmountFormatter()],
                        style: text.heroNumber.copyWith(color: colors.ink),
                        decoration: InputDecoration(
                          hintText: '0',
                          hintStyle: text.heroNumber.copyWith(
                            color: colors.text2,
                          ),
                          border: InputBorder.none,
                          isDense: true,
                          counterText: '',
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            SizedBox(height: space.space3),

            // Category chips.
            Text('Category', style: text.caption.copyWith(color: colors.text2)),
            SizedBox(height: space.space2),
            Wrap(
              spacing: space.space2,
              runSpacing: space.space2,
              children: [
                for (final c in categories)
                  ChoiceChip(
                    label: Text(
                      c.name,
                      style: text.label.copyWith(
                        color: _categoryId == c.id
                            ? colors.onAccent
                            : colors.text2,
                      ),
                    ),
                    selected: _categoryId == c.id,
                    showCheckmark: false,
                    selectedColor: colors.accent,
                    backgroundColor: Colors.transparent,
                    shape: orbitShape(
                      radius.chip,
                      side: BorderSide(
                        color: _categoryId == c.id
                            ? colors.accent
                            : colors.line,
                      ),
                    ),
                    onSelected: (_) => setState(() {
                      _categoryId = c.id;
                      _error = null;
                    }),
                  ),
              ],
            ),
            SizedBox(height: space.space3),

            // Note.
            Text('Note', style: text.caption.copyWith(color: colors.text2)),
            SizedBox(height: space.space2),
            _field(
              key: const Key('txn-note'),
              controller: _note,
              hint: 'e.g. Momo at Thamel',
              colors: colors,
              text: text,
              radius: radius,
              space: space,
              maxLength: 60,
            ),
            SizedBox(height: space.space3),

            // Date row — past allowed, never future.
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: space.space3,
                vertical: space.space1,
              ),
              decoration: ShapeDecoration(
                color: colors.surface,
                shape: orbitShape(
                  radius.card,
                  side: BorderSide(
                    color: colors.line,
                    width: OrbitSizes.fieldBorder,
                  ),
                ),
              ),
              child: Row(
                children: [
                  Text(
                    'Date',
                    style: text.bodyStrong.copyWith(color: colors.text2),
                  ),
                  IconButton(
                    key: const Key('txn-day-prev'),
                    icon: Icon(LucideIcons.chevronLeft, color: colors.ink),
                    onPressed: () =>
                        setState(() => _day = walletAddDays(_day, -1)),
                  ),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          walletDayLabel(_day, today),
                          style: text.bodyStrong.copyWith(color: colors.ink),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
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
                  IconButton(
                    key: const Key('txn-day-next'),
                    icon: Icon(
                      LucideIcons.chevronRight,
                      color: _day == today ? colors.line : colors.ink,
                    ),
                    onPressed: _day == today
                        ? null
                        : () => setState(() => _day = walletAddDays(_day, 1)),
                  ),
                ],
              ),
            ),
            if (_error != null) ...[
              SizedBox(height: space.space2),
              Text(_error!, style: text.caption.copyWith(color: colors.alert)),
            ],
            SizedBox(height: space.space3),

            // Footer: divider, then the white CTA (Delete only when editing).
            Divider(
              height: OrbitSizes.hairline,
              thickness: OrbitSizes.hairline,
              color: colors.hairline,
            ),
            SizedBox(height: space.space3),
            Row(
              children: [
                if (_isEdit) ...[
                  Expanded(
                    child: _SheetButton(
                      label: 'Delete',
                      background: colors.alert,
                      foreground: colors.onBlock,
                      onPressed: _delete,
                    ),
                  ),
                  SizedBox(width: space.space3),
                ],
                Expanded(
                  child: _SheetButton(
                    label: 'Save',
                    background: colors.accent,
                    foreground: colors.onAccent,
                    onPressed: _save,
                  ),
                ),
              ],
            ),
            SizedBox(height: space.space3),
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
    required OrbitSpace space,
    int? maxLength,
  }) {
    return TextField(
      key: key,
      controller: controller,
      inputFormatters: [
        if (maxLength != null) LengthLimitingTextInputFormatter(maxLength),
      ],
      style: text.body.copyWith(color: colors.ink),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: text.body.copyWith(color: colors.text2),
        counterText: '',
        filled: true,
        fillColor: colors.surface,
        isDense: true,
        contentPadding: EdgeInsets.symmetric(
          horizontal: space.space4,
          vertical: space.space4,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius.card),
          borderSide: BorderSide(
            color: colors.line,
            width: OrbitSizes.fieldBorder,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius.card),
          borderSide: BorderSide(
            color: colors.line,
            width: OrbitSizes.fieldBorder,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius.card),
          borderSide: BorderSide(
            color: colors.text2,
            width: OrbitSizes.fieldBorder,
          ),
        ),
      ),
    );
  }
}

/// Indian (lakh) grouping of a typed amount, as the user types:
/// '125000' -> '1,25,000', '125000.5' -> '1,25,000.5'. Decimals are kept
/// as typed. Commas are display-only: parsePaisa() strips them.
String groupAmountText(String raw) {
  final dot = raw.indexOf('.');
  final head = dot == -1 ? raw : raw.substring(0, dot);
  final tail = dot == -1 ? '' : raw.substring(dot);
  final digits = head.replaceFirst(RegExp(r'^0+(?=\d)'), '');
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    final fromEnd = digits.length - i;
    if (i > 0 && fromEnd >= 3 && (fromEnd - 3) % 2 == 0) buffer.write(',');
    buffer.write(digits[i]);
  }
  return '$buffer$tail';
}

/// Keeps the amount field to digits, one dot and at most 2 decimals, and
/// groups the integer part live. Anything else is rejected.
class _AmountFormatter extends TextInputFormatter {
  static final _shape = RegExp(r'^\d*\.?\d{0,2}$');

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final raw = newValue.text.replaceAll(',', '');
    if (!_shape.hasMatch(raw)) return oldValue;
    final text = groupAmountText(raw);
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

/// Small outlined "Switch to income/expense" button under the header.
class _SwitchKindButton extends StatelessWidget {
  const _SwitchKindButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Material(
      color: colors.surface2,
      shape: orbitShape(
        radius.chip,
        side: BorderSide(color: colors.line, width: OrbitSizes.fieldBorder),
      ),
      child: InkWell(
        key: const Key('txn-switch-kind'),
        onTap: onPressed,
        customBorder: orbitShape(radius.chip),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: space.space3,
            vertical: space.space2,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                LucideIcons.arrowLeftRight,
                size: OrbitSizes.iconSmall,
                color: colors.text2,
              ),
              SizedBox(width: space.space2),
              Flexible(
                child: Text(
                  label,
                  style: text.label.copyWith(color: colors.ink),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SheetButton extends StatelessWidget {
  const _SheetButton({
    required this.label,
    required this.background,
    required this.foreground,
    required this.onPressed,
  });

  final String label;
  final Color background;
  final Color foreground;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    // 16 + 16 padding + 16 line = 48dp minimum target height.
    return Material(
      color: background,
      shape: orbitShape(radius.hero),
      child: InkWell(
        onTap: onPressed,
        customBorder: orbitShape(radius.hero),
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: space.space4),
          child: Center(
            child: Text(
              label,
              style: text.rowTitle.copyWith(color: foreground),
            ),
          ),
        ),
      ),
    );
  }
}
