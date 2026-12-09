import 'package:flutter/material.dart';

import 'orbit_colors.dart';
import 'orbit_palette.dart';
import 'orbit_radius.dart';
import 'orbit_space.dart';
import 'orbit_text.dart';

/// Builds the Orbit theme (dark only in v1) from the token extensions and
/// the current [OrbitPalette]. Features read colours, text styles, spacing
/// and radii through these extensions — never hard-code them.
ThemeData buildOrbitTheme([OrbitPalette palette = OrbitPalette.blocks]) {
  final colors = OrbitColors.fromPalette(palette);
  final text = OrbitText.standard;
  const space = OrbitSpace.standard;
  const radius = OrbitRadius.standard;

  final colorScheme = ColorScheme.dark(
    primary: colors.habit,
    onPrimary: colors.onBlock,
    secondary: colors.train,
    onSecondary: colors.onBlock,
    error: colors.alert,
    onError: colors.onBlock,
    surface: colors.surface,
    onSurface: colors.ink,
    surfaceContainerHighest: colors.surfaceNav,
    outline: colors.hairline,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: colors.ground,
    fontFamily: OrbitText.fontFamily,
    extensions: [colors, text, space, radius],
  );
}

/// Shortcut accessors for the Orbit token extensions.
extension OrbitThemeContext on BuildContext {
  OrbitColors get orbitColors =>
      Theme.of(this).extension<OrbitColors>() ?? OrbitColors.dark;

  OrbitText get orbitText =>
      Theme.of(this).extension<OrbitText>() ?? OrbitText.standard;

  OrbitSpace get orbitSpace =>
      Theme.of(this).extension<OrbitSpace>() ?? OrbitSpace.standard;

  OrbitRadius get orbitRadius =>
      Theme.of(this).extension<OrbitRadius>() ?? OrbitRadius.standard;
}
