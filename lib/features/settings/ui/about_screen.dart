import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/theme/orbit_sizes.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/orbit_card.dart';
import '../../../core/widgets/orbit_page.dart';

/// About — app identity plus the "Inspired by" attribution. Orbit's design
/// and habits-engine behaviour take inspiration from Streak by InlitX;
/// no code is copied (Streak is GPL).
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;

    return OrbitPage(
      title: 'About',
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          space.space5,
          0,
          space.space5,
          space.space6 * 2,
        ),
        children: [
          Text('Orbit', style: text.screenTitle.copyWith(color: colors.ink)),
          SizedBox(height: space.space1),
          Text(
            'Every part of your life owns a colour.',
            style: text.body.copyWith(color: colors.muted),
          ),
          SizedBox(height: space.space6),
          OrbitCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      LucideIcons.sparkles,
                      color: colors.habit,
                      size: OrbitSizes.iconLarge,
                    ),
                    SizedBox(width: space.space2),
                    Text(
                      'Inspired by',
                      style: text.label.copyWith(color: colors.ink),
                    ),
                  ],
                ),
                SizedBox(height: space.space2),
                Text(
                  'Orbit\'s concept — one app for habits, fuel, training, '
                  'money and plans — is inspired by Streak by InlitX. '
                  'Inspiration only; no code or assets are copied.',
                  style: text.body.copyWith(color: colors.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
