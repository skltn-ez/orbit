import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/motion/orbit_motion.dart';
import '../../../core/theme/orbit_palette.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/orbit_sheet.dart';
import '../providers/appearance_providers.dart';

/// Human label and the picker swatches for one custom role.
const Map<String, String> customRoleLabels = {
  'ground': 'Background',
  'surface': 'Cards',
  'ink': 'Text',
  'habit': 'Habits',
  'food': 'Fuel',
  'money': 'Wallet',
  'train': 'Plan',
  'alert': 'Alerts',
};

/// Curated swatches for a role (about 24, dark-theme friendly).
List<Color> swatchesForRole(String role) {
  const neutrals = [
    '#121214', '#16161E', '#1A1B26', '#1E1E22', '#1E1E2E', '#242424',
    '#282828', '#2E3440', '#3B4252', '#3C3836', '#434C5E', '#4C566A',
    '#1F1F23', '#252528', '#2A2A2E', '#303036', '#35353B', '#3A3A40',
    '#404046', '#45454C', '#181A20', '#20222A', '#2A2D35', '#33363F',
  ];
  const text = [
    '#F4F4F5', '#ECEFF4', '#EBDBB2', '#CDD6F4', '#C0CAF5', '#D8DEE9',
    '#E5E9F0', '#FAFAFA', '#F5F5F5', '#E7E5E4', '#D6D3D1', '#A8A29E',
    '#FDE68A', '#C4B5FD', '#86EFAC', '#93C5FD', '#FCA5A5', '#FFFFFF',
    '#E2E8F0', '#CBD5E1', '#94A3B8', '#64748B', '#FFFBEB', '#FEF3C7',
  ];
  const habit = [
    '#C4B5FD', '#CBA6F7', '#BB9AF7', '#B48EAD', '#D3869B', '#A78BFA',
    '#8B5CF6', '#7C3AED', '#6D28D9', '#5B21B6', '#E9D5FF', '#DDD6FE',
    '#F3E8FF', '#9F7AEA', '#B794F4', '#805AD5', '#6B46C1', '#553C9A',
    '#44337A', '#2D1B4E', '#4C1D95', '#A855F7', '#9333EA', '#C084FC',
  ];
  const food = [
    '#FDE68A', '#F9E2AF', '#FABD2F', '#EBCB8B', '#E0AF68', '#FCD34D',
    '#FBBF24', '#F59E0B', '#D97706', '#B45309', '#FEF3C7', '#FFFBEB',
    '#FDE047', '#FACC15', '#EAB308', '#CA8A04', '#854D0E', '#713F12',
    '#FFE4A3', '#FFD166', '#F4C430', '#E6B800', '#C9A227', '#A67C00',
  ];
  const money = [
    '#86EFAC', '#A6E3A1', '#A3BE8C', '#9ECE6A', '#B8BB26', '#4ADE80',
    '#22C55E', '#16A34A', '#15803D', '#166534', '#D1FAE5', '#DCFCE7',
    '#BBF7D0', '#34D399', '#10B981', '#059669', '#047857', '#065F46',
    '#064E3B', '#A3E635', '#84CC16', '#65A30D', '#4D7C0F', '#3F6212',
  ];
  const train = [
    '#93C5FD', '#89B4FA', '#7AA2F7', '#88C0D0', '#83A598', '#60A5FA',
    '#3B82F6', '#2563EB', '#1D4ED8', '#1E40AF', '#DBEAFE', '#E0F2FE',
    '#BFDBFE', '#7DD3FC', '#38BDF8', '#0EA5E9', '#0284C7', '#0369A1',
    '#075985', '#0C4A6E', '#A5B4FC', '#6366F1', '#4F46E5', '#4338CA',
  ];
  const alert = [
    '#FCA5A5', '#F38BA8', '#F7768E', '#BF616A', '#FB4934', '#F87171',
    '#EF4444', '#DC2626', '#B91C1C', '#991B1B', '#FEE2E2', '#FECDD3',
    '#FBCFE8', '#FB7185', '#F43F5E', '#E11D48', '#BE123C', '#9F1239',
    '#881337', '#4C0519', '#FB5F4A', '#F97316', '#EA580C', '#C2410C',
  ];
  final hexes = switch (role) {
    'ground' || 'surface' => neutrals,
    'ink' => text,
    'habit' => habit,
    'food' => food,
    'money' => money,
    'train' => train,
    _ => alert,
  };
  return [for (final hex in hexes) parseHexColor(hex)!];
}

/// Opens the "Your colours" sheet. Saves through [controller].
Future<void> showCustomThemeSheet(
  BuildContext context, {
  required OrbitPalette initial,
  required String resetPresetName,
  String? resetPresetId,
}) {
  return showOrbitSheet<void>(
    context,
    builder: (context) => CustomThemeSheet(
      initial: initial,
      resetPresetName: resetPresetName,
      resetPresetId: resetPresetId,
    ),
  );
}

class CustomThemeSheet extends ConsumerStatefulWidget {
  const CustomThemeSheet({
    required this.initial,
    required this.resetPresetName,
    this.resetPresetId,
    super.key,
  });

  final OrbitPalette initial;
  final String resetPresetName;
  final String? resetPresetId;

  @override
  ConsumerState<CustomThemeSheet> createState() => _CustomThemeSheetState();
}

class _CustomThemeSheetState extends ConsumerState<CustomThemeSheet> {
  late OrbitPalette _palette = widget.initial;

  Future<void> _pick(String role) async {
    final picked = await showColorPickerSheet(
      context,
      roleLabel: customRoleLabels[role]!,
      current: _palette.colorFor(role),
      swatches: swatchesForRole(role),
    );
    if (picked == null || !mounted) return;
    setState(() => _palette = _palette.withRole(role, picked));
  }

  void _reset() {
    final preset =
        OrbitPalette.byId(widget.resetPresetId ?? '') ?? OrbitPalette.blocks;
    setState(() => _palette = OrbitPalette.blocks.copyFrom(preset));
  }

  Future<void> _save() async {
    await ref.read(appearanceControllerProvider).saveCustom(_palette);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final failures = _palette.contrastFailures();
    final canSave = failures.isEmpty;
    final insets = MediaQuery.viewInsetsOf(context).bottom;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: insets),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            space.space5,
            space.space4,
            space.space5,
            space.space5,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Your colours',
                style: text.screenTitle.copyWith(color: colors.ink),
              ),
              SizedBox(height: space.space2),
              Text(
                'Eight picks. Everything else is worked out for you.',
                style: text.body.copyWith(color: colors.muted),
              ),
              SizedBox(height: space.space4),
              for (final role in OrbitPalette.customKeys) ...[
                _ColourRow(
                  key: Key('custom-row-$role'),
                  label: customRoleLabels[role]!,
                  color: _palette.colorFor(role),
                  onTap: () => _pick(role),
                ),
                if (failures.contains(role))
                  Padding(
                    padding: EdgeInsets.only(
                      left: space.space1,
                      top: space.space1,
                    ),
                    child: Text(
                      'Text on ${customRoleLabels[role]!.toLowerCase()} '
                      'would be hard to read',
                      style: text.caption.copyWith(color: colors.alert),
                    ),
                  ),
                SizedBox(height: space.space2),
              ],
              SizedBox(height: space.space2),
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      key: const Key('custom-reset'),
                      onPressed: _reset,
                      child: Text(
                        'Reset to ${widget.resetPresetName}',
                        style: text.body.copyWith(color: colors.muted),
                      ),
                    ),
                  ),
                  SizedBox(width: space.space2),
                  FilledButton(
                    key: const Key('custom-save'),
                    onPressed: canSave ? _save : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: colors.habit,
                      foregroundColor: colors.onBlock,
                      disabledBackgroundColor: colors.hairline,
                      disabledForegroundColor: colors.muted,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(radius.radiusMd),
                      ),
                    ),
                    child: Text(
                      'Save',
                      style: text.label.copyWith(
                        color: canSave ? colors.onBlock : colors.muted,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ColourRow extends StatelessWidget {
  const _ColourRow({
    required this.label,
    required this.color,
    required this.onTap,
    super.key,
  });

  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(radius.radiusMd),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius.radiusMd),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: space.space3,
            vertical: space.space3,
          ),
          child: Row(
            children: [
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: Border.all(color: colors.hairline),
                ),
              ),
              SizedBox(width: space.space3),
              Expanded(
                child: Text(
                  label,
                  style: text.rowTitle.copyWith(color: colors.ink),
                ),
              ),
              Text(
                colorToHex(color),
                style: text.caption.copyWith(color: colors.muted),
              ),
              SizedBox(width: space.space2),
              Icon(LucideIcons.chevronRight, color: colors.muted, size: 18),
            ],
          ),
        ),
      ),
    );
  }
}

/// Opens the swatch + hex picker. Returns the chosen colour, or null.
Future<Color?> showColorPickerSheet(
  BuildContext context, {
  required String roleLabel,
  required Color current,
  required List<Color> swatches,
}) {
  return showOrbitSheet<Color>(
    context,
    builder: (context) => ColourPickerSheet(
      roleLabel: roleLabel,
      current: current,
      swatches: swatches,
    ),
  );
}

class ColourPickerSheet extends StatefulWidget {
  const ColourPickerSheet({
    required this.roleLabel,
    required this.current,
    required this.swatches,
    super.key,
  });

  final String roleLabel;
  final Color current;
  final List<Color> swatches;

  @override
  State<ColourPickerSheet> createState() => _ColourPickerSheetState();
}

class _ColourPickerSheetState extends State<ColourPickerSheet> {
  late final TextEditingController _hex = TextEditingController(
    text: colorToHex(widget.current),
  );
  Color? _selected;

  @override
  void initState() {
    super.initState();
    _selected = widget.current;
  }

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  void _selectSwatch(Color color) {
    setState(() {
      _selected = color;
      _hex.text = colorToHex(color);
    });
  }

  void _onHexChanged(String value) {
    setState(() => _selected = parseHexColor(value));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final insets = MediaQuery.viewInsetsOf(context).bottom;
    final valid = _selected != null;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: insets),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            space.space5,
            space.space4,
            space.space5,
            space.space5,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.roleLabel,
                style: text.rowTitle.copyWith(color: colors.ink),
              ),
              SizedBox(height: space.space3),
              Wrap(
                spacing: space.space2,
                runSpacing: space.space2,
                children: [
                  for (final color in widget.swatches)
                    GestureDetector(
                      onTap: () => _selectSwatch(color),
                      child: AnimatedContainer(
                        key: Key('swatch-${colorToHex(color)}'),
                        duration: OrbitMotion.of(
                          context,
                          OrbitMotion.press,
                        ),
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _selected == color
                                ? colors.ink
                                : colors.hairline,
                            width: _selected == color ? 2 : 1,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              SizedBox(height: space.space4),
              TextField(
                key: const Key('hex-field'),
                controller: _hex,
                onChanged: _onHexChanged,
                style: text.body.copyWith(color: colors.ink),
                decoration: InputDecoration(
                  labelText: '#RRGGBB',
                  labelStyle: text.caption.copyWith(color: colors.muted),
                  errorText: valid ? null : 'Use six hex digits, like #C4B5FD',
                  errorStyle: text.caption.copyWith(color: colors.alert),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(radius.radiusMd),
                    borderSide: BorderSide(color: colors.hairline),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(radius.radiusMd),
                    borderSide: BorderSide(color: colors.habit),
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(radius.radiusMd),
                  ),
                ),
              ),
              SizedBox(height: space.space4),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const Key('picker-apply'),
                  onPressed: valid
                      ? () => Navigator.of(context).pop(_selected)
                      : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: colors.habit,
                    foregroundColor: colors.onBlock,
                    disabledBackgroundColor: colors.hairline,
                    disabledForegroundColor: colors.muted,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(radius.radiusMd),
                    ),
                  ),
                  child: Text(
                    'Apply',
                    style: text.label.copyWith(
                      color: valid ? colors.onBlock : colors.muted,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
