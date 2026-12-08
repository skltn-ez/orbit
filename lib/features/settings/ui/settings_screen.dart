import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/orbit_card.dart';
import '../../fuel/providers/fuel_providers.dart';
import '../../fuel/ui/kcal_target_sheet.dart';

/// Settings — reached from the gear on the Today tab only.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final profile = ref.watch(profileProvider).value;
    final kcalTarget = profile?.kcalTarget;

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
              onTap: () => KcalTargetSheet.show(context),
              child: Row(
                children: [
                  Icon(LucideIcons.flame, color: colors.food, size: 22),
                  SizedBox(width: space.space3),
                  Expanded(
                    child: Text(
                      'Daily calorie target',
                      style: text.rowTitle.copyWith(color: colors.ink),
                    ),
                  ),
                  Text(
                    kcalTarget == null ? 'Not set' : '$kcalTarget kcal',
                    style: text.caption.copyWith(color: colors.muted),
                  ),
                  SizedBox(width: space.space2),
                  Icon(
                    LucideIcons.chevronRight,
                    color: colors.muted,
                    size: 18,
                  ),
                ],
              ),
            ),
            SizedBox(height: space.space3),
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
