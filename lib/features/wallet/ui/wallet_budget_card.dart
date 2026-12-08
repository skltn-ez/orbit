import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/db/app_database.dart';
import '../../../core/money/paisa.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/orbit_card.dart';
import '../providers/wallet_providers.dart';

/// Overall and per-category budget usage for one month.
///
/// Extracted from the Wallet tab so the Coach `budget_status` card reuses
/// the same rows and the same [WalletMonth] data.
class WalletBudgetCard extends StatelessWidget {
  const WalletBudgetCard({
    required this.month,
    required this.catById,
    this.cardKey,
    this.compact = false,
    super.key,
  });

  final WalletMonth month;
  final Map<int, MoneyCategory> catById;
  final Key? cardKey;

  /// One step tighter — used inline in the Coach chat.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final usage = month.overallUsage;
    final hasAnyBudget =
        usage.state != BudgetState.none || month.categoryUsages.isNotEmpty;
    final gap = compact ? space.space2 : space.space3;

    return OrbitCard(
      key: cardKey,
      borderRadius: radius.radiusLg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Budget', style: text.rowTitle.copyWith(color: colors.ink)),
          SizedBox(height: gap),
          if (!hasAnyBudget) ...[
            Text(
              'No budget set for this month.',
              style: text.body.copyWith(color: colors.muted),
            ),
            SizedBox(height: space.space2),
            TextButton(
              key: const Key('set-budget'),
              onPressed: () => context.push('/wallet/manage'),
              child: const Text('Set budget'),
            ),
          ] else ...[
            if (usage.state != BudgetState.none) ...[
              _UsageRow(
                label: 'Overall',
                spent: usage.spent,
                limit: usage.limit,
                state: usage.state,
              ),
              SizedBox(height: gap),
            ],
            for (final cu in compact
                ? month.categoryUsages.take(2)
                : month.categoryUsages) ...[
              _UsageRow(
                label: catById[cu.categoryId]?.name ?? 'Category',
                spent: cu.usage.spent,
                limit: cu.usage.limit,
                state: cu.usage.state,
              ),
              SizedBox(height: gap),
            ],
          ],
        ],
      ),
    );
  }
}

class _UsageRow extends StatelessWidget {
  const _UsageRow({
    required this.label,
    required this.spent,
    required this.limit,
    required this.state,
  });

  final String label;
  final int spent;
  final int limit;
  final BudgetState state;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final ratio = limit <= 0 ? 0.0 : (spent / limit).clamp(0.0, 1.0);
    final isOver = state == BudgetState.over;
    final barColor = switch (state) {
      BudgetState.over => colors.alert,
      BudgetState.warn => colors.food,
      _ => colors.money,
    };
    final remaining = limit - spent;
    final pillText = remaining >= 0
        ? '${formatPaisa(remaining)} left'
        : '${formatPaisa(-remaining)} over';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: text.rowTitle.copyWith(color: colors.ink),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            SizedBox(width: space.space2),
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: space.space2,
                vertical: space.space1 / 2,
              ),
              decoration: BoxDecoration(
                color: (isOver ? colors.alert : colors.money).withValues(
                  alpha: 0.18,
                ),
                borderRadius: BorderRadius.circular(radius.radiusRound),
              ),
              child: Text(
                pillText,
                style: text.caption.copyWith(
                  color: isOver ? colors.alert : colors.ink,
                ),
              ),
            ),
          ],
        ),
        SizedBox(height: space.space1),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: SizedBox(
            height: 6,
            child: Stack(
              children: [
                Container(color: colors.ground),
                FractionallySizedBox(
                  widthFactor: ratio,
                  child: Container(color: barColor),
                ),
              ],
            ),
          ),
        ),
        SizedBox(height: space.space1),
        Text(
          '${formatPaisa(spent)} / ${formatPaisa(limit)}',
          style: text.caption.copyWith(color: colors.muted),
        ),
      ],
    );
  }
}
