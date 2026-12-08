import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/orbit_theme.dart';
import '../data/fuel_repository.dart';
import '../providers/fuel_providers.dart';

/// Bottom sheet for logging or editing one day's weigh-in.
///
/// Input is kg with one decimal ("72.4" -> 72400 g). Valid range
/// 20.0–300.0 kg. Saving again for the same day replaces the row
/// (UNIQUE(day) + insertOrReplace in the repository).
class WeightSheet extends ConsumerStatefulWidget {
  const WeightSheet({required this.day, this.existingGrams, super.key});

  /// 'YYYY-MM-DD' the weigh-in belongs to.
  final String day;

  /// Existing weigh-in in grams (edit mode prefill).
  final int? existingGrams;

  static Future<void> show(
    BuildContext context, {
    required String day,
    int? existingGrams,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.orbitColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => WeightSheet(day: day, existingGrams: existingGrams),
    );
  }

  @override
  ConsumerState<WeightSheet> createState() => _WeightSheetState();
}

class _WeightSheetState extends ConsumerState<WeightSheet> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    final g = widget.existingGrams;
    if (g != null) _controller.text = formatWeightKg(g);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final grams = parseWeightKg(_controller.text);
    if (grams == null) {
      setState(
        () => _error =
            'Enter a weight between ${minWeightKg.toStringAsFixed(0)} and '
            '${maxWeightKg.toStringAsFixed(0)} kg.',
      );
      return;
    }
    await ref
        .read(fuelRepositoryProvider)
        .upsertWeightEntry(day: widget.day, weightGrams: grams);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Padding(
      padding: EdgeInsets.only(
        left: space.space5,
        right: space.space5,
        top: space.space4,
        bottom: MediaQuery.of(context).viewInsets.bottom + space.space5,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Log weight', style: text.rowTitle.copyWith(color: colors.ink)),
          SizedBox(height: space.space1),
          Text(
            'Weigh in the morning, before eating — same scale, same spot.',
            style: text.caption.copyWith(color: colors.muted),
          ),
          SizedBox(height: space.space1),
          Text(widget.day, style: text.caption.copyWith(color: colors.muted)),
          SizedBox(height: space.space4),
          TextField(
            key: const Key('weight-kg'),
            controller: _controller,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
            ],
            autofocus: true,
            style: text.heroNumber.copyWith(color: colors.ink, fontSize: 32),
            decoration: InputDecoration(
              hintText: '72.4',
              hintStyle: text.heroNumber.copyWith(
                color: colors.muted,
                fontSize: 32,
              ),
              suffixText: 'kg',
              suffixStyle: text.body.copyWith(color: colors.muted),
              errorText: _error,
              filled: true,
              fillColor: colors.ground,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(radius.radiusMd),
                borderSide: BorderSide.none,
              ),
            ),
            onSubmitted: (_) => _save(),
          ),
          SizedBox(height: space.space4),
          Material(
            color: colors.food,
            borderRadius: BorderRadius.circular(radius.radiusMd),
            child: InkWell(
              onTap: _save,
              borderRadius: BorderRadius.circular(radius.radiusMd),
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: space.space3),
                child: Center(
                  child: Text(
                    'Save',
                    style: text.label.copyWith(color: colors.onBlock),
                  ),
                ),
              ),
            ),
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
    );
  }
}
