import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/motion/orbit_motion.dart';
import '../../../core/theme/orbit_palette.dart';
import '../../../core/theme/orbit_theme.dart';
import '../providers/appearance_providers.dart';
import 'custom_theme_sheet.dart';

/// Settings → Appearance. Pick a colour theme for the whole app; dark only.
class AppearanceScreen extends ConsumerWidget {
  const AppearanceScreen({super.key});

  Future<void> _openCustom(
    BuildContext context,
    WidgetRef ref,
    AppearanceState state,
  ) async {
    final controller = ref.read(appearanceControllerProvider);
    var palette = state.custom;
    if (!state.hasCustom) {
      // Custom starts as a copy of the currently selected preset.
      palette = OrbitPalette.blocks.copyFrom(state.palette);
      await controller.useCustom(palette);
    } else if (!state.isCustom) {
      await controller.selectCustom();
    }
    if (!context.mounted) return;
    final fromId = palette.customFrom ?? OrbitPalette.blocks.id;
    await showCustomThemeSheet(
      context,
      initial: palette,
      resetPresetName: OrbitPalette.byId(fromId)?.name ?? 'Blocks',
      resetPresetId: fromId,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final state =
        ref.watch(appearanceProvider).value ??
        const AppearanceState(
          presetId: 'blocks',
          custom: OrbitPalette.blocks,
        );
    final controller = ref.read(appearanceControllerProvider);

    return Scaffold(
      backgroundColor: colors.ground,
      appBar: AppBar(
        backgroundColor: colors.ground,
        foregroundColor: colors.ink,
        title: Text(
          'Appearance',
          style: text.screenTitle.copyWith(color: colors.ink),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.symmetric(
            horizontal: space.space5,
            vertical: space.space4,
          ),
          children: [
            Text(
              'Colour theme',
              style: text.label.copyWith(color: colors.muted),
            ),
            SizedBox(height: space.space3),
            for (final preset in OrbitPalette.presets) ...[
              _ThemeCard(
                key: Key('theme-card-${preset.id}'),
                palette: preset,
                name: preset.name,
                selected: state.presetId == preset.id,
                onTap: () => controller.selectPreset(preset.id),
              ),
              SizedBox(height: space.space3),
            ],
            _ThemeCard(
              key: const Key('theme-card-custom'),
              palette: state.custom,
              name: 'Custom',
              selected: state.isCustom,
              onTap: () => _openCustom(context, ref, state),
            ),
            SizedBox(height: space.space4),
            Text(
              'Dark only. Themes recolour the same blocks — habits, Fuel, '
              'Wallet, Plan and alerts keep their own colours.',
              style: text.caption.copyWith(color: colors.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _ThemeCard extends StatelessWidget {
  const _ThemeCard({
    required this.palette,
    required this.name,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final OrbitPalette palette;
  final String name;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final text = context.orbitText;
    final ring = selected ? palette.habit : palette.hairline;

    return Semantics(
      button: true,
      selected: selected,
      label: name,
      child: Material(
        color: palette.ground,
        borderRadius: BorderRadius.circular(radius.radiusLg),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(radius.radiusLg),
          child: AnimatedContainer(
            duration: OrbitMotion.of(context, OrbitMotion.quick),
            curve: OrbitMotion.curve,
            padding: EdgeInsets.all(space.space4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radius.radiusLg),
              border: Border.all(color: ring, width: selected ? 2 : 1),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        name,
                        style: text.rowTitle.copyWith(color: palette.ink),
                      ),
                    ),
                    if (selected)
                      Icon(LucideIcons.check, color: palette.habit, size: 20),
                  ],
                ),
                SizedBox(height: space.space3),
                Row(
                  children: [
                    for (var i = 0; i < OrbitPalette.blockRoles.length; i++) ...[
                      if (i > 0) SizedBox(width: space.space2),
                      Container(
                        width: OrbitPalette.blockRoles[i] == 'habit' ? 34 : 14,
                        height: 14,
                        decoration: BoxDecoration(
                          color: palette.colorFor(
                            OrbitPalette.blockRoles[i],
                          ),
                          borderRadius: BorderRadius.circular(7),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
