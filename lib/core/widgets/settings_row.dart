import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../theme/orbit_sizes.dart';
import '../theme/orbit_theme.dart';
import 'orbit_card.dart';

/// A consistent row for the Settings, Preferences, and Appearance screens.
class SettingsRow extends StatelessWidget {
  const SettingsRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.trailingValue,
    this.trailingValueColor,
    this.trailing,
    this.iconTileChild,
    this.onTap,
    this.selected = false,
    super.key,
  }) : assert(trailing == null || trailingValue == null);

  final IconData icon;
  final String title;
  final String subtitle;
  final String? trailingValue;
  final Color? trailingValueColor;
  final Widget? trailing;
  final Widget? iconTileChild;
  final VoidCallback? onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return LayoutBuilder(
      builder: (context, constraints) {
        return Semantics(
          button: onTap != null,
          selected: selected,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: OrbitSizes.settingsRowMinHeight,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: OrbitSizes.settingsRowPaddingHorizontal,
                  vertical: OrbitSizes.settingsRowPaddingVertical,
                ),
                child: Row(
                  children: [
                    Container(
                      width: OrbitSizes.controlCompact,
                      height: OrbitSizes.controlCompact,
                      clipBehavior: Clip.antiAlias,
                      decoration: ShapeDecoration(
                        color: colors.surface2,
                        shape: orbitShape(radius.iconTile),
                      ),
                      alignment: Alignment.center,
                      child:
                          iconTileChild ??
                          Icon(
                            icon,
                            size: OrbitSizes.iconMedium,
                            color: colors.ink,
                          ),
                    ),
                    const SizedBox(width: OrbitSizes.settingsRowIconGap),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            key: Key('settings-row-title-$title'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.rowTitle.copyWith(color: colors.ink),
                          ),
                          SizedBox(height: space.space1 * 0.5),
                          Text(
                            subtitle,
                            key: Key('settings-row-subtitle-$title'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.caption.copyWith(
                              color: colors.text2,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (trailingValue != null) ...[
                      SizedBox(width: space.space2),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: constraints.maxWidth * 0.4,
                        ),
                        child: Text(
                          trailingValue!,
                          key: Key('settings-row-value-$title'),
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                          style: text.label.copyWith(
                            color: trailingValueColor ?? colors.text2,
                          ),
                        ),
                      ),
                    ],
                    if (trailing != null) ...[
                      SizedBox(width: space.space2),
                      trailing!,
                    ],
                    SizedBox(width: space.space2),
                    Icon(
                      LucideIcons.chevronRight,
                      key: Key('settings-row-chevron-$title'),
                      size: OrbitSizes.iconSmall,
                      color: colors.text3,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// A labelled, grouped card containing Settings rows and inset dividers.
class SettingsRowGroup extends StatelessWidget {
  const SettingsRowGroup({required this.title, required this.rows, super.key});

  final String title;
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
            title.toUpperCase(),
            style: text.small.copyWith(
              color: colors.text3,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
            ),
          ),
        ),
        OrbitCard(
          padding: EdgeInsets.zero,
          borderRadius: radius.hero,
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                if (i > 0) ...[
                  Padding(
                    padding: const EdgeInsets.only(
                      left:
                          OrbitSizes.settingsRowPaddingHorizontal +
                          OrbitSizes.controlCompact +
                          OrbitSizes.settingsRowIconGap,
                    ),
                    child: Container(
                      height: OrbitSizes.hairline,
                      color: colors.line,
                    ),
                  ),
                ],
                rows[i],
              ],
            ],
          ),
        ),
      ],
    );
  }
}
