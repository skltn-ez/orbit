import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/theme/orbit_theme.dart';
import '../../shell/empty_tab_scaffold.dart';

/// Today — habits and streaks live here (Phase 2). Lilac is the owner
/// colour of Today and Insights.
class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;

    return EmptyTabScaffold(
      title: 'Today',
      emptyMessage: 'Your day is empty — habits arrive in Phase 2.',
      areaColor: colors.habit,
      fabLabel: 'Add habit',
      onFabPressed: () => showOrbitComingSoon(context),
      trailing: IconButton(
        icon: Icon(LucideIcons.settings, color: colors.muted),
        tooltip: 'Settings',
        onPressed: () => context.push('/settings'),
      ),
    );
  }
}
