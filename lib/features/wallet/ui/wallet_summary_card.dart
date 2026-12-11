import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/money/paisa.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/animated_number.dart';
import '../providers/wallet_providers.dart';
import 'spend_chart.dart';
import 'wallet_format.dart';

/// Hero green "Spent" block + daily spend bars + side-by-side Income / Net
/// surface tiles.
///
/// Lifted out of the Wallet tab so the Coach `wallet_month` card shows the
/// exact same numbers from [WalletMonth].
class WalletSummaryCard extends StatelessWidget {
  const WalletSummaryCard({
    required this.month,
    this.monthKey,
    this.isCurrent = true,
    this.todayDayKey,
    this.compact = false,
    this.cardKey,
    super.key,
  });

  final WalletMonth month;

  /// 'YYYY-MM' key of [month]; inferred from [WalletMonth.dailySpend] if omitted.
  final String? monthKey;

  /// Whether [month] is the current calendar month.
  final bool isCurrent;

  /// 'YYYY-MM-DD' key for today, used to highlight today's bar when [isCurrent].
  final String? todayDayKey;

  /// Tighter layout used inline in Coach chat bubbles.
  final bool compact;

  final Key? cardKey;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    final resolvedMonthKey =
        monthKey ??
        (month.dailySpend.isNotEmpty
            ? month.dailySpend.first.day.substring(0, 7)
            : null);

    final caption = isCurrent || resolvedMonthKey == null
        ? 'Spent this month'
        : 'Spent in ${monthLabel(resolvedMonthKey)}';

    final usage = month.overallUsage;
    final budgetLine = switch (usage.state) {
      BudgetState.none => null,
      _ when usage.remaining >= 0 =>
        '${formatPaisa(usage.remaining)} left of ${formatPaisa(usage.limit)} budget',
      _ =>
        '${formatPaisa(-usage.remaining)} over ${formatPaisa(usage.limit)} budget',
    };

    final deltaRatio = month.comparison.deltaRatio;
    final prevMonthShort = resolvedMonthKey == null
        ? 'last month'
        : _shortMonthName(addMonths(resolvedMonthKey, -1));

    int? pastThroughIndex;
    if (isCurrent && todayDayKey != null) {
      final idx = month.dailySpend.indexWhere((d) => d.day == todayDayKey);
      if (idx >= 0) pastThroughIndex = idx;
    }

    final amountText = formatPaisa(month.totals.expense);
    final amountStyle = compact
        ? text.blockNumber
        : switch (heroAmountSizeFor(amountText)) {
            HeroAmountSize.full => text.heroNumber,
            HeroAmountSize.medium => text.screenTitle,
            HeroAmountSize.small => text.blockNumber,
          };
    final overBudget = usage.state == BudgetState.over;

    return Column(
      key: cardKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          width: double.infinity,
          padding: compact
              ? EdgeInsets.all(space.space3)
              : EdgeInsets.fromLTRB(
                  space.space5,
                  space.space5,
                  space.space5,
                  space.space4,
                ),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(radius.hero),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                caption,
                style: text.label.copyWith(color: colors.text2),
              ),
              SizedBox(height: compact ? space.space1 : space.space2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: AnimatedNumber(
                  value: month.totals.expense,
                  format: (v) => formatPaisa(v.round()),
                  style: amountStyle.copyWith(color: colors.ink),
                ),
              ),
              if (budgetLine != null) ...[
                SizedBox(height: space.space1),
                Text(
                  budgetLine,
                  style: text.label.copyWith(
                    color: overBudget ? colors.alert : colors.text2,
                  ),
                ),
              ],
              if (deltaRatio != null) ...[
                SizedBox(height: space.space2),
                _ComparisonPill(
                  deltaRatio: deltaRatio,
                  previousMonthLabel: prevMonthShort,
                ),
              ],
              SizedBox(height: space.space3),
              SpendChart(
                days: month.dailySpend,
                height: compact ? 48 : 92,
                barColor: colors.ink,
                pastThroughIndex: pastThroughIndex,
                gridColor: colors.line,
              ),
              if (!compact && resolvedMonthKey != null) ...[
                SizedBox(height: space.space1),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (final day in spendAxisDays(resolvedMonthKey))
                      Text(
                        '$day',
                        style: text.small.copyWith(color: colors.text3),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        SizedBox(height: space.space3),
        Row(
          children: [
            Expanded(
              child: _StatTile(
                label: 'Income',
                paisa: month.totals.income,
                compact: compact,
              ),
            ),
            SizedBox(width: space.space3),
            Expanded(
              child: _StatTile(
                label: 'Net',
                paisa: month.totals.net,
                signed: month.totals.net > 0,
                negative: month.totals.net < 0,
                compact: compact,
              ),
            ),
          ],
        ),
      ],
    );
  }

  static String _shortMonthName(String monthKey) {
    const shortNames = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final m = int.tryParse(monthKey.split('-').last) ?? 1;
    return shortNames[(m - 1).clamp(0, 11)];
  }
}

class _ComparisonPill extends StatelessWidget {
  const _ComparisonPill({
    required this.deltaRatio,
    required this.previousMonthLabel,
  });

  final double deltaRatio;
  final String previousMonthLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final pct = (deltaRatio.abs() * 100).round();
    final icon = deltaRatio > 0
        ? LucideIcons.arrowUp
        : deltaRatio < 0
        ? LucideIcons.arrowDown
        : LucideIcons.minus;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: space.space2,
        vertical: space.space1,
      ),
      decoration: BoxDecoration(
        color: colors.surface2,
        borderRadius: BorderRadius.circular(radius.chip),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: colors.ink),
          SizedBox(width: space.space1),
          Text(
            '$pct% vs $previousMonthLabel',
            style: text.caption.copyWith(color: colors.ink),
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.paisa,
    this.signed = false,
    this.negative = false,
    this.compact = false,
  });

  final String label;
  final int paisa;
  final bool signed;
  final bool negative;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final prefix = signed ? '+' : '';

    return Container(
      padding: compact
          ? EdgeInsets.all(space.space3)
          : EdgeInsets.symmetric(
              horizontal: space.space4,
              vertical: space.space3,
            ),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(radius.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: text.labelS.copyWith(color: colors.text2)),
          SizedBox(height: space.space1),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              '$prefix${formatPaisa(paisa)}',
              style: text.section.copyWith(
                color: negative ? colors.alert : colors.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
