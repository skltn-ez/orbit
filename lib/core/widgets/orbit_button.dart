import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../haptics.dart';
import '../theme/orbit_sizes.dart';
import '../theme/orbit_theme.dart';

/// Visual style of an [OrbitButton].
enum OrbitButtonVariant {
  /// Filled `accent` pill with `onAccent` text — the Save-pill look.
  primary,

  /// `surface2` fill with `ink` text.
  secondary,

  /// No fill, `ink` text.
  text,

  /// Coral `alert`: text-only by default, a coral fill when
  /// [OrbitButton.filled] is true.
  destructive,
}

/// Height of an [OrbitButton].
enum OrbitButtonSize {
  /// 48dp — the standard control height.
  regular,

  /// 36dp — compact rows and dense layouts.
  compact,
}

/// The app's one button. Theme tokens only; never build a raw
/// `FilledButton`/`TextButton`/`InkWell` button in features — migrate to
/// this instead (see the task-56 migration guide).
///
/// [onPressed] null renders the disabled look and swallows taps.
/// [haptic] defaults to false so adopting the widget never changes
/// behaviour silently; set it true where the old control buzzed.
class OrbitButton extends ConsumerWidget {
  const OrbitButton({
    required this.label,
    this.onPressed,
    this.variant = OrbitButtonVariant.primary,
    this.size = OrbitButtonSize.regular,
    this.icon,
    this.filled = false,
    this.expand = false,
    this.haptic = false,
    super.key,
  });

  /// Button text.
  final String label;

  /// Tap callback; null disables the button.
  final VoidCallback? onPressed;

  /// Colour/fill style.
  final OrbitButtonVariant variant;

  /// Height: 48 regular, 36 compact.
  final OrbitButtonSize size;

  /// Optional leading icon.
  final IconData? icon;

  /// Only affects [OrbitButtonVariant.destructive]: true fills the button
  /// coral (`alert` background, `onAccent` text) instead of coral text.
  final bool filled;

  /// True stretches the button to the full available width.
  final bool expand;

  /// True plays a selection haptic (through `orbitHaptic`, so the Haptics
  /// preference still applies) before [onPressed].
  final bool haptic;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    final enabled = onPressed != null;
    final height = switch (size) {
      OrbitButtonSize.regular => OrbitSizes.controlHeight,
      OrbitButtonSize.compact => OrbitSizes.segmentHeight,
    };
    final iconSize = switch (size) {
      OrbitButtonSize.regular => OrbitSizes.iconMedium,
      OrbitButtonSize.compact => OrbitSizes.iconSmall,
    };

    final (Color? background, Color foreground) = !enabled
        ? (
            variant == OrbitButtonVariant.text ||
                    (variant == OrbitButtonVariant.destructive && !filled)
                ? null
                : colors.disabled,
            variant == OrbitButtonVariant.text ||
                    (variant == OrbitButtonVariant.destructive && !filled)
                ? colors.disabled
                : colors.onAccent,
          )
        : switch (variant) {
            OrbitButtonVariant.primary => (colors.accent, colors.onAccent),
            OrbitButtonVariant.secondary => (colors.surface2, colors.ink),
            OrbitButtonVariant.text => (null, colors.ink),
            OrbitButtonVariant.destructive => filled
                ? (colors.alert, colors.onAccent)
                : (null, colors.alert),
          };

    void handleTap() {
      if (haptic) {
        unawaited(orbitHaptic(ref, HapticFeedback.selectionClick));
      }
      onPressed!();
    }

    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: background,
        shape: orbitShape(radius.fab),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? handleTap : null,
          child: SizedBox(
            height: height,
            width: expand ? double.infinity : null,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: space.space4),
              child: Row(
                mainAxisSize: expand
                    ? MainAxisSize.max
                    : MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: iconSize, color: foreground),
                    SizedBox(width: space.space2),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.rowTitle.copyWith(
                        color: foreground,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
