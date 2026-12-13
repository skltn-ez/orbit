import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/motion/orbit_motion.dart';
import '../core/theme/orbit_theme.dart';
import '../features/appearance/providers/appearance_providers.dart';
import '../features/auto_backup/providers/auto_backup_providers.dart';
import '../features/calendar_sync/providers/calendar_sync_providers.dart';
import 'router.dart';

class OrbitApp extends ConsumerWidget {
  const OrbitApp({super.key, this.router});

  /// Router override — tests pass a fresh [buildOrbitRouter] so navigation
  /// state never leaks between test cases.
  final GoRouter? router;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = ref.watch(orbitPaletteProvider);
    final appearance = ref.watch(appearanceProvider).value;
    final doneColour = appearance?.doneColour == null
        ? null
        : orbitDoneColours[appearance!.doneColour];
    final softCorners = appearance?.corners == 'soft';
    // MaterialApp installs its own MediaQuery, so read the platform flag as
    // the fallback: reduce motion must also make the theme switch instant.
    final reduceMotion =
        MediaQuery.maybeDisableAnimationsOf(context) ??
        WidgetsBinding
            .instance
            .platformDispatcher
            .accessibilityFeatures
            .disableAnimations;
    // Calendar sync triggers (start/resume/plan-edit debounce) — a
    // no-op while sync is disabled.
    ref.watch(calendarSyncAutoProvider);
    // Auto backup triggers (start/resume) — a no-op while disabled,
    // folderless or not yet due; the daily job covers closed-app runs.
    ref.watch(autoBackupAutoProvider);
    // Custom palettes may pick a light ground; keep the system bar icons
    // readable either way.
    final lightGround =
        ThemeData.estimateBrightnessForColor(palette.ground) ==
        Brightness.light;

    return MaterialApp.router(
      title: 'Orbit',
      debugShowCheckedModeBanner: false,
      theme: buildOrbitTheme(
        palette,
        doneColour,
        softCorners,
      ),
      themeAnimationDuration: reduceMotion
          ? Duration.zero
          : OrbitMotion.normal,
      themeAnimationCurve: OrbitMotion.curve,
      routerConfig: router ?? orbitRouter,
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle(
          statusBarColor: palette.ground,
          statusBarIconBrightness: lightGround
              ? Brightness.dark
              : Brightness.light,
          statusBarBrightness: lightGround
              ? Brightness.light
              : Brightness.dark,
          systemNavigationBarColor: palette.ground,
          systemNavigationBarDividerColor: palette.ground,
          systemNavigationBarIconBrightness: lightGround
              ? Brightness.dark
              : Brightness.light,
        ),
        child: child ?? const SizedBox.shrink(),
      ),
    );
  }
}
