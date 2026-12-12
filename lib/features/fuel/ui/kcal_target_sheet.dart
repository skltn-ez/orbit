import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/orbit_sizes.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/orbit_sheet.dart';
import '../../profile/data/profile_repository.dart';

/// Bottom sheet for setting/clearing the daily calorie target.
///
/// Writes the single-row profile — existing fields (name, height,
/// birthYear, proteinTargetG) are read first and passed through so they
/// are not wiped (saveProfile replaces the whole row).
class KcalTargetSheet extends ConsumerStatefulWidget {
  const KcalTargetSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showOrbitSheet<void>(
      context,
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
                  'Daily calorie target',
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
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Calories',
                  style: text.labelS.copyWith(color: colors.text2),
                ),
                SizedBox(height: space.space2),
                SizedBox(
                  height: OrbitSizes.bigFieldHeight,
                  child: TextField(
                    key: const Key('kcal-target'),
                    controller: _controller,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    autofocus: true,
                    textAlignVertical: TextAlignVertical.center,
                    style: text.blockNumber.copyWith(color: colors.ink),
                    decoration: InputDecoration(
                      hintText: '2000',
                      hintStyle: text.blockNumber.copyWith(color: colors.text2),
                      suffixText: 'kcal',
                      suffixStyle: text.label.copyWith(color: colors.text2),
                      errorText: _error,
                      isDense: true,
                      filled: true,
                      fillColor: colors.surface,
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: space.space4,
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
                    onSubmitted: (_) => _save(),
                  ),
                ),
                SizedBox(height: space.space2),
                Text(
                  'Leave empty for no target.',
                  textAlign: TextAlign.center,
                  style: text.caption.copyWith(color: colors.text3),
                ),
              ],
            ),
          ),
        ),

        // Footer: divider and the white Save CTA.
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
          child: Material(
            color: colors.accent,
            shape: orbitShape(radius.hero),
            child: InkWell(
              customBorder: orbitShape(radius.hero),
              onTap: _save,
              child: SizedBox(
                width: double.infinity,
                height: OrbitSizes.controlTall,
                child: Center(
                  child: Text(
                    'Save',
                    style: text.cardTitle.copyWith(
                      color: colors.onAccent,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
