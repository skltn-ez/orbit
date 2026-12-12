import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../haptics.dart';
import '../theme/orbit_sizes.dart';
import '../theme/orbit_theme.dart';

/// A round − / + stepper button ([OrbitSizes.controlCompact]).
///
/// A tap fires [onTap] once; holding it repeats [onTap] on an
/// accelerating timer (a beat after the long-press threshold, then each
/// tick a little sooner, floored at 70 ms) until the finger lifts. The
/// caller owns clamping — the button never disables itself mid-repeat;
/// pass [enabled] false to grey it out entirely.
class OrbitStepButton extends ConsumerStatefulWidget {
  const OrbitStepButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.enabled = true,
    super.key,
  });

  /// Glyph inside the circle ([LucideIcons.minus] / [LucideIcons.plus]).
  final IconData icon;

  /// Semantics label and tooltip.
  final String tooltip;

  /// One step. Fired on tap, on long-press start, and on every repeat.
  final VoidCallback onTap;

  /// False renders the disabled look and swallows every gesture.
  final bool enabled;

  @override
  ConsumerState<OrbitStepButton> createState() => _OrbitStepButtonState();
}

class _OrbitStepButtonState extends ConsumerState<OrbitStepButton> {
  Timer? _timer;
  int _ticks = 0;

  void _fire() {
    if (!widget.enabled) return;
    unawaited(orbitHaptic(ref, HapticFeedback.selectionClick));
    widget.onTap();
  }

  void _startRepeat() {
    _stopRepeat();
    _ticks = 0;
    _fire();
    _schedule();
  }

  void _schedule() {
    _ticks += 1;
    // First repeat after a beat, then every tick ~45 ms sooner (min 70 ms).
    final ms = math.max(70, 380 - _ticks * 45);
    _timer = Timer(Duration(milliseconds: ms), () {
      if (!mounted) return;
      _fire();
      _schedule();
    });
  }

  void _stopRepeat() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void dispose() {
    _stopRepeat();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    return Semantics(
      button: true,
      enabled: widget.enabled,
      label: widget.tooltip,
      onTap: widget.enabled ? _fire : null,
      child: GestureDetector(
        // InkWell only exposes onLongPress/onLongPressUp, so the hold
        // recognizers live on a wrapper: a quick tap still resolves to the
        // InkWell's onTap, a hold to these.
        onLongPressStart: widget.enabled ? (_) => _startRepeat() : null,
        onLongPressEnd: widget.enabled ? (_) => _stopRepeat() : null,
        onLongPressCancel: widget.enabled ? _stopRepeat : null,
        child: Material(
          color: colors.surface2,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.enabled ? _fire : null,
            customBorder: const CircleBorder(),
            child: SizedBox(
              width: OrbitSizes.controlCompact,
              height: OrbitSizes.controlCompact,
              child: Icon(
                widget.icon,
                size: OrbitSizes.iconMedium,
                color: widget.enabled ? colors.ink : colors.disabled,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
