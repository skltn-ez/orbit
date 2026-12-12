import 'package:flutter/material.dart';

import '../../features/habits/ui/habit_form_screen.dart' show habitIconFor;
import '../../features/wallet/ui/wallet_icons.dart' show walletIconFor;

/// True when [value] is exactly one emoji grapheme: no letters, digits or
/// whitespace, at most 16 UTF-16 units, and at least one pictographic rune.
///
/// Covers single emoji, skin-tone modifiers, ZWJ sequences
/// (family / profession), flags (two regional indicators), keycap sequences
/// (`1` + VS16 + U+20E3) and variation selectors. `package:characters` is not
/// a direct dependency, so this is a rune-range check: combining marks,
/// modifiers, ZWJ, variation selectors and tag characters are allowed
/// alongside the pictographic runes, but an ASCII digit is only allowed as a
/// keycap base (followed by U+20E3).
bool isEmojiGlyph(String value) {
  if (value.isEmpty) return false;
  if (value.length > 16) return false;

  final runes = value.runes.toList(growable: false);
  var sawPictograph = false;
  var sawBase = false;
  var keycapPending = false;

  for (var i = 0; i < runes.length; i++) {
    final rune = runes[i];
    final next = i + 1 < runes.length ? runes[i + 1] : null;
    final prev = i > 0 ? runes[i - 1] : null;

    if (_isRegionalIndicator(rune)) {
      // Flags are pairs; a lone regional indicator is not emoji.
      final paired =
          (next != null && _isRegionalIndicator(next)) ||
          (prev != null && _isRegionalIndicator(prev));
      if (!paired) return false;
      // A flag is exactly two regional indicators.
      if (prev != null && _isRegionalIndicator(prev)) continue;
      sawPictograph = true;
      sawBase = true;
      keycapPending = false;
      continue;
    }
    if (_isModifier(rune)) {
      // Skin tone: only valid directly after a base pictograph.
      if (!sawBase || prev == null || !_isPictograph(prev)) return false;
      continue;
    }
    if (_isVariationSelector(rune) || rune == 0x200D) {
      // Selector / zero-width joiner: only valid after a base.
      if (!sawBase) return false;
      continue;
    }
    if (_isPictograph(rune)) {
      // Two pictographs side by side (no ZWJ/modifier between) is two
      // glyphs, not one emoji.
      if (sawBase && prev != null && _isPictograph(prev)) return false;
      sawPictograph = true;
      sawBase = true;
      keycapPending = false;
      continue;
    }
    if (_isKeycapBase(rune)) {
      // Digits / # / * are only emoji as part of a keycap sequence.
      if (next == 0xFE0F || next == 0x20E3) {
        sawBase = true;
        keycapPending = true;
        continue;
      }
      return false;
    }
    if (rune == 0x20E3) {
      if (!keycapPending) return false;
      keycapPending = false;
      sawPictograph = true;
      keycapPending = false;
      continue;
    }
    if (_isTag(rune)) {
      // Subdivision flags: tag characters after a black flag.
      if (!sawBase) return false;
      continue;
    }
    return false;
  }

  return sawPictograph && !keycapPending;
}

bool _isPictograph(int rune) =>
    (rune >= 0x1F000 && rune <= 0x1FAFF) || // most emoji blocks
    (rune >= 0x2600 && rune <= 0x27BF) || // misc symbols / dingbats
    (rune >= 0x2300 && rune <= 0x23FF) || // watch, hourglass, etc.
    (rune >= 0x2B00 && rune <= 0x2BFF) || // arrows / stars
    rune == 0x00A9 || // (c)
    rune == 0x00AE || // (r)
    rune == 0x203C ||
    rune == 0x2049 ||
    rune == 0x2122 ||
    rune == 0x2139 ||
    (rune >= 0x2194 && rune <= 0x21AA) || // arrows
    (rune >= 0x25A0 && rune <= 0x25FF) || // geometric shapes
    rune == 0x3030 ||
    rune == 0x303D ||
    rune == 0x3297 ||
    rune == 0x3299;

bool _isRegionalIndicator(int rune) => rune >= 0x1F1E6 && rune <= 0x1F1FF;

bool _isModifier(int rune) => rune >= 0x1F3FB && rune <= 0x1F3FF;

bool _isVariationSelector(int rune) =>
    rune == 0xFE0E || rune == 0xFE0F || (rune >= 0xE0100 && rune <= 0xE01EF);

bool _isKeycapBase(int rune) =>
    (rune >= 0x30 && rune <= 0x39) || rune == 0x23 || rune == 0x2A;

bool _isTag(int rune) => rune >= 0xE0020 && rune <= 0xE007F;

/// The Lucide glyph for a stored icon name, looked up across the habit and
/// wallet name maps; null when the name is not a known Lucide icon.
IconData? lucideGlyphFor(String? name) {
  if (name == null || name.isEmpty) return null;
  if (isEmojiGlyph(name)) return null;
  switch (name) {
    case 'utensils':
    case 'car':
    case 'bus':
    case 'train':
    case 'bike':
    case 'plane':
    case 'receipt':
    case 'shopping-bag':
    case 'shopping-cart':
    case 'heart-pulse':
    case 'graduation-cap':
    case 'tag':
    case 'banknote':
    case 'circle-plus':
    case 'coins':
    case 'wallet':
    case 'piggy-bank':
    case 'pizza':
    case 'coffee':
    case 'gift':
    case 'briefcase':
    case 'home':
    case 'dumbbell':
    case 'book-open':
    case 'baby':
    case 'smartphone':
    case 'gamepad':
    case 'music':
    case 'wrench':
    case 'scissors':
    case 'fuel':
      return walletIconFor(name);
    default:
      break;
  }
  // Habit names: the picker list plus the legacy extras in habitIconFor.
  const habitKnown = {
    'footprints',
    'book-open',
    'droplet',
    'code',
    'dumbbell',
    'moon',
    'pen-tool',
    'heart',
    'leaf',
    'music',
    'target',
    'check',
    'sun',
    'star',
    'zap',
    'coffee',
    'timer',
    'brain',
    'smile',
    'activity',
  };
  if (habitKnown.contains(name)) return habitIconFor(name);
  return null;
}

/// Renders a stored icon value that may be a Lucide icon name, an emoji, or
/// junk: Lucide names draw the icon, emoji draw as untinted text at the same
/// visual size, anything else (and null/empty) draws [fallback].
class OrbitGlyph extends StatelessWidget {
  const OrbitGlyph({
    required this.icon,
    required this.fallback,
    this.size = 20,
    this.color,
    this.semanticLabel,
    super.key,
  });

  /// Stored value (`habits.icon` / `money_categories.icon`): Lucide name or
  /// the emoji itself.
  final String? icon;

  /// Icon drawn for null, empty or unknown values.
  final IconData fallback;

  /// Visual size for both icons and emoji.
  final double size;

  /// Icon tint. Emoji are never tinted (colour font).
  final Color? color;

  /// Optional semantics label; defaults to the icon's semantic label.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final value = icon;
    if (value != null && isEmojiGlyph(value)) {
      return Semantics(
        label: semanticLabel ?? 'Emoji $value',
        excludeSemantics: true,
        child: SizedBox(
          width: size,
          height: size,
          child: Center(
            child: Text(
              value,
              style: TextStyle(
                fontSize: size,
                height: 1,
                // Emoji use the colour font; a foreground colour would
                // force a monochrome fallback glyph.
                leadingDistribution: TextLeadingDistribution.even,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }
    final glyph = lucideGlyphFor(value);
    if (glyph != null) {
      return Icon(
        glyph,
        size: size,
        color: color,
        semanticLabel: semanticLabel,
      );
    }
    return Icon(
      fallback,
      size: size,
      color: color,
      semanticLabel: semanticLabel,
    );
  }
}
