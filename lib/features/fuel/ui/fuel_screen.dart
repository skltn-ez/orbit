import 'package:flutter/material.dart';

import '../../../core/theme/orbit_theme.dart';
import '../../shell/empty_tab_scaffold.dart';

/// Fuel — food and nutrition (Phase 3). Yellow `food` is the owner colour.
class FuelScreen extends StatelessWidget {
  const FuelScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return EmptyTabScaffold(
      title: 'Fuel',
      emptyMessage: 'No meals logged — nutrition tracking arrives in Phase 3.',
      areaColor: context.orbitColors.food,
      fabLabel: 'Log food',
      onFabPressed: () => showOrbitComingSoon(context),
    );
  }
}
