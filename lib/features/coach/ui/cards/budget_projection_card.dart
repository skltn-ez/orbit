import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/money/paisa.dart';
import '../../../../core/theme/orbit_theme.dart';
import '../../../../core/time/day_key.dart';
import '../../../../core/widgets/orbit_card.dart';
import '../../../wallet/providers/wallet_providers.dart';
import '../../domain/budget_projection.dart';

/// The `budget_projection` Coach card: where the month lands if spending
/// keeps its current pace, vs the monthly budget. Every number comes from
/// [computeBudgetProjection] over the wallet's own month data — the model
/// never supplies a figure.
class BudgetProjectionCard extends ConsumerWidget {
  const BudgetProjectionCard({this.cardKey, super.key});

  /// Test/find key on the card.
  final Key? cardKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;

    final monthKey = ref.watch(currentMonthProvider);
    final month = ref.watch(walletMonthProvider(monthKey)).value;
    if (month == null) {
      return Text(
        'Reading your wallet…',
        style: text.caption.copyWith(color: colors.muted),
      );
    }
    if (month.transactions.isEmpty) {
      return Text(
        'Nothing spent this month yet.',
        style: text.caption.copyWith(color: colors.muted),
      );
    }

    final today = ref.watch(dayKeyProvider);
    final projection = computeBudgetProjection(
      spentPaisa: month.totals.expense,
      budgetPaisa: month.overallBudgetPaisa,
      month: monthKey,
      todayDay: today,
    );
    if (projection == null) {
      return Text(
        'Reading your wallet…',
        style: text.caption.copyWith(color: colors.muted),
      );
    }

    final over = projection.overByPaisa;

    return OrbitCard(
      key: cardKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${monthLabel(monthKey)} projection',
                  style: text.label.copyWith(color: colors.ink),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (projection.state == BudgetState.over)
                _OverBadge(label: 'Over pace'),
            ],
          ),
          SizedBox(height: context.orbitSpace.space3),
          _ProjectionRow(
            label: 'Spent so far',
            value: formatPaisa(projection.spentPaisa),
          ),
          _ProjectionRow(
            label: 'Pace per day',
            value: formatPaisa(projection.dailyPacePaisa),
          ),
          _ProjectionRow(
            label: 'Projected at month end',
            value: formatPaisa(projection.projectedPaisa),
            emphasis: true,
          ),
          if (projection.budgetPaisa != null)
            _ProjectionRow(
              label: 'Budget',
              value: formatPaisa(projection.budgetPaisa!),
            ),
          if (over != null)
            _ProjectionRow(
              label: over > 0 ? 'Over at this pace' : 'Under at this pace',
              value: over > 0
                  ? formatPaisa(over)
                  : formatPaisa(-over),
              alert: over > 0,
            )
          else
            _ProjectionRow(
              label: 'Budget',
              value: 'Not set',
            ),
        ],
      ),
    );
  }
}

class _OverBadge extends StatelessWidget {
  const _OverBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final radius = context.orbitRadius;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: ShapeDecoration(
        color: colors.alert,
        shape: orbitShape(radius.chip),
      ),
      child: Text(
        label,
        style: text.small.copyWith(color: colors.onAccent),
      ),
    );
  }
}

class _ProjectionRow extends StatelessWidget {
  const _ProjectionRow({
    required this.label,
    required this.value,
    this.emphasis = false,
    this.alert = false,
  });

  final String label;
  final String value;
  final bool emphasis;
  final bool alert;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;

    return Padding(
      padding: EdgeInsets.only(top: space.space1),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: text.caption.copyWith(color: colors.text2),
            ),
          ),
          Text(
            value,
            style: (emphasis ? text.cardTitle : text.bodyStrong).copyWith(
              color: alert ? colors.alert : colors.ink,
            ),
          ),
        ],
      ),
    );
  }
}
