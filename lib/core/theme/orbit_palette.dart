import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// A complete Orbit colour palette — one value for every colour the app
/// draws. [OrbitColors] is built from a palette, and Appearance swaps the
/// whole palette at runtime.
///
/// Themes recolour the Blocks tokens; colour still means ownership: habits
/// stay the accent, food the Fuel colour, money the Wallet colour, train the
/// Plan colour and alert the coral warning colour. Dark only — v1 has no
/// light mode.
///
/// A preset only needs its base picks. [OrbitPalette.derived] computes the
/// rest so a custom theme is eight picks, not twenty-three:
/// - `surfaceNav` = ground blended 75% toward surface
/// - `hairline` = surface blended 4% toward ink
/// - `habitMid` = habit blended 35% toward ground
/// - `habitLow` = habit blended 60% toward ground
/// - `blockTrack` = onBlock at 18% alpha
/// - `surface2` = surface blended 6% toward ink
/// - `line` = hairline
/// - `sheet` = ground blended 50% toward surface
/// - `sheetEdge` = `navEdge` = surface2
/// - `text2` = `text3` = muted
/// - `disabled` = muted blended 50% toward ground
/// - `keypad` = surface blended 10% toward ink
/// - `accent` = ink, `onAccent` = ground, `done` = habit
@immutable
class OrbitPalette {
  const OrbitPalette({
    required this.id,
    required this.name,
    required this.ground,
    required this.surface,
    required this.surfaceNav,
    required this.hairline,
    required this.ink,
    required this.muted,
    required this.onBlock,
    required this.habit,
    required this.habitMid,
    required this.habitLow,
    required this.food,
    required this.money,
    required this.train,
    required this.alert,
    required this.blockTrack,
    required this.surface2,
    required this.line,
    required this.sheet,
    required this.sheetEdge,
    required this.navEdge,
    required this.text2,
    required this.text3,
    required this.disabled,
    required this.keypad,
    required this.accent,
    required this.onAccent,
    required this.done,
    required this.quoteRule,
    required this.quoteText,
    this.customFrom,
    this.flatBlocks = false,
  });

  /// Builds a palette from the base picks and derives the rest.
  factory OrbitPalette.derived({
    required String id,
    required String name,
    required Color ground,
    required Color surface,
    required Color ink,
    required Color muted,
    required Color onBlock,
    required Color habit,
    required Color food,
    required Color money,
    required Color train,
    required Color alert,
    Color? surfaceNav,
    Color? hairline,
    Color? habitMid,
    Color? habitLow,
    Color? surface2,
    Color? line,
    Color? sheet,
    Color? sheetEdge,
    Color? navEdge,
    Color? text2,
    Color? text3,
    Color? disabled,
    Color? keypad,
    Color? accent,
    Color? onAccent,
    Color? done,
    Color? quoteRule,
    Color? quoteText,
    String? customFrom,
    bool flatBlocks = false,
  }) {
    final resolvedSurfaceNav = surfaceNav ?? blend(ground, surface, 0.75);
    final resolvedHairline = hairline ?? blend(surface, ink, 0.04);
    final resolvedSurface2 = surface2 ?? blend(surface, ink, 0.06);
    final resolvedDone = done ?? habit;
    return OrbitPalette(
      id: id,
      name: name,
      ground: ground,
      surface: surface,
      surfaceNav: resolvedSurfaceNav,
      hairline: resolvedHairline,
      ink: ink,
      muted: muted,
      onBlock: onBlock,
      habit: habit,
      habitMid: habitMid ?? blend(resolvedDone, ground, 0.35),
      habitLow: habitLow ?? blend(resolvedDone, ground, 0.60),
      food: food,
      money: money,
      train: train,
      alert: alert,
      blockTrack: onBlock.withValues(alpha: 0.18),
      surface2: resolvedSurface2,
      line: line ?? resolvedHairline,
      sheet: sheet ?? blend(ground, surface, 0.5),
      sheetEdge: sheetEdge ?? resolvedSurface2,
      navEdge: navEdge ?? resolvedSurface2,
      text2: text2 ?? muted,
      text3: text3 ?? muted,
      disabled: disabled ?? blend(muted, ground, 0.5),
      keypad: keypad ?? blend(surface, ink, 0.10),
      accent: accent ?? ink,
      onAccent: onAccent ?? ground,
      done: resolvedDone,
      quoteRule: quoteRule ?? blend(surface, ink, 0.10),
      quoteText: quoteText ?? blend(ink, ground, 0.10),
      customFrom: customFrom,
      flatBlocks: flatBlocks,
    );
  }

  /// Stable id stored in `app_settings` under `theme.preset`.
  final String id;

  /// Display name on the Appearance screen.
  final String name;

  final Color ground;
  final Color surface;
  final Color surfaceNav;
  final Color hairline;
  final Color ink;
  final Color muted;
  final Color onBlock;
  final Color habit;
  final Color habitMid;
  final Color habitLow;
  final Color food;
  final Color money;
  final Color train;
  final Color alert;
  final Color blockTrack;

  /// Inner tiles, segmented-control track, chips on cards.
  final Color surface2;

  /// Separators, input borders, empty strip cells.
  final Color line;

  /// Bottom-sheet fill.
  final Color sheet;

  /// Bottom-sheet top border.
  final Color sheetEdge;

  /// Floating nav pill border.
  final Color navEdge;

  /// Secondary text (hints, captions).
  final Color text2;

  /// Tertiary text (labels, axis) — never darker than this for contrast.
  final Color text3;

  /// Disabled controls and placeholder text.
  final Color disabled;

  /// Calculator keypad operator keys (Wallet add-transaction sheet).
  final Color keypad;

  /// Accent fill (FAB, selected segments, primary buttons).
  final Color accent;

  /// Text and icons on [accent].
  final Color onAccent;

  /// The theme's own done colour; the `theme.doneColour` setting overrides it.
  final Color done;

  /// 2px left rule on the Today quote.
  final Color quoteRule;

  /// Text of the Today quote.
  final Color quoteText;

  /// Done at 45% alpha — partial progress, half-done strip cells.
  Color get donePartial => done.withValues(alpha: 0.45);

  /// For a custom palette: the preset its picks were copied from. Null for
  /// built-in presets.
  final String? customFrom;

  /// True only for Mono and Mono OLED: area blocks (habit, food, money, train) paint as
  /// `surface` with `ink` text, so no white block shows on a tab that is not
  /// restyled yet. Alert keeps its coral fill. Never stored in custom JSON.
  final bool flatBlocks;

  /// Mono — the default. Near-black greys only: no area colours, every block
  /// role is `ink` and `done` is white (the `theme.doneColour` setting can
  /// swap it for mint, amber or sky).
  static final OrbitPalette mono = OrbitPalette.derived(
    id: 'mono',
    name: 'Mono',
    ground: const Color(0xFF121214),
    surface: const Color(0xFF1E1E22),
    ink: const Color(0xFFF4F4F5),
    muted: const Color(0xFFA1A1AA),
    onBlock: const Color(0xFF141416),
    habit: const Color(0xFFF4F4F5),
    food: const Color(0xFFF4F4F5),
    money: const Color(0xFFF4F4F5),
    train: const Color(0xFFF4F4F5),
    alert: const Color(0xFFFF8A7A),
    surfaceNav: const Color(0xFF1B1B1F),
    hairline: const Color(0xFF2A2A30),
    surface2: const Color(0xFF26262B),
    sheet: const Color(0xFF17171A),
    text3: const Color(0xFF8B8B93),
    disabled: const Color(0xFF52525B),
    keypad: const Color(0xFF2E2E34),
    onAccent: const Color(0xFF141416),
    quoteRule: const Color(0xFF3A3A42),
    quoteText: const Color(0xFFD4D4D8),
    flatBlocks: true,
  );

  /// Mono OLED — Mono on true black, so an OLED panel turns the ground pixels
  /// off. Cards, tiles and sheets step up in small greys to stay visible;
  /// ink, hints, alert and the done colour are the same as Mono.
  static final OrbitPalette monoOled = OrbitPalette.derived(
    id: 'mono-oled',
    name: 'Mono OLED',
    ground: const Color(0xFF000000),
    surface: const Color(0xFF141416),
    ink: const Color(0xFFF4F4F5),
    muted: const Color(0xFFA1A1AA),
    onBlock: const Color(0xFF000000),
    habit: const Color(0xFFF4F4F5),
    food: const Color(0xFFF4F4F5),
    money: const Color(0xFFF4F4F5),
    train: const Color(0xFFF4F4F5),
    alert: const Color(0xFFFF8A7A),
    surfaceNav: const Color(0xFF0E0E10),
    hairline: const Color(0xFF26262B),
    surface2: const Color(0xFF1F1F23),
    sheet: const Color(0xFF0C0C0E),
    navEdge: const Color(0xFF26262B),
    sheetEdge: const Color(0xFF26262B),
    text3: const Color(0xFF8B8B93),
    disabled: const Color(0xFF52525B),
    keypad: const Color(0xFF28282D),
    quoteRule: const Color(0xFF3A3A42),
    quoteText: const Color(0xFFD4D4D8),
    flatBlocks: true,
  );

  /// Blocks — the original colourful look, exactly the values in
  /// `docs/design/tokens.json` before the Mono redesign.
  static final OrbitPalette blocks = OrbitPalette.derived(
    id: 'blocks',
    name: 'Blocks',
    ground: const Color(0xFF121214),
    surface: const Color(0xFF1E1E22),
    ink: const Color(0xFFF4F4F5),
    muted: const Color(0xFFA1A1AA),
    onBlock: const Color(0xFF141416),
    habit: const Color(0xFFC4B5FD),
    food: const Color(0xFFFDE68A),
    money: const Color(0xFF86EFAC),
    train: const Color(0xFF93C5FD),
    alert: const Color(0xFFFCA5A5),
    surfaceNav: const Color(0xFF1B1B1F),
    hairline: const Color(0xFF26262B),
    habitMid: const Color(0xFF8B7BD0),
    habitLow: const Color(0xFF5B4E8A),
  );

  /// Catppuccin Mocha (MIT, Copyright (c) 2021 Catppuccin).
  static final OrbitPalette catppuccin = OrbitPalette.derived(
    id: 'catppuccin',
    name: 'Catppuccin',
    ground: const Color(0xFF11111B), // crust
    surface: const Color(0xFF1E1E2E), // base
    ink: const Color(0xFFCDD6F4), // text
    muted: const Color(0xFFA6ADC8), // subtext0
    onBlock: const Color(0xFF11111B), // crust — the darkest base
    habit: const Color(0xFFCBA6F7), // mauve
    food: const Color(0xFFF9E2AF), // yellow
    money: const Color(0xFFA6E3A1), // green
    train: const Color(0xFF89B4FA), // blue
    alert: const Color(0xFFF38BA8), // red
  );

  /// Tokyo Night (MIT, Copyright (c) 2018-present Enkia).
  static final OrbitPalette tokyoNight = OrbitPalette.derived(
    id: 'tokyo-night',
    name: 'Tokyo Night',
    ground: const Color(0xFF16161E), // bg_dark
    surface: const Color(0xFF1A1B26), // bg
    ink: const Color(0xFFC0CAF5), // fg
    muted: const Color(0xFFA9B1D6), // fg_dark
    onBlock: const Color(0xFF16161E),
    habit: const Color(0xFFBB9AF7), // purple
    food: const Color(0xFFE0AF68), // yellow
    money: const Color(0xFF9ECE6A), // green
    train: const Color(0xFF7AA2F7), // blue
    alert: const Color(0xFFF7768E), // red
  );

  /// Nord (MIT, Copyright (c) 2016-present Sven Greb). The published
  /// `nord11` red and `nord15` purple fail 4.5:1 on `nord0`, so both are
  /// lightened minimally (see `docs/phase9/SPEC.md`).
  static final OrbitPalette nord = OrbitPalette.derived(
    id: 'nord',
    name: 'Nord',
    ground: const Color(0xFF2E3440), // nord0
    surface: const Color(0xFF3B4252), // nord1
    ink: const Color(0xFFECEFF4), // nord6
    muted: const Color(0xFFD8DEE9), // nord4
    onBlock: const Color(0xFF2E3440), // nord0 — the darkest base
    habit: const Color(0xFFBC96B5), // nord15, lightened from #B48EAD
    food: const Color(0xFFEBCB8B), // nord13
    money: const Color(0xFFA3BE8C), // nord14
    train: const Color(0xFF88C0D0), // nord8
    alert: const Color(0xFFDB868D), // nord11, lightened from #BF616A
  );

  /// Gruvbox dark (MIT, Copyright (c) Pavel Pertsev). The published
  /// `bright_red` #FB4934 is lightened minimally to pass 4.5:1 on `bg0`.
  static final OrbitPalette gruvbox = OrbitPalette.derived(
    id: 'gruvbox',
    name: 'Gruvbox',
    ground: const Color(0xFF282828), // bg0
    surface: const Color(0xFF3C3836), // bg1
    ink: const Color(0xFFEBDBB2), // fg1
    muted: const Color(0xFFBDAE93), // fg3
    onBlock: const Color(0xFF282828), // bg0 — the darkest base
    habit: const Color(0xFFD3869B), // purple
    food: const Color(0xFFFABD2F), // bright yellow
    money: const Color(0xFFB8BB26), // bright green
    train: const Color(0xFF83A598), // blue
    alert: const Color(0xFFFB5F4A), // bright red, lightened from #FB4934
  );

  /// All built-in presets, in Appearance-screen order. Mono is the default
  /// and comes first.
  static final List<OrbitPalette> presets = [
    mono,
    monoOled,
    blocks,
    catppuccin,
    tokyoNight,
    nord,
    gruvbox,
  ];

  /// The preset with [id], or null when it is unknown (including 'custom').
  static OrbitPalette? byId(String id) {
    for (final preset in presets) {
      if (preset.id == id) return preset;
    }
    return null;
  }

  /// The eight colours a custom theme stores.
  static const List<String> customKeys = [
    'ground',
    'surface',
    'ink',
    'habit',
    'food',
    'money',
    'train',
    'alert',
  ];

  /// Builds the custom palette from the eight picks. Derived colours follow
  /// [OrbitPalette.derived]; `muted` is ink blended 30% toward ground and
  /// `onBlock` is the darkest of ground and surface.
  static OrbitPalette custom({
    required Color ground,
    required Color surface,
    required Color ink,
    required Color habit,
    required Color food,
    required Color money,
    required Color train,
    required Color alert,
    String? from,
  }) {
    final onBlock = relativeLuminance(ground) <= relativeLuminance(surface)
        ? ground
        : surface;
    return OrbitPalette.derived(
      id: 'custom',
      name: 'Custom',
      ground: ground,
      surface: surface,
      ink: ink,
      muted: blend(ink, ground, 0.30),
      onBlock: onBlock,
      habit: habit,
      food: food,
      money: money,
      train: train,
      alert: alert,
      customFrom: from,
    );
  }

  /// A copy of [source] with different base picks, keeping the derived
  /// colours consistent.
  OrbitPalette copyFrom(OrbitPalette source) => custom(
    ground: source.ground,
    surface: source.surface,
    ink: source.ink,
    habit: source.habit,
    food: source.food,
    money: source.money,
    train: source.train,
    alert: source.alert,
    from: source.id,
  );

  /// A copy with one role replaced. [role] is one of [customKeys].
  OrbitPalette withRole(String role, Color color) {
    Color pick(String key, Color current) => key == role ? color : current;
    return custom(
      ground: pick('ground', ground),
      surface: pick('surface', surface),
      ink: pick('ink', ink),
      habit: pick('habit', habit),
      food: pick('food', food),
      money: pick('money', money),
      train: pick('train', train),
      alert: pick('alert', alert),
      from: customFrom,
    );
  }

  /// The colour for [role] (one of [customKeys]).
  Color colorFor(String role) => switch (role) {
    'ground' => ground,
    'surface' => surface,
    'ink' => ink,
    'habit' => habit,
    'food' => food,
    'money' => money,
    'train' => train,
    'alert' => alert,
    _ => throw ArgumentError.value(role, 'role'),
  };

  /// Serialises the eight picks (plus the preset they came from) to the JSON
  /// stored under `theme.custom`.
  String toJson() => jsonEncode({
    for (final key in customKeys) key: colorToHex(colorFor(key)),
    if (customFrom != null) 'from': customFrom,
  });

  /// Parses `theme.custom` JSON. Returns null on any invalid or missing
  /// value, so the caller can fall back to Mono.
  static OrbitPalette? fromJson(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      Color need(String key) {
        final value = decoded[key];
        if (value is! String) throw const FormatException('missing colour');
        final color = parseHexColor(value);
        if (color == null) throw const FormatException('bad colour');
        return color;
      }

      final from = decoded['from'];
      return custom(
        ground: need('ground'),
        surface: need('surface'),
        ink: need('ink'),
        habit: need('habit'),
        food: need('food'),
        money: need('money'),
        train: need('train'),
        alert: need('alert'),
        from: from is String ? from : null,
      );
    } on Object {
      return null;
    }
  }

  /// Ground/surface/ink/muted are the neutral roles; the rest are blocks.
  static const List<String> blockRoles = [
    'habit',
    'food',
    'money',
    'train',
    'alert',
  ];

  /// WCAG contrast checks a palette must pass.
  bool get passesContrast =>
      blockRoles.every(
        (role) => contrastRatio(onBlock, colorFor(role)) >= 4.5,
      ) &&
      contrastRatio(ink, ground) >= 4.5 &&
      contrastRatio(ink, surface) >= 4.5 &&
      contrastRatio(muted, ground) >= 4.5 &&
      contrastRatio(muted, surface) >= 4.5 &&
      contrastRatio(text3, ground) >= 4.5 &&
      contrastRatio(text3, surface) >= 4.5;

  /// Roles whose text would be hard to read. 'ground' and 'surface' carry
  /// `ink`; 'ink' is checked against ground; every block role carries
  /// `onBlock`. Used by the custom theme's live check.
  List<String> contrastFailures() {
    final failures = <String>[];
    if (contrastRatio(ink, ground) < 4.5) failures.add('ground');
    if (contrastRatio(ink, surface) < 4.5) failures.add('surface');
    if (contrastRatio(ink, ground) < 4.5) failures.add('ink');
    for (final role in blockRoles) {
      if (contrastRatio(onBlock, colorFor(role)) < 4.5) failures.add(role);
    }
    return failures;
  }

  /// Value equality over every field: `orbitPaletteProvider` must not
  /// re-emit (and re-animate the theme) when a settings write produces the
  /// same colours.
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is OrbitPalette &&
          other.id == id &&
          other.name == name &&
          other.ground == ground &&
          other.surface == surface &&
          other.surfaceNav == surfaceNav &&
          other.hairline == hairline &&
          other.ink == ink &&
          other.muted == muted &&
          other.onBlock == onBlock &&
          other.habit == habit &&
          other.habitMid == habitMid &&
          other.habitLow == habitLow &&
          other.food == food &&
          other.money == money &&
          other.train == train &&
          other.alert == alert &&
          other.blockTrack == blockTrack &&
          other.surface2 == surface2 &&
          other.line == line &&
          other.sheet == sheet &&
          other.sheetEdge == sheetEdge &&
          other.navEdge == navEdge &&
          other.text2 == text2 &&
          other.text3 == text3 &&
          other.disabled == disabled &&
          other.keypad == keypad &&
          other.accent == accent &&
          other.onAccent == onAccent &&
          other.done == done &&
          other.quoteRule == quoteRule &&
          other.quoteText == quoteText &&
          other.customFrom == customFrom &&
          other.flatBlocks == flatBlocks;

  @override
  int get hashCode => Object.hashAll([
    id,
    name,
    ground,
    surface,
    surfaceNav,
    hairline,
    ink,
    muted,
    onBlock,
    habit,
    habitMid,
    habitLow,
    food,
    money,
    train,
    alert,
    blockTrack,
    surface2,
    line,
    sheet,
    sheetEdge,
    navEdge,
    text2,
    text3,
    disabled,
    keypad,
    accent,
    onAccent,
    done,
    quoteRule,
    quoteText,
    customFrom,
    flatBlocks,
  ]);

  /// Linear blend of two colours; [t] = 0 keeps [a], 1 keeps [b].
  static Color blend(Color a, Color b, double t) => Color.lerp(a, b, t)!;
}

/// WCAG 2 relative luminance (0 = black, 1 = white).
double relativeLuminance(Color color) {
  double channel(double value) => value <= 0.03928
      ? value / 12.92
      : math.pow((value + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * channel(color.r) +
      0.7152 * channel(color.g) +
      0.0722 * channel(color.b);
}

/// WCAG contrast ratio of two colours (1..21). Order does not matter.
double contrastRatio(Color a, Color b) {
  final la = relativeLuminance(a);
  final lb = relativeLuminance(b);
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

/// `#RRGGBB` for a colour (alpha is dropped — every pick is opaque).
String colorToHex(Color color) {
  final rgb = color.toARGB32() & 0xFFFFFF;
  return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
}

/// Parses `#RRGGBB` or `RRGGBB`; returns null when it is not six hex digits.
Color? parseHexColor(String input) {
  final match = RegExp(r'^#?([0-9a-fA-F]{6})$').firstMatch(input.trim());
  if (match == null) return null;
  return Color(0xFF000000 | int.parse(match.group(1)!, radix: 16));
}
