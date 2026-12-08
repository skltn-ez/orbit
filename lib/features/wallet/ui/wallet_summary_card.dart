import 'package:flutter/material.dart';

import '../../../core/money/paisa.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/orbit_card.dart';
import '../providers/wallet_providers.dart';
import 'spend_chart.dart';

/// The month's income / expense / net plus the daily spend bars.
///
/// Lifted out of the Wallet tab so the Coach `wallet_month` card shows the
/// exact same numbers from [WalletMonth].
class WalletSummaryCard extends StatelessWidget {
  const WalletSummaryCard({required this.month, this.cardKey, super.key});

  final WalletMonth month;
  final Key? cardKey;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;

    Widget stat(String label, int paisa, {bool negative = false}) {
      final showSign = paisa > 0 && label == 'Net' ? '+' : '';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: text.caption.copyWith(color: colors.muted)),
          SizedBox(height: space.space1),
          Text(
            '$showSign${formatPaisa(paisa)}',
            style: text.rowTitle.copyWith(
              color: negative ? colors.alert : colors.ink,
            ),
          ),
        ],
      );
    }

    return OrbitCard(
      key: cardKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: stat('Income', month.totals.income)),
              Expanded(child: stat('Expense', month.totals.expense)),
              Expanded(
                child: stat(
                  'Net',
                  month.totals.net,
                  negative: month.totals.net < 0,
                ),
              ),
            ],
          ),
          SizedBox(height: space.space3),
          SpendChart(days: month.dailySpend),
        ],
      ),
    );
  }
}
