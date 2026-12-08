import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'orbit_motion.dart';

/// A pushed Orbit route: the page fades in while lifting [OrbitMotion.slide]
/// pixels, over [OrbitMotion.normal]. Reverse replays the same transition.
///
/// Only *pushed* screens use this. The five tabs live in a
/// `StatefulShellRoute`, so switching tabs stays instant — a fade there would
/// fight the floating nav bar's sliding pill.
///
/// Reduce motion returns the child directly, so the page arrives with no
/// transition even though the route itself still takes its 250 ms.
CustomTransitionPage<T> orbitPage<T>({
  required LocalKey key,
  required Widget child,
  String? name,
}) {
  return CustomTransitionPage<T>(
    key: key,
    name: name,
    child: child,
    transitionDuration: OrbitMotion.normal,
    reverseTransitionDuration: OrbitMotion.normal,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      if (!OrbitMotion.enabled(context)) return child;

      return AnimatedBuilder(
        animation: animation,
        child: child,
        builder: (context, child) {
          final t = OrbitMotion.curve.transform(
            animation.value.clamp(0.0, 1.0),
          );
          return Opacity(
            opacity: t,
            child: Transform.translate(
              offset: Offset(0, OrbitMotion.slide * (1 - t)),
              child: child,
            ),
          );
        },
      );
    },
  );
}
