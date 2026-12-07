import 'package:flutter/material.dart';

import '../../../core/theme/orbit_theme.dart';
import '../../shell/empty_tab_scaffold.dart';

/// Insights — stats, heatmaps and the coach (Phases 2–6). Lilac `habit` is
/// the owner colour, shared with Today.
class InsightsScreen extends StatelessWidget {
  const InsightsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return EmptyTabScaffold(
      title: 'Insights',
      emptyMessage: 'Insights appear once you start logging — Phase 2 onward.',
      areaColor: context.orbitColors.habit,
      fabLabel: 'Ask coach',
      onFabPressed: () => showOrbitComingSoon(context),
    );
  }
}
