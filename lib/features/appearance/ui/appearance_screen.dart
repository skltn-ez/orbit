import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/theme/orbit_colors.dart';
import '../../../core/theme/orbit_palette.dart';
import '../../../core/theme/orbit_sizes.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/dash_strip.dart';
import '../../../core/widgets/orbit_card.dart';
import '../../../core/widgets/segmented_selector.dart';
import '../../../core/widgets/settings_row.dart';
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
      palette = OrbitPalette.mono.copyFrom(state.palette);
      await controller.useCustom(palette);
    } else if (!state.isCustom) {
      await controller.selectCustom();
    }
    if (!context.mounted) return;
    final fromId = palette.customFrom ?? OrbitPalette.mono.id;
    await showCustomThemeSheet(
      context,
      initial: palette,
      resetPresetName: OrbitPalette.byId(fromId)?.name ?? 'Mono',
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
        AppearanceState(presetId: 'mono', custom: OrbitPalette.mono);
    final controller = ref.read(appearanceControllerProvider);
    // The done colour actually in effect: the setting, or the theme's own
    // default when the key is absent.
    final doneColor = state.doneColour == null
        ? state.palette.done
        : orbitDoneColours[state.doneColour];

    return Scaffold(
      backgroundColor: colors.ground,
      appBar: AppBar(
        backgroundColor: colors.ground,
        foregroundColor: colors.ink,
        title: Text(
          'Appearance',
          style: text.pageTitle.copyWith(color: colors.ink),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.symmetric(
            horizontal: space.space5,
            vertical: space.space4,
          ),
          children: [
            const _LivePreview(),
            SizedBox(height: space.space5),
            SettingsRowGroup(
              title: 'Theme',
              rows: [
                for (final preset in OrbitPalette.presets)
                  SettingsRow(
                    key: Key('theme-card-${preset.id}'),
                    icon: LucideIcons.palette,
                    iconTileChild: _ThemeSwatches(
                      colors: preset.id == OrbitPalette.mono.id
                          ? [
                              preset.ground,
                              preset.surface,
                              preset.text2,
                              preset.ink,
                            ]
                          : [
                              preset.habit,
                              preset.food,
                              preset.money,
                              preset.train,
                            ],
                    ),
                    title: _presetNames[preset.id] ?? preset.name,
                    subtitle: _presetDescriptions[preset.id]!,
                    trailing: state.presetId == preset.id
                        ? _SelectedThemeIndicator(color: colors)
                        : null,
                    selected: state.presetId == preset.id,
                    onTap: () => controller.selectPreset(preset.id),
                  ),
                SettingsRow(
                  key: const Key('theme-card-custom'),
                  icon: LucideIcons.palette,
                  iconTileChild: _ThemeSwatches(
                    colors: state.custom.id == OrbitPalette.mono.id
                        ? [
                            state.custom.ground,
                            state.custom.surface,
                            state.custom.text2,
                            state.custom.ink,
                          ]
                        : [
                            state.custom.habit,
                            state.custom.food,
                            state.custom.money,
                            state.custom.train,
                          ],
                  ),
                  title: 'Custom',
                  subtitle: 'Your own colours',
                  trailing: state.isCustom
                      ? _SelectedThemeIndicator(color: colors)
                      : null,
                  selected: state.isCustom,
                  onTap: () => _openCustom(context, ref, state),
                ),
              ],
            ),
            SizedBox(height: space.space5),
            const _GroupHeader('Done colour'),
            SizedBox(height: space.space3),
            OrbitCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Used only for done ticks, streaks and the ring. '
                    'Everything else stays on the theme.',
                    style: text.caption.copyWith(color: colors.muted),
                  ),
                  SizedBox(height: space.space3),
                  Row(
                    children: [
                      for (final entry in orbitDoneColours.entries) ...[
                        if (entry.key != orbitDoneColours.keys.first)
                          SizedBox(width: space.space2),
                        Expanded(
                          child: _DoneSwatch(
                            key: Key('done-colour-${entry.key}'),
                            name: entry.key,
                            // White is the theme's text colour, as in the mock.
                            color: entry.key == 'white'
                                ? colors.ink
                                : entry.value,
                            selected: entry.value == doneColor,
                            onTap: () => controller.selectDoneColour(entry.key),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            SizedBox(height: space.space5),
            const _GroupHeader('Corners'),
            SizedBox(height: space.space3),
            SegmentedSelector(
              key: const Key('corners-selector'),
              segments: const [
                OrbitSegment(label: 'Tight'),
                OrbitSegment(label: 'Soft'),
              ],
              selectedIndex: state.corners == 'soft' ? 1 : 0,
              accentColor: colors.accent,
              onSelected: (i) =>
                  controller.selectCorners(orbitCornersOptions[i]),
            ),
          ],
        ),
      ),
    );
  }
}

/// Mini Today drawn with the theme in effect: a surface card with a habit
/// block (sun tile, title, dash strip) and the done tick disc. Reads the app
/// theme, so it changes with every pick (theme, done colour, corners).
class _LivePreview extends StatelessWidget {
  const _LivePreview();

  /// Fixed demo pattern from the Appearance mock.
  static const List<DashState> _states = [
    DashState.done,
    DashState.done,
    DashState.empty,
    DashState.done,
    DashState.partial,
    DashState.done,
    DashState.done,
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return OrbitCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Preview', style: text.labelS.copyWith(color: colors.text2)),
          SizedBox(height: space.space3),
          Container(
            key: const Key('preview-block'),
            padding: EdgeInsets.all(space.space3),
            decoration: ShapeDecoration(
              color: colors.surface2,
              shape: orbitShape(radius.card),
            ),
            child: Row(
              children: [
                Container(
                  width: OrbitSizes.controlCompact,
                  height: OrbitSizes.controlCompact,
                  alignment: Alignment.center,
                  decoration: ShapeDecoration(
                    color: colors.surface,
                    shape: orbitShape(radius.iconTile),
                  ),
                  child: Icon(
                    LucideIcons.sun,
                    color: colors.ink,
                    size: OrbitSizes.iconLarge,
                  ),
                ),
                SizedBox(width: space.space3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Morning Run',
                        style: text.rowTitle.copyWith(color: colors.ink),
                      ),
                      SizedBox(height: space.space2),
                      const DashStrip(states: _states, todayIndex: -1),
                    ],
                  ),
                ),
                SizedBox(width: space.space3),
                Container(
                  key: const Key('preview-tick'),
                  width: OrbitSizes.controlCompact,
                  height: OrbitSizes.controlCompact,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: colors.done,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    LucideIcons.check,
                    color: colors.onAccent,
                    size: OrbitSizes.iconLarge,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One done-colour swatch: a `surface2` tile with the colour dot and name;
/// the selected one gets an `ink` ring.
class _DoneSwatch extends StatelessWidget {
  const _DoneSwatch({
    required this.name,
    required this.color,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String name;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final label = name[0].toUpperCase() + name.substring(1);

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          // 56 minimum: grows at large text scale instead of overflowing.
          constraints: const BoxConstraints(minHeight: _doneOptionHeight),
          padding: EdgeInsets.symmetric(horizontal: space.space2),
          decoration: ShapeDecoration(
            color: colors.surface2,
            shape: orbitShape(
              radius.card,
              side: BorderSide(
                color: selected ? colors.ink : colors.surface2,
                width: 1.5,
              ),
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: OrbitSizes.iconMedium,
                height: OrbitSizes.iconMedium,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              SizedBox(height: space.space1),
              Text(label, style: text.small.copyWith(color: colors.ink)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Theme names and one-line copy, as in the Appearance mock. Custom has no
/// copy, so its row shows the name only.
const Map<String, String> _presetNames = {
  'mono': 'Mono',
  'blocks': 'Blocks',
  'catppuccin': 'Catppuccin Mocha',
  'tokyo-night': 'Tokyo Night',
  'nord': 'Nord',
  'gruvbox': 'Gruvbox',
};

const Map<String, String> _presetDescriptions = {
  'mono': 'Default. Greys and white, no area colours',
  'blocks': 'The old colourful look, area colours on',
  'catppuccin': 'Soft pastels',
  'tokyo-night': 'Cool blues',
  'nord': 'Arctic, muted',
  'gruvbox': 'Warm retro',
};

/// Section label: 11 px, heavy, letter-spaced, `text3`. Shown in capitals.
class _GroupHeader extends StatelessWidget {
  const _GroupHeader(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;

    return Text(
      label.toUpperCase(),
      style: text.small.copyWith(
        color: colors.text3,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.2,
      ),
    );
  }
}

const double _doneOptionHeight = 56;

class _ThemeSwatches extends StatelessWidget {
  const _ThemeSwatches({required this.colors});

  final List<Color> colors;

  @override
  Widget build(BuildContext context) {
    final space = context.orbitSpace;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, swatch) in colors.indexed) ...[
          if (i > 0) SizedBox(width: space.space1 * 0.5),
          Container(
            width: OrbitSizes.iconSmall / 2,
            height: OrbitSizes.iconLarge,
            decoration: BoxDecoration(
              color: swatch,
              borderRadius: BorderRadius.circular(space.space1 * 0.5),
            ),
          ),
        ],
      ],
    );
  }
}

class _SelectedThemeIndicator extends StatelessWidget {
  const _SelectedThemeIndicator({required this.color});

  final OrbitColors color;

  @override
  Widget build(BuildContext context) => Container(
    width: OrbitSizes.selectedIndicatorSize,
    height: OrbitSizes.selectedIndicatorSize,
    alignment: Alignment.center,
    decoration: BoxDecoration(color: color.ink, shape: BoxShape.circle),
    child: Icon(
      LucideIcons.check,
      color: color.onAccent,
      size: OrbitSizes.iconSmall,
    ),
  );
}
