import 'package:flutter/material.dart';

import 'orbit_colors.dart';
import 'orbit_palette.dart';
import 'orbit_radius.dart';
import 'orbit_space.dart';
import 'orbit_text.dart';

/// Builds the Orbit theme (dark only) from the token extensions and the
/// current [OrbitPalette]. Features read colours, text styles, spacing and
/// radii through these extensions — never hard-code them.
///
/// [doneColour] overrides the palette's own done colour (the
/// `theme.doneColour` setting: white/mint/amber/sky, resolved by the caller).
/// [softCorners] swaps [OrbitRadius.standard] for [OrbitRadius.soft], which
/// multiplies only the redesign radius tokens by 1.6.
ThemeData buildOrbitTheme([
  OrbitPalette? palette,
  Color? doneColour,
  bool softCorners = false,
]) {
  final colors = OrbitColors.fromPalette(
    palette ?? OrbitPalette.mono,
    done: doneColour,
  );
  final text = OrbitText.standard;
  const space = OrbitSpace.standard;
  final radius = softCorners ? OrbitRadius.soft : OrbitRadius.standard;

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

/// The four selectable done colours for the `theme.doneColour` setting.
const Map<String, Color> orbitDoneColours = {
  'white': Color(0xFFF4F4F5),
  'mint': Color(0xFF7EE0B5),
  'amber': Color(0xFFF5C26B),
  'sky': Color(0xFF8CC8FF),
};

/// The Orbit squircle shape for cards, tiles, pills and buttons. Features
/// never build corner shapes by hand — always go through this helper (or
/// [orbitSheetShape] for bottom sheets) so the superellipse stays consistent.
RoundedSuperellipseBorder orbitShape(double radius, {BorderSide? side}) {
  return RoundedSuperellipseBorder(
    side: side ?? BorderSide.none,
    borderRadius: BorderRadius.circular(radius),
  );
}

/// The top-corner-only squircle used by bottom sheets (`sheet-top` radius).
RoundedSuperellipseBorder orbitSheetShape(double radius, {BorderSide? side}) {
  return RoundedSuperellipseBorder(
    side: side ?? BorderSide.none,
    borderRadius: BorderRadius.vertical(top: Radius.circular(radius)),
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
