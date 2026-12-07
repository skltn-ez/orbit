import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'router.dart';
import '../core/theme/orbit_theme.dart';

class OrbitApp extends ConsumerWidget {
  const OrbitApp({super.key, this.router});

  /// Router override — tests pass a fresh [buildOrbitRouter] so navigation
  /// state never leaks between test cases.
  final GoRouter? router;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'Orbit',
      debugShowCheckedModeBanner: false,
      theme: buildOrbitTheme(),
      routerConfig: router ?? orbitRouter,
    );
  }
}
