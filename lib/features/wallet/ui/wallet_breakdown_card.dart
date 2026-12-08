import 'package:flutter/material.dart';

import '../../../core/db/app_database.dart';
import '../../../core/money/paisa.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/donut_chart.dart';
import '../../../core/widgets/orbit_card.dart';
import '../providers/wallet_providers.dart';
import 'wallet_format.dart';

/// One bucket displayed in both the [DonutChart] and the legend list of
/// [WalletBreakdownCard].
@immutable
class BreakdownBucket {
  const BreakdownBucket({
    required this.label,
    required this.amountPaisa,
    required this.alpha,
  });

  final String label;
  final int amountPaisa;
  final double alpha;
}

/// Top 4 categories of [breakdown] + one "Other" bucket for the rest.
List<BreakdownBucket> buildBreakdownBuckets(
  List<CategoryShare> breakdown,
  Map<int, MoneyCategory> catById,
) {
  const topAlphas = [1.0, 0.75, 0.55, 0.4];
  const otherAlpha = 0.25;

  final top = breakdown.take(4).toList();
  final buckets = <BreakdownBucket>[
    for (var i = 0; i < top.length; i++)
      BreakdownBucket(
        label: catById[top[i].categoryId]?.name ?? 'Uncategorized',
        amountPaisa: top[i].amountPaisa,
        alpha: topAlphas[i],
      ),
  ];

  if (breakdown.length > 4) {
    final otherSum = breakdown
        .skip(4)
        .fold<int>(0, (sum, item) => sum + item.amountPaisa);
    if (otherSum > 0) {
      buckets.add(
        BreakdownBucket(
          label: 'Other',
          amountPaisa: otherSum,
          alpha: otherAlpha,
        ),
      );
    }
  }
  return buckets;
}

/// "Where it went" card: donut chart of top 4 expense categories + "Other",
/// plus Breakdown legend tiles. Hidden when there is no expense this month.
class WalletBreakdownCard extends StatelessWidget {
  const WalletBreakdownCard({
    required this.month,
    required this.catById,
    super.key,
  });

  final WalletMonth month;
  final Map<int, MoneyCategory> catById;

  @override
  Widget build(BuildContext context) {
    if (month.totals.expense <= 0 || month.expenseBreakdown.isEmpty) {
      return const SizedBox.shrink();
    }

    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final buckets = buildBreakdownBuckets(month.expenseBreakdown, catById);

    return OrbitCard(
      key: const Key('where-it-went-card'),
      borderRadius: radius.radiusLg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Where it went',
            style: text.rowTitle.copyWith(color: colors.ink),
          ),
          SizedBox(height: space.space4),
          Center(
            child: DonutChart(
              segments: [
                for (final b in buckets)
                  DonutSegment(
                    value: b.amountPaisa.toDouble(),
                    color: colors.money.withValues(alpha: b.alpha),
                  ),
              ],
              centerLabel: formatPaisaShort(month.totals.expense),
              size: 184,
              strokeWidth: 24,
              showPercentages: true,
            ),
          ),
          SizedBox(height: space.space4),
          Text(
            'Breakdown',
            style: text.label.copyWith(color: colors.muted),
          ),
          SizedBox(height: space.space2),
          for (var i = 0; i < buckets.length; i++) ...[
            _BreakdownTile(
              bucket: buckets[i],
              dotColor: colors.money.withValues(alpha: buckets[i].alpha),
            ),
            if (i < buckets.length - 1) SizedBox(height: space.space2),
          ],
        ],
      ),
    );
  }
}

class _BreakdownTile extends StatelessWidget {
  const _BreakdownTile({required this.bucket, required this.dotColor});

  final BreakdownBucket bucket;
  final Color dotColor;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: space.space3,
        vertical: space.space3,
      ),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(radius.radiusMd),
        border: Border.all(color: colors.hairline),
      ),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: dotColor,
              shape: BoxShape.circle,
            ),
          ),
          SizedBox(width: space.space3),
          Expanded(
            child: Text(
              bucket.label,
              style: text.body.copyWith(color: colors.ink),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          SizedBox(width: space.space2),
          Text(
            formatPaisa(bucket.amountPaisa),
            style: text.rowTitle.copyWith(color: colors.ink),
          ),
        ],
      ),
    );
  }
}
