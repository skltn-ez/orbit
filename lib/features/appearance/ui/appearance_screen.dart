import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/motion/orbit_motion.dart';
import '../../../core/theme/orbit_palette.dart';
import '../../../core/theme/orbit_sizes.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/dash_strip.dart';
import '../../../core/widgets/orbit_card.dart';
import '../../../core/widgets/segmented_selector.dart';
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
        AppearanceState(
          presetId: 'mono',
          custom: OrbitPalette.mono,
        );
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
            const _GroupHeader('Theme'),
            SizedBox(height: space.space3),
            for (final preset in OrbitPalette.presets) ...[
              _ThemeCard(
                key: Key('theme-card-${preset.id}'),
                palette: preset,
                name: _presetNames[preset.id] ?? preset.name,
                description: _presetDescriptions[preset.id],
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
                            onTap: () =>
                                controller.selectDoneColour(entry.key),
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
              onSelected: (i) => controller.selectCorners(
                orbitCornersOptions[i],
              ),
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
          Text(
            'Preview',
            style: text.labelS.copyWith(color: colors.text2),
          ),
          SizedBox(height: space.space3),
          Container(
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
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                ),
              ),
              SizedBox(height: space.space1),
              Text(
                label,
                style: text.small.copyWith(color: colors.ink),
              ),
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

/// Swatch cell, check disc and done option sizes from the mock (no
/// `OrbitSizes` token covers them).
const double _swatchWidth = 14;
const double _swatchHeight = 28;
const double _checkDisc = 24;
const double _doneOptionHeight = 56;

/// One theme row: 4-cell swatch strip, name, copy and a check disc when
/// selected. Row surface and border come from the app theme; the swatch
/// cells show the theme's own colours.
class _ThemeCard extends StatelessWidget {
  const _ThemeCard({
    required this.palette,
    required this.name,
    required this.selected,
    required this.onTap,
    this.description,
    super.key,
  });

  final OrbitPalette palette;
  final String name;
  final String? description;
  final bool selected;
  final VoidCallback onTap;

  /// The four swatch cells. Mono shows its neutrals; the coloured themes
  /// show their four area colours.
  List<Color> get _swatches => palette.id == OrbitPalette.mono.id
      ? [palette.ground, palette.surface, palette.text2, palette.ink]
      : [palette.habit, palette.food, palette.money, palette.train];

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final text = context.orbitText;

    return Semantics(
      button: true,
      selected: selected,
      label: name,
      child: Material(
        color: colors.surface,
        shape: orbitShape(radius.card),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          customBorder: orbitShape(radius.card),
          child: AnimatedContainer(
            duration: OrbitMotion.of(context, OrbitMotion.quick),
            curve: OrbitMotion.curve,
            padding: EdgeInsets.symmetric(
              horizontal: space.space4,
              vertical: space.space3,
            ),
            decoration: ShapeDecoration(
              shape: orbitShape(
                radius.card,
                side: BorderSide(
                  color: selected ? colors.ink : colors.surface,
                  width: 1.5,
                ),
              ),
            ),
            child: Row(
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final (i, swatch) in _swatches.indexed) ...[
                      if (i > 0) SizedBox(width: space.space1),
                      Container(
                        width: _swatchWidth,
                        height: _swatchHeight,
                        decoration: ShapeDecoration(
                          color: swatch,
                          shape: orbitShape(radius.iconTile),
                        ),
                      ),
                    ],
                  ],
                ),
                SizedBox(width: space.space3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: text.rowTitle.copyWith(color: colors.ink),
                      ),
                      if (description != null) ...[
                        SizedBox(height: space.space1),
                        Text(
                          description!,
                          style: text.caption.copyWith(color: colors.text2),
                        ),
                      ],
                    ],
                  ),
                ),
                if (selected) ...[
                  SizedBox(width: space.space3),
                  Container(
                    width: _checkDisc,
                    height: _checkDisc,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: colors.ink,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      LucideIcons.check,
                      color: colors.onAccent,
                      size: OrbitSizes.iconSmall,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
