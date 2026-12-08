import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart';
import '../../../core/theme/orbit_colors.dart';
import '../../../core/theme/orbit_radius.dart';
import '../../../core/theme/orbit_text.dart';
import '../../../core/theme/orbit_theme.dart';
import '../data/fuel_repository.dart';
import '../providers/fuel_providers.dart';

const _meals = ['breakfast', 'lunch', 'snack', 'dinner'];

String _mealLabel(String meal) =>
    meal[0].toUpperCase() + meal.substring(1);

/// Bottom sheet for adding or editing one food entry.
///
/// [day] is the 'YYYY-MM-DD' the entry belongs to. [existing] non-null
/// switches to edit mode (prefills fields, shows Delete).
class FoodEntrySheet extends ConsumerStatefulWidget {
  const FoodEntrySheet({
    required this.day,
    this.existing,
    super.key,
  });

  final String day;
  final FoodEntry? existing;

  static Future<void> show(
    BuildContext context, {
    required String day,
    FoodEntry? existing,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.orbitColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => FoodEntrySheet(day: day, existing: existing),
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
  String _meal = 'lunch';
  String? _error;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _name.text = e.name;
      _meal = e.meal;
      _kcal.text = e.kcal.toString();
      if (e.proteinG != null) _protein.text = _trimNum(e.proteinG!);
      if (e.carbsG != null) _carbs.text = _trimNum(e.carbsG!);
      if (e.fatG != null) _fat.text = _trimNum(e.fatG!);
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
    if (protein?.isNaN == true ||
        carbs?.isNaN == true ||
        fat?.isNaN == true) {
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
        proteinG: protein,
        carbsG: carbs,
        fatG: fat,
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
              _isEdit ? 'Edit food' : 'Add food',
              style: text.rowTitle.copyWith(color: colors.ink),
            ),
            SizedBox(height: space.space1),
            Text(widget.day, style: text.caption.copyWith(color: colors.muted)),
            SizedBox(height: space.space4),

            // Recent chips — one tap fills the form.
            recentAsync.when(
              loading: () => const SizedBox.shrink(),
              error: (_, _) => const SizedBox.shrink(),
              data: (recent) {
                if (recent.isEmpty) return const SizedBox.shrink();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Recent',
                      style: text.caption.copyWith(color: colors.muted),
                    ),
                    SizedBox(height: space.space2),
                    Wrap(
                      spacing: space.space2,
                      runSpacing: space.space2,
                      children: [
                        for (final e in recent)
                          ActionChip(
                            label: Text(
                              '${e.name} · ${e.kcal}',
                              style: text.caption.copyWith(
                                color: colors.ink,
                              ),
                            ),
                            backgroundColor: colors.ground,
                            side: BorderSide(color: colors.hairline),
                            onPressed: () => _fillFromRecent(e),
                          ),
                      ],
                    ),
                    SizedBox(height: space.space4),
                  ],
                );
              },
            ),

            _field(
              key: const Key('food-name'),
              controller: _name,
              hint: 'Name (e.g. Dal bhat)',
              colors: colors,
              text: text,
              radius: radius,
            ),
            SizedBox(height: space.space3),

            // Meal chips.
            Wrap(
              spacing: space.space2,
              children: [
                for (final m in _meals)
                  ChoiceChip(
                    label: Text(
                      _mealLabel(m),
                      style: text.caption.copyWith(
                        color: _meal == m ? colors.onBlock : colors.ink,
                      ),
                    ),
                    selected: _meal == m,
                    selectedColor: colors.food,
                    backgroundColor: colors.ground,
                    side: BorderSide(color: colors.hairline),
                    onSelected: (_) => setState(() => _meal = m),
                  ),
              ],
            ),
            SizedBox(height: space.space3),

            _field(
              key: const Key('food-kcal'),
              controller: _kcal,
              hint: 'Calories (kcal)',
              colors: colors,
              text: text,
              radius: radius,
              number: true,
            ),
            SizedBox(height: space.space3),

            // Optional macros.
            Row(
              children: [
                Expanded(
                  child: _field(
                    controller: _protein,
                    hint: 'Protein g',
                    key: const Key('food-protein'),
                    colors: colors,
                    text: text,
                    radius: radius,
                    number: true,
                  ),
                ),
                SizedBox(width: space.space2),
                Expanded(
                  child: _field(
                    controller: _carbs,
                    hint: 'Carbs g',
                    key: const Key('food-carbs'),
                    colors: colors,
                    text: text,
                    radius: radius,
                    number: true,
                  ),
                ),
                SizedBox(width: space.space2),
                Expanded(
                  child: _field(
                    controller: _fat,
                    hint: 'Fat g',
                    key: const Key('food-fat'),
                    colors: colors,
                    text: text,
                    radius: radius,
                    number: true,
                  ),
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
                    color: colors.food,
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
  }) {
    return TextField(
      key: key,
      controller: controller,
      keyboardType: number
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      inputFormatters: number
          ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))]
          : null,
      style: text.body.copyWith(color: colors.ink),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: text.body.copyWith(color: colors.muted),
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
