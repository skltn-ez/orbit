import 'package:flutter/material.dart';

import '../motion/orbit_motion.dart';

/// Fades a list row in and lifts it [slidePixels] up, exactly once — on the
/// frame it first mounts.
///
/// Give every row a stable `ValueKey(id)` from its data: then a new row gets a
/// fresh State (and animates) while a rebuild, a scroll or an edit of an
/// existing row keeps the same State and stays still.
///
/// Reduce motion — or `MediaQuery(disableAnimations: true)` in tests — returns
/// the child untouched, so nothing is ever drawn at opacity 0 and no ticker
/// runs.
class AppearOnMount extends StatefulWidget {
  const AppearOnMount({
    required this.child,
    this.slidePixels = OrbitMotion.slide,
    super.key,
  });

  final Widget child;

  /// Vertical travel while fading in; 0 = fade only (used by the heatmap).
  final double slidePixels;

  @override
  State<AppearOnMount> createState() => _AppearOnMountState();
}

class _AppearOnMountState extends State<AppearOnMount>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _curved;

  var _started = false;

  @override
  void initState() {
    super.initState();
    // Built eagerly: `dispose` must never be the first thing to touch it, or
    // a widget that never built would create a ticker after deactivation.
    _controller = AnimationController(
      vsync: this,
      duration: OrbitMotion.normal,
    );
    _curved = CurvedAnimation(
      parent: _controller,
      curve: OrbitMotion.curve,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // MediaQuery is only readable from here on, and the entrance should run
    // on the very first frame the row exists.
    if (_started) return;
    _started = true;
    if (OrbitMotion.enabled(context)) _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!OrbitMotion.enabled(context)) return widget.child;

    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final t = _curved.value;
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, widget.slidePixels * (1 - t)),
            child: child,
          ),
        );
      },
    );
  }
}
