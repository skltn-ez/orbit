import 'package:flutter/material.dart';

import '../../../core/theme/orbit_theme.dart';
import '../../shell/empty_tab_scaffold.dart';

/// Wallet — money and budget (Phase 4). Green `money` is the owner colour.
class WalletScreen extends StatelessWidget {
  const WalletScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return EmptyTabScaffold(
      title: 'Wallet',
      emptyMessage: 'No transactions yet — budgeting arrives in Phase 4.',
      areaColor: context.orbitColors.money,
      fabLabel: 'Add transaction',
      onFabPressed: () => showOrbitComingSoon(context),
    );
  }
}
