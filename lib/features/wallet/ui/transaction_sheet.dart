import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/db/app_database.dart';
import '../../../core/haptics.dart';
import '../../../core/money/paisa.dart';
import '../../../core/motion/orbit_motion.dart';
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
import '../amount_expr.dart';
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
  static IconData kindIcon(String kind) =>
      kind == 'income' ? LucideIcons.arrowDownLeft : LucideIcons.arrowUpRight;

  static Future<void> show(
    BuildContext context, {
    required String day,
    Transaction? existing,
    String? kind,
  }) {
    return showOrbitSheet<void>(
      context,
      // Capped below the status bar: the sheet used to grow to full height
      // with its header behind the clock. The middle scrolls and the footer
      // stays pinned; the keyboard shrinks the sheet through the inset.
      builder: (sheetContext) {
        final media = MediaQuery.of(sheetContext);
        // showModalBottomSheet strips the top padding from the sheet's
        // MediaQuery in some configurations, so read the view's own padding
        // (physical px) for the status-bar gap.
        final view = View.of(sheetContext);
        final statusBar = view.viewPadding.top / view.devicePixelRatio;
        final height = media.size.height - statusBar;
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: height),
          child: TransactionSheet(day: day, existing: existing, kind: kind),
        );
      },
    );
  }

  @override
  ConsumerState<TransactionSheet> createState() => _TransactionSheetState();
}

class _TransactionSheetState extends ConsumerState<TransactionSheet> {
  final _note = TextEditingController();
  final _noteFocus = FocusNode();
  late final AmountExpr _expr;
  String _kind = 'expense';
  int? _categoryId;
  late String _day;
  String? _error;
  bool _dateOpen = false;
  // Last bottom view inset seen, to spot the system keyboard closing.
  double _lastInset = 0;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _day = e?.day ?? widget.day;
    _kind = e?.kind ?? widget.kind ?? 'expense';
    _expr = e != null ? AmountExpr.seedPaisa(e.amountPaisa) : AmountExpr();
    if (e != null) {
      _kind = e.kind;
      _categoryId = e.categoryId;
      _note.text = e.note ?? '';
    }
    // The in-sheet keypad hides while the note has the system keyboard.
    _noteFocus.addListener(() => setState(() {}));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    // The system keyboard just closed (Android back) while the note still
    // has focus: unfocus it so the in-sheet keypad comes back.
    if (_lastInset > 0 && inset == 0 && _noteFocus.hasFocus) {
      // Post-frame: unfocusing notifies the listener, which calls setState,
      // and that is not allowed during build.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _noteFocus.unfocus();
      });
    }
    _lastInset = inset;
  }

  @override
  void dispose() {
    _note.dispose();
    _noteFocus.dispose();
    super.dispose();
  }

  List<MoneyCategory> _categoriesFor(String kind, List<MoneyCategory> all) => [
    for (final c in all)
      if (c.kind == kind) c,
  ];

  /// The current Kathmandu day; dates may go back but never into the
  /// future.
  String get _today => KathmanduDay.dayKey(ref.read(clockProvider)());

  /// Tapping the amount or any empty part of the sheet leaves the note
  /// field, which brings the keypad back.
  void _onSheetTap() {
    _noteFocus.unfocus();
    if (_dateOpen) setState(() => _dateOpen = false);
  }

  void _toggleDateWheel() {
    setState(() => _dateOpen = !_dateOpen);
    unawaited(orbitHaptic(ref, HapticFeedback.selectionClick));
  }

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

  /// One keypad press: update the expression and give the haptic tick.
  void _onCalcKey(String key) {
    setState(() {
      if (key == 'clear') {
        _expr.clear();
      } else {
        _expr.press(key);
      }
      _error = null;
    });
    unawaited(orbitHaptic(ref, HapticFeedback.selectionClick));
  }

  /// The big number's digits: the live result en-IN grouped, '0' when
  /// there is nothing to evaluate. Sign sits before 'Rs' like formatPaisa.
  String get _bigAmount {
    final result = _expr.resultPaisa;
    if (result == null) return 'Rs 0';
    final digits = formatCalcPaisa(result.abs(), decimals: _expr.hasDecimal);
    return '${result < 0 ? '-' : ''}Rs $digits';
  }

  /// "Save expense · Rs 690" — the amount is the live result only; the
  /// sum text is never stored.
  String get _saveLabel {
    final kind = _kind == 'income' ? 'income' : 'expense';
    final result = _expr.resultPaisa;
    return result == null
        ? 'Save $kind'
        : 'Save $kind · ${formatPaisa(result)}';
  }

  Future<void> _save() async {
    final paisa = _expr.resultPaisa;
    if (paisa == null || !_expr.isValid) {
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
    final allCategories =
        ref.watch(walletCategoriesProvider).value ?? const <MoneyCategory>[];
    final categories = _categoriesFor(_kind, allCategories);

    // The header never grows under the status bar (the sheet used to run
    // to full height); the middle scrolls and the footer stays pinned.
    return Padding(
      padding: EdgeInsets.only(
        left: space.space5,
        right: space.space5,
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _onSheetTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(height: space.space3),
                    // Header row: icon tile + title, the kind switch on the
                    // right and close at the far right.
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
                        SizedBox(width: space.space2),
                        // Expense / Income switch. Adding shows the small
                        // "Switch to …" button; edit keeps the segmented
                        // control.
                        if (_isEdit)
                          SizedBox(
                            width: 168,
                            child: SegmentedSelector(
                              segments: const [
                                OrbitSegment(label: 'Expense'),
                                OrbitSegment(label: 'Income'),
                              ],
                              selectedIndex: _kind == 'expense' ? 0 : 1,
                              accentColor: colors.accent,
                              onSelected: (i) =>
                                  _setKind(i == 0 ? 'expense' : 'income'),
                            ),
                          )
                        else
                          Flexible(
                            flex: 2,
                            child: _SwitchKindButton(
                              label: _kind == 'income'
                                  ? 'Switch to expense'
                                  : 'Switch to income',
                              onPressed: () => _setKind(
                                _kind == 'income' ? 'expense' : 'income',
                              ),
                            ),
                          ),
                        SizedBox(width: space.space2),
                        SizedBox(
                          width: OrbitSizes.controlCompact,
                          height: OrbitSizes.controlCompact,
                          child: IconButton(
                            key: const Key('txn-close'),
                            tooltip: 'Close',
                            padding: EdgeInsets.zero,
                            style: IconButton.styleFrom(
                              backgroundColor: colors.surface2,
                              shape: orbitShape(radius.segTrack),
                            ),
                            icon: Icon(LucideIcons.x, color: colors.ink),
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: space.space3),

                    // Big amount, centred: the live result (or the typed
                    // number), en-IN grouped. Invalid input shows in text3
                    // and disables Save. With an operator the expression
                    // sits above it.
                    Column(
                      children: [
                        if (_expr.hasOperator) ...[
                          Text(
                            _expr.exprText,
                            key: const Key('txn-expr'),
                            style: text.rowTitle.copyWith(color: colors.text3),
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          SizedBox(height: space.space1),
                        ],
                        Text(
                          _bigAmount,
                          key: const Key('txn-amount'),
                          style: text.heroNumber.copyWith(
                            color: _expr.isValid ? colors.ink : colors.text3,
                          ),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                    SizedBox(height: space.space3),

                    // Category chips, two rows scrolling horizontally
                    // together; the chips say "Category" already, so the
                    // label is semantics only.
                    Semantics(
                      label: 'Category',
                      container: true,
                      child: _CategoryRows(
                        categories: categories,
                        selectedId: _categoryId,
                        onSelected: (id) => setState(() {
                          _categoryId = id;
                          _error = null;
                        }),
                      ),
                    ),
                    SizedBox(height: space.space3),

                    // Note on the left, the small date button on its right.
                    Row(
                      children: [
                        Expanded(
                          child: _field(
                            key: const Key('txn-note'),
                            controller: _note,
                            focusNode: _noteFocus,
                            hint: 'e.g. Momo at Thamel',
                            semanticsLabel: 'Note',
                            colors: colors,
                            text: text,
                            radius: radius,
                            space: space,
                            maxLength: 60,
                            action: TextInputAction.done,
                            onSubmitted: (_) => _noteFocus.unfocus(),
                          ),
                        ),
                        SizedBox(width: space.space2),
                        _DateButton(
                          label: walletDayShortLabel(_day, _today),
                          open: _dateOpen,
                          onTap: _toggleDateWheel,
                        ),
                      ],
                    ),
                    if (_error != null) ...[
                      SizedBox(height: space.space2),
                      Text(
                        _error!,
                        style: text.caption.copyWith(color: colors.alert),
                      ),
                    ],
                    SizedBox(height: space.space3),

                    // In-sheet keypad for the amount, directly above Save —
                    // hidden while the note has the system keyboard.
                    if (!_noteFocus.hasFocus) ...[
                      _CalcKeypad(onKey: _onCalcKey),
                      SizedBox(height: space.space3),
                    ],
                  ],
                ),
              ),
            ),

            // The day wheel sits outside the scroll area (a vertical wheel
            // inside a vertical scroll view would lose its drags) and drops
            // in vertically below the header, above the pinned footer.
            if (_dateOpen) ...[
              SizedBox(height: space.space2),
              _DayWheelPicker(
                today: _today,
                day: _day,
                onPicked: (day) => setState(() {
                  _day = day;
                  _dateOpen = false;
                }),
              ),
            ],

            // Footer pinned at the bottom: divider, then the CTA (Delete only
            // when editing).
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
                    label: _saveLabel,
                    background: _expr.isValid ? colors.accent : colors.surface2,
                    foreground: _expr.isValid
                        ? colors.onAccent
                        : colors.disabled,
                    onPressed: _expr.isValid ? _save : null,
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
    FocusNode? focusNode,
    required String hint,
    String? semanticsLabel,
    required OrbitColors colors,
    required OrbitText text,
    required OrbitRadius radius,
    required OrbitSpace space,
    int? maxLength,
    TextInputAction? action,
    ValueChanged<String>? onSubmitted,
  }) {
    return TextField(
      key: key,
      controller: controller,
      focusNode: focusNode,
      textInputAction: action,
      onSubmitted: onSubmitted,
      inputFormatters: [
        if (maxLength != null) LengthLimitingTextInputFormatter(maxLength),
      ],
      style: text.body.copyWith(color: colors.ink),
      decoration: InputDecoration(
        label: semanticsLabel == null ? null : Text(semanticsLabel),
        labelStyle: const TextStyle(fontSize: 0, height: 0),
        floatingLabelBehavior: FloatingLabelBehavior.never,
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

/// The 4x4 calculator keypad under the amount: digits on `surface`,
/// operators on `keypad`, 46px keys at card radius.
class _CalcKeypad extends StatelessWidget {
  const _CalcKeypad({required this.onKey});

  /// Receives the key to feed to [AmountExpr.press] ('clear' wipes it).
  final void Function(String key) onKey;

  static const _rows = [
    ['7', '8', '9', '÷'],
    ['4', '5', '6', '×'],
    ['1', '2', '3', '−'],
    ['.', '0', '⌫', '+'],
  ];

  @override
  Widget build(BuildContext context) {
    final space = context.orbitSpace;
    return Column(
      spacing: space.space2,
      children: [
        for (final row in _rows)
          Row(
            spacing: space.space2,
            children: [
              for (final key in row)
                Expanded(
                  child: _CalcKey(label: key, onKey: onKey),
                ),
            ],
          ),
      ],
    );
  }
}

class _CalcKey extends StatelessWidget {
  const _CalcKey({required this.label, required this.onKey});

  final String label;
  final void Function(String key) onKey;

  static const _operators = {'÷', '×', '−', '+'};

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final radius = context.orbitRadius;

    final isOperator = _operators.contains(label);
    final isBack = label == '⌫';
    final (press, semanticsLabel, keyName) = switch (label) {
      '÷' => ('÷', 'divide', 'calc-div'),
      '×' => ('×', 'times', 'calc-mul'),
      '−' => ('−', 'minus', 'calc-sub'),
      '+' => ('+', 'plus', 'calc-add'),
      '.' => ('.', 'point', 'calc-dot'),
      '⌫' => ('backspace', 'delete', 'calc-back'),
      _ => (label, label, 'calc-$label'),
    };

    Widget visual;
    if (isBack) {
      visual = Icon(
        LucideIcons.delete,
        size: OrbitSizes.iconMedium,
        color: colors.ink,
      );
    } else {
      visual = Text(label, style: text.bodyStrong.copyWith(color: colors.ink));
    }

    return Semantics(
      button: true,
      label: semanticsLabel,
      onTap: () => onKey(press),
      child: Material(
        key: Key(keyName),
        color: isOperator ? colors.keypad : colors.surface,
        shape: orbitShape(radius.card),
        child: InkWell(
          onTap: () => onKey(press),
          onLongPress: isBack ? () => onKey('clear') : null,
          customBorder: orbitShape(radius.card),
          child: SizedBox(
            height: OrbitSizes.keypadKey,
            child: Center(child: ExcludeSemantics(child: visual)),
          ),
        ),
      ),
    );
  }
}

/// Category chips in exactly two rows that scroll horizontally together.
///
/// The chips fill column by column (top, then bottom) so reading order is
/// preserved left to right, and the strip fades its right edge while more
/// chips remain off-screen. The selected chip (edit mode) is scrolled into
/// view once the sheet opens.
class _CategoryRows extends StatefulWidget {
  const _CategoryRows({
    required this.categories,
    required this.selectedId,
    required this.onSelected,
  });

  final List<MoneyCategory> categories;
  final int? selectedId;
  final ValueChanged<int> onSelected;

  @override
  State<_CategoryRows> createState() => _CategoryRowsState();
}

class _CategoryRowsState extends State<_CategoryRows> {
  final _scroll = ScrollController();
  final _selectedKey = GlobalKey();
  bool _canScrollRight = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    // Edit mode: bring the stored category into view on the first frame.
    WidgetsBinding.instance.addPostFrameCallback((_) => _revealSelected());
  }

  @override
  void didUpdateWidget(_CategoryRows old) {
    super.didUpdateWidget(old);
    if (old.selectedId != widget.selectedId ||
        old.categories.length != widget.categories.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _revealSelected());
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    final can = _scroll.hasClients && _scroll.position.extentAfter > 1;
    if (can != _canScrollRight) setState(() => _canScrollRight = can);
  }

  void _revealSelected() {
    if (!mounted || !_scroll.hasClients) return;
    final ctx = _selectedKey.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        alignment: 0.5,
        duration: OrbitMotion.of(context),
        curve: OrbitMotion.curve,
      );
    }
    _onScroll();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final radius = context.orbitRadius;
    final space = context.orbitSpace;
    final text = context.orbitText;

    // Column-major fill: top row takes even indices, bottom row odd ones.
    final rows = [<MoneyCategory>[], <MoneyCategory>[]];
    for (var i = 0; i < widget.categories.length; i++) {
      rows[i % 2].add(widget.categories[i]);
    }

    Widget chip(MoneyCategory c) {
      final selected = widget.selectedId == c.id;
      return Padding(
        key: selected ? _selectedKey : null,
        padding: EdgeInsets.only(right: space.space2),
        child: ChoiceChip(
          label: Text(
            c.name,
            style: text.label.copyWith(
              color: selected ? colors.onAccent : colors.text2,
            ),
          ),
          selected: selected,
          showCheckmark: false,
          // 36px chip from the mockup; the strip is 2 x 36 + spacing.
          labelPadding: EdgeInsets.symmetric(horizontal: space.space2),
          selectedColor: colors.accent,
          backgroundColor: Colors.transparent,
          visualDensity: VisualDensity.compact,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: orbitShape(
            radius.chip,
            side: BorderSide(color: selected ? colors.accent : colors.line),
          ),
          onSelected: (_) => widget.onSelected(c.id),
        ),
      );
    }

    return SizedBox(
      height: OrbitSizes.categoryStripHeight,
      child: Stack(
        children: [
          ScrollConfiguration(
            behavior: ScrollConfiguration.of(
              context,
            ).copyWith(scrollbars: false),
            child: SingleChildScrollView(
              key: const Key('txn-cats'),
              controller: _scroll,
              scrollDirection: Axis.horizontal,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final row in rows)
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [for (final c in row) chip(c)],
                      ),
                    ),
                ],
              ),
            ),
          ),
          // Fade hint: more chips sit off the right edge.
          if (_canScrollRight)
            Positioned(
              top: 0,
              bottom: 0,
              right: 0,
              width: space.space5,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [colors.sheet.withValues(alpha: 0), colors.sheet],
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

/// Small outlined "Switch to income/expense" button in the header row.
/// Compact date control in the header: calendar glyph + short label
/// ("Today", "Yesterday", "Thu 10"). 44 px tall, opens the day wheel.
class _DateButton extends StatelessWidget {
  const _DateButton({
    required this.label,
    required this.open,
    required this.onTap,
  });

  final String label;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Semantics(
      button: true,
      label: 'Date, $label',
      child: SizedBox(
        height: OrbitSizes.controlCompact,
        child: Material(
          color: colors.surface2,
          shape: orbitShape(
            radius.chip,
            side: BorderSide(
              color: open ? colors.ink : colors.line,
              width: OrbitSizes.fieldBorder,
            ),
          ),
          child: InkWell(
            key: const Key('txn-date'),
            onTap: onTap,
            customBorder: orbitShape(radius.chip),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: space.space2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ExcludeSemantics(
                    child: Icon(
                      LucideIcons.calendar,
                      size: OrbitSizes.iconSmall,
                      color: colors.text2,
                    ),
                  ),
                  SizedBox(width: space.space1),
                  ExcludeSemantics(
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
        ),
      ),
    );
  }
}

/// Vertical day picker anchored under the date button: a [ListWheelScrollView]
/// of days from [today] back to [walletDateWheelDays] ago, newest at the
/// bottom. Scroll, then tap a day or Done to pick; it opens on the current
/// [day] and gives a haptic tick per item (respecting the haptics pref).
/// With reduced motion the wheel jumps instead of animating.
class _DayWheelPicker extends ConsumerStatefulWidget {
  const _DayWheelPicker({
    required this.today,
    required this.day,
    required this.onPicked,
  });

  final String today;
  final String day;
  final ValueChanged<String> onPicked;

  @override
  ConsumerState<_DayWheelPicker> createState() => _DayWheelPickerState();
}

class _DayWheelPickerState extends ConsumerState<_DayWheelPicker> {
  // Always contains the transaction's own day: editing an entry older than
  // the window must not silently move it to another date.
  late final List<String> _days = [
    if (widget.day.compareTo(
          walletAddDays(widget.today, -(walletDateWheelDays - 1)),
        ) <
        0)
      widget.day,
    for (var i = walletDateWheelDays - 1; i >= 0; i--)
      walletAddDays(widget.today, -i),
  ];
  late int _index;
  late FixedExtentScrollController _wheel;
  String? _pending;

  @override
  void initState() {
    super.initState();
    _index = _days.indexOf(widget.day).clamp(0, _days.length - 1);
    _pending = _days[_index];
    _wheel = FixedExtentScrollController(initialItem: _index);
  }

  @override
  void dispose() {
    _wheel.dispose();
    super.dispose();
  }

  void _jumpTo(int index) {
    _wheel.animateToItem(
      index,
      duration: OrbitMotion.of(context),
      curve: OrbitMotion.curve,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final rowHeight = OrbitSizes.dayWheelRow;
    // Show an odd number of rows so one sits exactly under the band.
    final rows = OrbitSizes.dayWheelRows;

    return Column(
      key: const Key('txn-date-wheel'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: rowHeight * rows,
                child: ListWheelScrollView.useDelegate(
                  key: const Key('txn-date-list'),
                  controller: _wheel,
                  itemExtent: rowHeight,
                  diameterRatio: 1,
                  squeeze: 1,
                  perspective: 0.002,
                  useMagnifier: true,
                  magnification: 1.08,
                  physics: const FixedExtentScrollPhysics(),
                  onSelectedItemChanged: (i) {
                    setState(() {
                      _index = i;
                      _pending = _days[i];
                    });
                    unawaited(orbitHaptic(ref, HapticFeedback.selectionClick));
                  },
                  childDelegate: ListWheelChildBuilderDelegate(
                    builder: (context, i) {
                      if (i < 0 || i >= _days.length) return null;
                      final selected = i == _index;
                      return Center(
                        child: Text(
                          walletDayWheelLabel(_days[i], widget.today),
                          style: (selected ? text.rowTitle : text.body)
                              .copyWith(
                                color: selected ? colors.ink : colors.text3,
                              ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    },
                  ),
                ),
              ),
              Divider(
                height: OrbitSizes.hairline,
                thickness: OrbitSizes.hairline,
                color: colors.hairline,
              ),
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: space.space2,
                  vertical: space.space2,
                ),
                child: Row(
                  children: [
                    IconButton(
                      key: const Key('txn-date-up'),
                      tooltip: 'Newer day',
                      icon: Icon(
                        LucideIcons.chevronUp,
                        color: _index < _days.length - 1
                            ? colors.ink
                            : colors.line,
                      ),
                      onPressed: _index < _days.length - 1
                          ? () => _jumpTo(_index + 1)
                          : null,
                    ),
                    IconButton(
                      key: const Key('txn-date-down'),
                      tooltip: 'Older day',
                      icon: Icon(
                        LucideIcons.chevronDown,
                        color: _index > 0 ? colors.ink : colors.line,
                      ),
                      onPressed: _index > 0 ? () => _jumpTo(_index - 1) : null,
                    ),
                    const Spacer(),
                    TextButton(
                      key: const Key('txn-date-done'),
                      onPressed: () {
                        final picked = _pending;
                        if (picked != null) widget.onPicked(picked);
                      },
                      child: const Text('Done'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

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
  final VoidCallback? onPressed;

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
