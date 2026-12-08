import 'package:flutter/material.dart';

import '../motion/orbit_motion.dart';

/// A one-shot scale pop — 1.0 -> 1.12 -> 1.0 — when [trigger] flips to `true`.
///
/// Used for the habit tick: the row grows a hair and settles back, on exactly
/// the frame the habit becomes done. A tile that mounts already done does not
/// pop, and the pop never runs under reduce motion (no ticker is even
/// created then).
class PopOnChange extends StatefulWidget {
  const PopOnChange({required this.trigger, required this.child, super.key});

  /// Pop whenever this becomes `true` (false -> true), never on rebuild.
  final bool trigger;

  final Widget child;

  @override
  State<PopOnChange> createState() => _PopOnChangeState();
}

class _PopOnChangeState extends State<PopOnChange>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    // Built eagerly: `dispose` must never be the first thing to touch the
    // controller, or a tile that never popped would create a ticker after
    // deactivation.
    _controller = AnimationController(
      vsync: this,
      duration: OrbitMotion.quick,
    );
    _scale = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 1,
          end: OrbitMotion.popScale,
        ).chain(CurveTween(curve: OrbitMotion.curve)),
        weight: 1,
      ),
      TweenSequenceItem(
        tween: Tween<double>(
          begin: OrbitMotion.popScale,
          end: 1,
        ).chain(CurveTween(curve: OrbitMotion.curve)),
        weight: 1,
      ),
    ]).animate(_controller);
  }

  @override
  void didUpdateWidget(PopOnChange oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.trigger && !oldWidget.trigger && OrbitMotion.enabled(context)) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(scale: _scale, child: widget.child);
  }
}
