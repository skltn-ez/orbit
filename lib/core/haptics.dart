import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'prefs/prefs_providers.dart';

/// Runs [effect] only when the Haptics preference is on (default on).
/// Every haptic in the app goes through here so `prefs.haptics` can
/// silence them all with one flag.
Future<void> orbitHaptic(WidgetRef ref, Future<void> Function() effect) async {
  final enabled = await ref.read(prefsProvider.future).then(
    (prefs) => prefs.haptics,
    onError: (Object _, StackTrace _) => false,
  );
  await orbitHapticIf(enabled, effect);
}

/// [orbitHaptic] for widgets that are not Consumers and already resolved
/// the flag themselves (the nav bar, the create menu).
Future<void> orbitHapticIf(bool enabled, Future<void> Function() effect) =>
    enabled ? effect() : Future<void>.value();
