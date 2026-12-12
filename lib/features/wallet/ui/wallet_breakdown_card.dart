import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/db/app_database.dart';
import '../../../core/money/paisa.dart';
import '../../../core/theme/orbit_colors.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/donut_chart.dart';
import '../../../core/widgets/orbit_card.dart';
import '../../../core/widgets/orbit_glyph.dart';
import '../providers/wallet_providers.dart';
import 'wallet_format.dart';

/// One bucket displayed in both the [DonutChart] and the legend list of
/// [WalletBreakdownCard].
@immutable
class BreakdownBucket {
  const BreakdownBucket({
    required this.label,
    required this.amountPaisa,
    required this.percent,
    required this.rank,
    this.icon,
  });

  final String label;

  /// Stored category icon (Lucide name or emoji); null for "Other".
  final String? icon;
  final int amountPaisa;

  /// Share of the month's total expense, rounded to a whole percent.
  final int percent;

  /// 0 for the largest category, up to 4 for "Other". Picks the grey shade.
  final int rank;
}

/// Top 4 categories of [breakdown] + one "Other" bucket for the rest.
List<BreakdownBucket> buildBreakdownBuckets(
  List<CategoryShare> breakdown,
  Map<int, MoneyCategory> catById,
) {
  final total = breakdown.fold<int>(0, (sum, item) => sum + item.amountPaisa);

  int percentOf(int amountPaisa) =>
      total <= 0 ? 0 : (amountPaisa * 100 + total ~/ 2) ~/ total;

  final top = breakdown.take(4).toList();
  final buckets = <BreakdownBucket>[
    for (var i = 0; i < top.length; i++)
      BreakdownBucket(
        label: catById[top[i].categoryId]?.name ?? 'Uncategorized',
        amountPaisa: top[i].amountPaisa,
        percent: percentOf(top[i].amountPaisa),
        rank: i,
        icon: catById[top[i].categoryId]?.icon,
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
          percent: percentOf(otherSum),
          rank: 4,
        ),
      );
    }
  }
  return buckets;
}

/// Grey shade for a breakdown [rank] (spec section 1: ink, text2, text3,
/// disabled, then line for "Other").
Color breakdownShade(OrbitColors colors, int rank) => switch (rank) {
  0 => colors.ink,
  1 => colors.text2,
  2 => colors.text3,
  3 => colors.disabled,
  _ => colors.line,
};

/// "Where it went" card: donut chart of top 4 expense categories + "Other",
/// plus Breakdown legend rows. Hidden when there is no expense this month.
class WalletBreakdownCard extends StatelessWidget {
  const WalletBreakdownCard({
    required this.month,
    required this.catById,
    super.key,
  });

  final WalletMonth month;
  final Map<int, MoneyCategory> catById;

  static const double _donutSize = 200;
  static const double _donutStroke = 22;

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
      borderRadius: radius.hero,
      padding: EdgeInsets.fromLTRB(
        space.space4,
        space.space5,
        space.space4,
        space.space4,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Where it went',
            style: text.cardTitle.copyWith(color: colors.ink),
          ),
          SizedBox(height: space.space3),
          Center(
            child: DonutChart(
              segments: [
                for (final b in buckets)
                  DonutSegment(
                    value: b.amountPaisa.toDouble(),
                    color: breakdownShade(colors, b.rank),
                  ),
              ],
              centerCaption: 'Total',
              centerLabel: formatPaisaShort(month.totals.expense),
              trackColor: colors.surface2,
              size: _donutSize,
              strokeWidth: _donutStroke,
              showPercentages: true,
            ),
          ),
          SizedBox(height: space.space3),
          Text('Breakdown', style: text.labelS.copyWith(color: colors.text2)),
          SizedBox(height: space.space1),
          for (var i = 0; i < buckets.length; i++) ...[
            _BreakdownTile(
              bucket: buckets[i],
              dotColor: breakdownShade(colors, buckets[i].rank),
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

  static const double _swatch = 9;
  static const double _swatchRadius = 3;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: space.space4,
        vertical: space.space3,
      ),
      decoration: BoxDecoration(
        color: colors.surface2,
        borderRadius: BorderRadius.circular(radius.chip),
      ),
      child: Row(
        children: [
          Container(
            width: _swatch,
            height: _swatch,
            decoration: BoxDecoration(
              color: dotColor,
              borderRadius: BorderRadius.circular(_swatchRadius),
            ),
          ),
          if (bucket.icon != null && bucket.icon!.isNotEmpty) ...[
            SizedBox(width: space.space2),
            OrbitGlyph(
              icon: bucket.icon,
              fallback: LucideIcons.tag,
              size: 15,
              color: colors.ink,
            ),
          ],
          SizedBox(width: space.space3),
          Expanded(
            child: Text(
              bucket.label,
              style: text.bodyStrong.copyWith(color: colors.ink),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          SizedBox(width: space.space2),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                formatPaisa(bucket.amountPaisa),
                style: text.bodyStrong.copyWith(color: colors.ink),
              ),
            ),
          ),
          SizedBox(width: space.space2),
          Text(
            '${bucket.percent}%',
            style: text.labelS.copyWith(color: colors.text2),
          ),
        ],
      ),
    );
  }
}
