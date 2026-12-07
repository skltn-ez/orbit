import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/orbit_card.dart';

/// Settings — reached from the gear on the Today tab only.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;

    return Scaffold(
      backgroundColor: colors.ground,
      appBar: AppBar(
        backgroundColor: colors.ground,
        foregroundColor: colors.ink,
        title: Text('Settings', style: text.screenTitle.copyWith(fontSize: 22)),
      ),
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.all(space.space5),
          children: [
            OrbitCard(
              onTap: () => context.push('/about'),
              child: Row(
                children: [
                  Icon(LucideIcons.info, color: colors.muted, size: 22),
                  SizedBox(width: space.space3),
                  Expanded(
                    child: Text(
                      'About',
                      style: text.rowTitle.copyWith(color: colors.ink),
                    ),
                  ),
                  Icon(
                    LucideIcons.chevronRight,
                    color: colors.muted,
                    size: 18,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
