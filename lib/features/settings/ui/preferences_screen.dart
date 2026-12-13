import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/prefs/prefs_providers.dart';
import '../../../core/prefs/prefs_repository.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/update/update_providers.dart';
import '../../../core/theme/orbit_sizes.dart';
import '../../../core/widgets/settings_row.dart';

/// Settings → Preferences (docs/redesign/REDESIGN-SPEC.md §4): grouped
/// Off/On rows over the `prefs.*` flags in `app_settings`. Day starts and
/// Week starts are not built (QUESTIONS #15: dropped).
class PreferencesScreen extends ConsumerWidget {
  const PreferencesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final prefs = ref.watch(prefsProvider).value ?? const PrefsState();
    final updatesEnabled = ref.watch(updateProvider).enabled;
    final controller = ref.read(prefsControllerProvider);

    Widget flagRow(
      String id,
      IconData icon,
      String title,
      String subtitle,
      bool value,
      ValueChanged<bool> onChanged,
    ) => SettingsRow(
      key: Key('pref-$id'),
      icon: icon,
      title: title,
      subtitle: subtitle,
      trailing: _BoolSegments(
        value: value,
        onChanged: onChanged,
        keyPrefix: 'pref-$id',
      ),
    );

    return Scaffold(
      backgroundColor: colors.ground,
      appBar: AppBar(
        backgroundColor: colors.ground,
        foregroundColor: colors.ink,
        title: Text(
          'Preferences',
          style: text.screenTitle.copyWith(color: colors.ink),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.symmetric(
            horizontal: space.space5,
            vertical: space.space4,
          ),
          children: [
            SettingsRowGroup(
              title: 'General',
              rows: [
                flagRow(
                  'tick-effect',
                  LucideIcons.sparkles,
                  'Tick effect',
                  'The pop when you finish a habit',
                  prefs.tickEffect,
                  (v) => controller.set(prefsTickEffectKey, v),
                ),
                flagRow(
                  'haptics',
                  LucideIcons.vibrate,
                  'Haptics',
                  'A light buzz on tick and log',
                  prefs.haptics,
                  (v) => controller.set(prefsHapticsKey, v),
                ),
              ],
            ),
            SettingsRowGroup(
              title: 'Today',
              rows: [
                flagRow(
                  'completed-last',
                  LucideIcons.arrowDownWideNarrow,
                  'Completed last',
                  'Finished habits move to the bottom',
                  prefs.completedLast,
                  (v) => controller.set(prefsCompletedLastKey, v),
                ),
                flagRow(
                  'only-today',
                  LucideIcons.eyeOff,
                  'Only today\u2019s habits',
                  'Hide habits not scheduled today',
                  prefs.onlyToday,
                  (v) => controller.set(prefsOnlyTodayKey, v),
                ),
                flagRow(
                  'show-paused',
                  LucideIcons.pause,
                  'Show paused group',
                  'The collapsed Paused list under habits',
                  prefs.showPaused,
                  (v) => controller.set(prefsShowPausedKey, v),
                ),
                flagRow(
                  'view-switcher',
                  LucideIcons.layoutGrid,
                  'View switcher',
                  'Week / Month / Year buttons on Today',
                  prefs.viewSwitcher,
                  (v) => controller.set(prefsViewSwitcherKey, v),
                ),
                flagRow(
                  'quotes',
                  LucideIcons.quote,
                  'Quotes',
                  'A short line under Next up',
                  prefs.quotes,
                  (v) => controller.set(prefsQuotesKey, v),
                ),
                flagRow(
                  'shrink-nav',
                  LucideIcons.arrowDownToLine,
                  'Shrink nav on scroll',
                  'The bar becomes an icon pill',
                  prefs.shrinkNav,
                  (v) => controller.set(prefsShrinkNavKey, v),
                ),
              ],
            ),
            SettingsRowGroup(
              title: 'Updates',
              rows: [
                flagRow(
                  'check-updates',
                  LucideIcons.refreshCw,
                  'Check for updates',
                  'Asks GitHub at most every 12 hours',
                  updatesEnabled,
                  (v) => ref.read(updateProvider.notifier).setEnabled(v),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The Off/On control: a `surface2` track with a white selected pill —
/// monochrome, not the area accent. 48dp tall so every segment keeps a
/// full tap target; the painted track is 44.
class _BoolSegments extends StatelessWidget {
  const _BoolSegments({
    required this.value,
    required this.onChanged,
    required this.keyPrefix,
  });

  final bool value;
  final ValueChanged<bool> onChanged;

  /// Prefix for the segment keys (`<keyPrefix>-seg-on|off`).
  final String keyPrefix;

  static const double _segmentWidth = 44;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    Widget cell(bool on) {
      final selected = value == on;
      return Expanded(
        child: GestureDetector(
          key: Key('$keyPrefix-seg-${on ? 'on' : 'off'}'),
          behavior: HitTestBehavior.opaque,
          onTap: () => onChanged(on),
          child: Center(
            child: Container(
              width: _segmentWidth,
              height: OrbitSizes.segmentHeight,
              alignment: Alignment.center,
              decoration: selected
                  ? ShapeDecoration(
                      color: colors.ink,
                      shape: orbitShape(radius.segment),
                    )
                  : null,
              child: Text(
                on ? 'On' : 'Off',
                style: text.labelS.copyWith(
                  color: selected ? colors.onAccent : colors.text3,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return SizedBox(
      width: _segmentWidth * 2 + space.space1 * 2,
      height: OrbitSizes.controlHeight,
      child: Stack(
        children: [
          // Painted track, centred in the 48dp hit area.
          Positioned(
            top:
                (OrbitSizes.controlHeight - OrbitSizes.segmentHeight) / 2 -
                space.space1,
            bottom:
                (OrbitSizes.controlHeight - OrbitSizes.segmentHeight) / 2 -
                space.space1,
            left: 0,
            right: 0,
            child: Container(
              padding: EdgeInsets.all(space.space1),
              decoration: ShapeDecoration(
                color: colors.surface2,
                shape: orbitShape(radius.chip),
              ),
            ),
          ),
          Positioned.fill(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: space.space1),
              child: Row(children: [cell(false), cell(true)]),
            ),
          ),
        ],
      ),
    );
  }
}
