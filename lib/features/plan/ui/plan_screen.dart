import 'package:flutter/material.dart';

import '../../../core/theme/orbit_theme.dart';
import '../../shell/empty_tab_scaffold.dart';

/// Plan — calendar, classes and schedule (Phase 5). Blue `train` is the
/// owner colour of Plan.
class PlanScreen extends StatelessWidget {
  const PlanScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return EmptyTabScaffold(
      title: 'Plan',
      emptyMessage: 'Nothing planned — your calendar arrives in Phase 5.',
      areaColor: context.orbitColors.train,
      fabLabel: 'Add plan',
      onFabPressed: () => showOrbitComingSoon(context),
    );
  }
}
