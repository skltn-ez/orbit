import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart';
import '../../../core/theme/orbit_colors.dart';
import '../../../core/theme/orbit_radius.dart';
import '../../../core/theme/orbit_sizes.dart';
import '../../../core/theme/orbit_text.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/orbit_sheet.dart';
import '../data/fuel_repository.dart';
import '../providers/fuel_providers.dart';

const _meals = ['breakfast', 'lunch', 'snack', 'dinner'];

/// Meal preselected when the sheet opens without one (values file: Dinner).
const _defaultMeal = 'dinner';

String _mealLabel(String meal) => meal[0].toUpperCase() + meal.substring(1);

/// Bottom sheet for adding or editing one food entry.
///
/// [day] is the 'YYYY-MM-DD' the entry belongs to. [existing] non-null
/// switches to edit mode (prefills fields, shows Delete). [meal] preselects
/// the meal for a new entry; the CTA follows the selected meal.
class FoodEntrySheet extends ConsumerStatefulWidget {
  const FoodEntrySheet({
    required this.day,
    this.existing,
    this.meal,
    super.key,
  });

  final String day;
  final FoodEntry? existing;
  final String? meal;

  static Future<void> show(
    BuildContext context, {
    required String day,
    FoodEntry? existing,
    String? meal,
  }) {
    return showOrbitSheet<void>(
      context,
      builder: (_) => FoodEntrySheet(day: day, existing: existing, meal: meal),
    );
  }

  @override
  ConsumerState<FoodEntrySheet> createState() => _FoodEntrySheetState();
}

class _FoodEntrySheetState extends ConsumerState<FoodEntrySheet> {
  final _name = TextEditingController();
  final _kcal = TextEditingController();
  final _protein = TextEditingController();
  final _carbs = TextEditingController();
  final _fat = TextEditingController();
  late String _meal;
  bool _macrosOpen = false;
  String? _error;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    _meal = widget.existing?.meal ?? widget.meal ?? _defaultMeal;
    final e = widget.existing;
    if (e != null) {
      _name.text = e.name;
      _kcal.text = e.kcal.toString();
      if (e.proteinG != null) _protein.text = _trimNum(e.proteinG!);
      if (e.carbsG != null) _carbs.text = _trimNum(e.carbsG!);
      if (e.fatG != null) _fat.text = _trimNum(e.fatG!);
      // Show macros already present on an entry being edited.
      _macrosOpen = e.proteinG != null || e.carbsG != null || e.fatG != null;
    }
  }

  static String _trimNum(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  @override
  void dispose() {
    _name.dispose();
    _kcal.dispose();
    _protein.dispose();
    _carbs.dispose();
    _fat.dispose();
    super.dispose();
  }

  double? _optionalNum(TextEditingController c) {
    final t = c.text.trim();
    if (t.isEmpty) return null;
    final v = double.tryParse(t);
    if (v == null || v < 0) return double.nan; // sentinel: invalid
    return v;
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final kcal = int.tryParse(_kcal.text.trim());
    if (name.isEmpty || name.length > 40) {
      setState(() => _error = 'Name is required (max 40 characters).');
      return;
    }
    if (kcal == null || kcal < 1 || kcal > 5000) {
      setState(() => _error = 'Calories must be a whole number 1–5000.');
      return;
    }
    final protein = _optionalNum(_protein);
    final carbs = _optionalNum(_carbs);
    final fat = _optionalNum(_fat);
    if (protein?.isNaN == true || carbs?.isNaN == true || fat?.isNaN == true) {
      setState(() => _error = 'Macros must be numbers ≥ 0.');
      return;
    }

    final repo = ref.read(fuelRepositoryProvider);
    final existing = widget.existing;
    if (existing != null) {
      await repo.updateFoodEntry(
        existing.id,
        meal: _meal,
        name: name,
        kcal: kcal,
        proteinG: Value(protein),
        carbsG: Value(carbs),
        fatG: Value(fat),
      );
    } else {
      await repo.addFoodEntry(
        day: widget.day,
        meal: _meal,
        name: name,
        kcal: kcal,
        proteinG: protein,
        carbsG: carbs,
        fatG: fat,
      );
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final existing = widget.existing;
    if (existing == null) return;
    await ref.read(fuelRepositoryProvider).deleteFoodEntry(existing.id);
    if (mounted) Navigator.of(context).pop();
  }

  void _fillFromRecent(FoodEntry e) {
    setState(() {
      _name.text = e.name;
      _meal = e.meal;
      _kcal.text = e.kcal.toString();
      _protein.text = e.proteinG == null ? '' : _trimNum(e.proteinG!);
      _carbs.text = e.carbsG == null ? '' : _trimNum(e.carbsG!);
      _fat.text = e.fatG == null ? '' : _trimNum(e.fatG!);
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final recentAsync = ref.watch(recentFoodsProvider);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Center(
          child: Padding(
            padding: EdgeInsets.only(top: space.space3, bottom: space.space2),
            child: Container(
              width: OrbitSizes.sheetHandleWidth,
              height: OrbitSizes.sheetHandleHeight,
              decoration: BoxDecoration(
                color: colors.line,
                borderRadius: BorderRadius.circular(
                  OrbitSizes.sheetHandleHeight / 2,
                ),
              ),
            ),
          ),
        ),
        // Header: title and close.
        Padding(
          padding: EdgeInsets.fromLTRB(
            space.space5,
            space.space2,
            space.space3,
            space.space3,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _isEdit ? 'Edit food' : 'Log food',
                  style: text.sheetTitle.copyWith(color: colors.ink),
                ),
              ),
              Material(
                color: colors.surface2,
                shape: orbitShape(radius.segTrack),
                child: SizedBox(
                  width: OrbitSizes.controlCompact,
                  height: OrbitSizes.controlCompact,
                  child: IconButton(
                    tooltip: 'Close',
                    padding: EdgeInsets.zero,
                    icon: Icon(
                      Icons.close,
                      size: OrbitSizes.iconMedium,
                      color: colors.ink,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ),
              ),
            ],
          ),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              space.space5,
              0,
              space.space5,
              space.space3,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Recent chips: one tap fills the form.
                recentAsync.when(
                  loading: () => const SizedBox.shrink(),
                  error: (_, _) => const SizedBox.shrink(),
                  data: (recent) {
                    if (recent.isEmpty) return const SizedBox.shrink();
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _SectionLabel(label: 'Recent'),
                        SizedBox(height: space.space2),
                        SizedBox(
                          height: OrbitSizes.chipHeight,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: recent.length,
                            separatorBuilder: (_, _) =>
                                SizedBox(width: space.space2),
                            itemBuilder: (_, i) => _RecentChip(
                              entry: recent[i],
                              onTap: () => _fillFromRecent(recent[i]),
                            ),
                          ),
                        ),
                        SizedBox(height: space.space4),
                      ],
                    );
                  },
                ),

                _SectionLabel(label: 'Food'),
                SizedBox(height: space.space2),
                _field(
                  key: const Key('food-name'),
                  controller: _name,
                  hint: 'e.g. Dal bhat',
                  colors: colors,
                  text: text,
                  radius: radius,
                  height: OrbitSizes.controlHeight,
                ),
                SizedBox(height: space.space4),

                // Meal segmented control.
                _SectionLabel(label: 'Meal'),
                SizedBox(height: space.space2),
                Container(
                  padding: EdgeInsets.all(space.space1),
                  decoration: ShapeDecoration(
                    color: colors.surface,
                    shape: orbitShape(radius.segTrack),
                  ),
                  child: Row(
                    children: [
                      for (final m in _meals)
                        Expanded(
                          child: _MealSegment(
                            label: _mealLabel(m),
                            selected: _meal == m,
                            onTap: () => setState(() => _meal = m),
                          ),
                        ),
                    ],
                  ),
                ),
                SizedBox(height: space.space4),

                _SectionLabel(label: 'Calories'),
                SizedBox(height: space.space2),
                _field(
                  key: const Key('food-kcal'),
                  controller: _kcal,
                  hint: '0',
                  colors: colors,
                  text: text,
                  radius: radius,
                  height: OrbitSizes.bigFieldHeight,
                  number: true,
                  bigNumber: true,
                  suffix: 'kcal',
                ),
                SizedBox(height: space.space4),

                // Optional macros: collapsed by default.
                InkWell(
                  onTap: () => setState(() => _macrosOpen = !_macrosOpen),
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: space.space2),
                    child: Row(
                      children: [
                        Expanded(
                          child: _SectionLabel(label: 'Macros (optional)'),
                        ),
                        Icon(
                          _macrosOpen
                              ? Icons.keyboard_arrow_up
                              : Icons.keyboard_arrow_down,
                          size: OrbitSizes.iconMedium,
                          color: colors.text3,
                        ),
                      ],
                    ),
                  ),
                ),
                if (_macrosOpen) ...[
                  SizedBox(height: space.space2),
                  Row(
                    children: [
                      Expanded(
                        child: _field(
                          controller: _protein,
                          hint: 'Protein',
                          key: const Key('food-protein'),
                          colors: colors,
                          text: text,
                          radius: radius,
                          height: OrbitSizes.controlHeight,
                          number: true,
                          suffix: 'g',
                        ),
                      ),
                      SizedBox(width: space.space2),
                      Expanded(
                        child: _field(
                          controller: _carbs,
                          hint: 'Carbs',
                          key: const Key('food-carbs'),
                          colors: colors,
                          text: text,
                          radius: radius,
                          height: OrbitSizes.controlHeight,
                          number: true,
                          suffix: 'g',
                        ),
                      ),
                      SizedBox(width: space.space2),
                      Expanded(
                        child: _field(
                          controller: _fat,
                          hint: 'Fat',
                          key: const Key('food-fat'),
                          colors: colors,
                          text: text,
                          radius: radius,
                          height: OrbitSizes.controlHeight,
                          number: true,
                          suffix: 'g',
                        ),
                      ),
                    ],
                  ),
                ],
                if (_error != null) ...[
                  SizedBox(height: space.space2),
                  Text(
                    _error!,
                    style: text.caption.copyWith(color: colors.alert),
                  ),
                ],
              ],
            ),
          ),
        ),

        // Footer: divider, CTA, and Delete in edit mode.
        Container(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: colors.surface2)),
          ),
          padding: EdgeInsets.fromLTRB(
            space.space5,
            space.space3,
            space.space5,
            space.space5 + MediaQuery.of(context).viewInsets.bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _CtaButton(
                label: _isEdit ? 'Save' : 'Add to $_meal',
                onPressed: _save,
              ),
              if (_isEdit) ...[
                SizedBox(height: space.space2),
                TextButton(
                  onPressed: _delete,
                  child: Text(
                    'Delete',
                    style: text.label.copyWith(color: colors.alert),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _field({
    Key? key,
    required TextEditingController controller,
    required String hint,
    required OrbitColors colors,
    required OrbitText text,
    required OrbitRadius radius,
    required double height,
    bool number = false,
    bool bigNumber = false,
    String? suffix,
  }) {
    final textStyle = bigNumber
        ? text.blockNumber.copyWith(color: colors.ink)
        : text.rowTitle.copyWith(color: colors.ink);
    return SizedBox(
      height: height,
      child: TextField(
        key: key,
        controller: controller,
        keyboardType: number
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.text,
        inputFormatters: number
            ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))]
            : null,
        style: textStyle,
        textAlignVertical: TextAlignVertical.center,
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: text.rowTitle.copyWith(color: colors.text2),
          suffixText: suffix,
          suffixStyle: text.label.copyWith(color: colors.text2),
          isDense: true,
          filled: true,
          fillColor: colors.surface,
          contentPadding: EdgeInsets.symmetric(
            horizontal: context.orbitSpace.space4,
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
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: context.orbitText.labelS.copyWith(
        color: context.orbitColors.text2,
      ),
    );
  }
}

/// One recent food: name over kcal, tap fills the form.
class _RecentChip extends StatelessWidget {
  const _RecentChip({required this.entry, required this.onTap});

  final FoodEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Material(
      color: colors.surface,
      shape: orbitShape(
        radius.card,
        side: BorderSide(color: colors.line, width: OrbitSizes.fieldBorder),
      ),
      child: InkWell(
        customBorder: orbitShape(radius.card),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: space.space4),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(entry.name, style: text.label.copyWith(color: colors.ink)),
              Text(
                '${entry.kcal} kcal',
                style: text.small.copyWith(color: colors.text2),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One segment of the meal control: white fill when selected.
class _MealSegment extends StatelessWidget {
  const _MealSegment({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final radius = context.orbitRadius;

    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? colors.accent : Colors.transparent,
        shape: orbitShape(radius.segment),
        child: InkWell(
          customBorder: orbitShape(radius.segment),
          onTap: onTap,
          child: SizedBox(
            height: OrbitSizes.segmentHeight,
            child: Center(
              child: Text(
                label,
                style: text.label.copyWith(
                  color: selected ? colors.onAccent : colors.text2,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Full-width white CTA (accent fill, onAccent text), 52 high.
class _CtaButton extends StatelessWidget {
  const _CtaButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final radius = context.orbitRadius;

    return Material(
      color: colors.accent,
      shape: orbitShape(radius.hero),
      child: InkWell(
        customBorder: orbitShape(radius.hero),
        onTap: onPressed,
        child: SizedBox(
          width: double.infinity,
          height: OrbitSizes.controlTall,
          child: Center(
            child: Text(
              label,
              style: text.cardTitle.copyWith(
                color: colors.onAccent,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
