import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/orbit_theme.dart';
import '../../profile/data/profile_repository.dart';

/// Bottom sheet for setting/clearing the daily calorie target.
///
/// Writes the single-row profile — existing fields (name, height,
/// birthYear, proteinTargetG) are read first and passed through so they
/// are not wiped (saveProfile replaces the whole row).
class KcalTargetSheet extends ConsumerStatefulWidget {
  const KcalTargetSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.orbitColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => const KcalTargetSheet(),
    );
  }

  @override
  ConsumerState<KcalTargetSheet> createState() => _KcalTargetSheetState();
}

class _KcalTargetSheetState extends ConsumerState<KcalTargetSheet> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    // Prefill asynchronously once the profile loads.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final p = await ref.read(profileRepositoryProvider).getProfile();
      if (mounted && p?.kcalTarget != null) {
        _controller.text = p!.kcalTarget.toString();
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final t = _controller.text.trim();
    int? kcal;
    if (t.isNotEmpty) {
      kcal = int.tryParse(t);
      if (kcal == null || kcal < 1 || kcal > 5000) {
        setState(() => _error = 'Enter a whole number 1–5000, or leave empty.');
        return;
      }
    }
    final repo = ref.read(profileRepositoryProvider);
    final p = await repo.getProfile();
    await repo.saveProfile(
      name: p?.name,
      heightCm: p?.heightCm,
      birthYear: p?.birthYear,
      kcalTarget: kcal,
      proteinTargetG: p?.proteinTargetG,
    );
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
          Text(
            'Daily calorie target',
            style: text.rowTitle.copyWith(color: colors.ink),
          ),
          SizedBox(height: space.space1),
          Text(
            'Leave empty for no target.',
            style: text.caption.copyWith(color: colors.muted),
          ),
          SizedBox(height: space.space4),
          TextField(
            key: const Key('kcal-target'),
            controller: _controller,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            autofocus: true,
            style: text.body.copyWith(color: colors.ink),
            decoration: InputDecoration(
              hintText: '2000',
              hintStyle: text.body.copyWith(color: colors.muted),
              suffixText: 'kcal',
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
