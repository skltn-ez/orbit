import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/prefs/prefs_providers.dart';
import '../../../core/prefs/prefs_repository.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/update/update_providers.dart';
import '../../../core/theme/orbit_sizes.dart';

/// Settings → Preferences (docs/redesign/REDESIGN-SPEC.md §4): grouped
/// Off/On rows over the `prefs.*` flags in `app_settings`, plus the
/// Week starts three-way choice. Day starts is not built
/// (QUESTIONS #15: dropped).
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
    ) => _PrefRow(
      id: id,
      icon: icon,
      title: title,
      subtitle: subtitle,
      value: value,
      onChanged: onChanged,
    );

    Widget weekStartRow() => _PrefRow(
      id: 'week-start',
      icon: LucideIcons.calendar,
      title: 'Week starts',
      subtitle: 'First column of every grid',
      trailing: _ChoiceSegments(
        options: const [
          (label: 'Sun', value: 'sun'),
          (label: 'Mon', value: 'mon'),
          (label: 'Sat', value: 'sat'),
        ],
        selected: prefs.weekStart,
        onSelected: (value) =>
            controller.setValue(prefsWeekStartKey, value),
        keyPrefix: 'pref-week-start',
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
            _PrefGroup(
              label: 'General',
              rows: [
                weekStartRow(),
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
            _PrefGroup(
              label: 'Today',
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
                  'shrink-nav',
                  LucideIcons.arrowDownToLine,
                  'Shrink nav on scroll',
                  'The bar becomes an icon pill',
                  prefs.shrinkNav,
                  (v) => controller.set(prefsShrinkNavKey, v),
                ),
              ],
            ),
            _PrefGroup(
              label: 'Updates',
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

/// One labelled group: an uppercase header over a `surface` card whose
/// rows are split by hairlines (none after the last row).
class _PrefGroup extends StatelessWidget {
  const _PrefGroup({required this.label, required this.rows});

  final String label;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            space.space1,
            space.space5,
            space.space1,
            space.space2,
          ),
          child: Text(
            label.toUpperCase(),
            style: text.small.copyWith(
              color: colors.text3,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
            ),
          ),
        ),
        Container(
          decoration: ShapeDecoration(
            color: colors.surface,
            shape: orbitShape(radius.card),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                if (i > 0)
                  Container(height: OrbitSizes.hairline, color: colors.line),
                rows[i],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// One Preferences row: 44px icon tile, title + subtitle, and the Off/On
/// segmented control on the right.
class _PrefRow extends StatelessWidget {
  const _PrefRow({
    required this.id,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.value,
    this.onChanged,
    this.trailing,
  });

  /// Stable id used for the row and segment keys (`pref-<id>`).
  final String id;
  final IconData icon;
  final String title;
  final String subtitle;
  final bool? value;
  final ValueChanged<bool>? onChanged;

  /// Replaces the Off/On segments (e.g. the Week starts choice).
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Padding(
      key: Key('pref-$id'),
      padding: EdgeInsets.symmetric(
        horizontal: space.space4,
        vertical: space.space3,
      ),
      child: Row(
        children: [
          Container(
            width: OrbitSizes.controlCompact,
            height: OrbitSizes.controlCompact,
            decoration: ShapeDecoration(
              color: colors.surface2,
              shape: orbitShape(radius.chip),
            ),
            child: Icon(icon, size: OrbitSizes.iconMedium, color: colors.ink),
          ),
          SizedBox(width: space.space3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: text.rowTitle.copyWith(color: colors.ink)),
                SizedBox(height: 2),
                Text(
                  subtitle,
                  style: text.caption.copyWith(
                    color: colors.text2,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(width: space.space2),
          trailing ??
              _BoolSegments(
                value: value!,
                onChanged: onChanged!,
                keyPrefix: 'pref-$id',
              ),
        ],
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

/// The Week starts control: the same monochrome segmented track as
/// [_BoolSegments], with one cell per option. Selected = ink pill,
/// unselected = transparent with `text3` labels.
class _ChoiceSegments extends StatelessWidget {
  const _ChoiceSegments({
    required this.options,
    required this.selected,
    required this.onSelected,
    required this.keyPrefix,
  });

  /// (label, stored value) pairs in display order.
  final List<({String label, String value})> options;

  /// The stored value of the selected option.
  final String selected;
  final ValueChanged<String> onSelected;

  /// Prefix for the segment keys (`<keyPrefix>-seg-<value>`).
  final String keyPrefix;

  static const double _segmentWidth = 44;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return SizedBox(
      width: _segmentWidth * options.length + space.space1 * 2,
      height: OrbitSizes.controlHeight,
      child: Stack(
        children: [
          // Painted track, centred in the 48dp hit area.
          Positioned(
            top: (OrbitSizes.controlHeight - OrbitSizes.segmentHeight) / 2 -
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
              child: Row(
                children: [
                  for (final option in options)
                    Expanded(
                      child: GestureDetector(
                        key: Key('$keyPrefix-seg-${option.value}'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () => onSelected(option.value),
                        child: Center(
                          child: Container(
                            width: _segmentWidth,
                            height: OrbitSizes.segmentHeight,
                            alignment: Alignment.center,
                            decoration: option.value == selected
                                ? ShapeDecoration(
                                    color: colors.ink,
                                    shape: orbitShape(radius.segment),
                                  )
                                : null,
                            child: Text(
                              option.label,
                              style: text.labelS.copyWith(
                                color: option.value == selected
                                    ? colors.onAccent
                                    : colors.text3,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
