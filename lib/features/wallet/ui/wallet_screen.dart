import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/db/app_database.dart';
import '../../../core/money/paisa.dart';
import '../../../core/time/clock.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/add_fab.dart';
import '../../../core/widgets/orbit_card.dart';
import '../../../features/shell/empty_tab_scaffold.dart';
import '../providers/wallet_providers.dart';
import 'spend_chart.dart';
import 'transaction_sheet.dart';
import 'wallet_format.dart';
import 'wallet_icons.dart';

/// Wallet — money in/out vs monthly budgets (Phase 4). Green `money` is
/// the owner colour; `alert` coral only for over-budget / negative net.
class WalletScreen extends ConsumerStatefulWidget {
  const WalletScreen({super.key});

  @override
  ConsumerState<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends ConsumerState<WalletScreen> {
  /// Viewed month 'YYYY-MM'; null = current month.
  String? _month;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final space = context.orbitSpace;
    final currentMonth = ref.watch(currentMonthProvider);
    final month = _month ?? currentMonth;
    final isCurrent = month == currentMonth;

    return Stack(
      children: [
        SafeArea(
          child: Padding(
            padding: EdgeInsets.only(
              left: space.space5,
              right: space.space5,
              top: space.space4,
              bottom: EmptyTabScaffold.navBarReserve,
            ),
            child: _WalletBody(
              month: month,
              currentMonth: currentMonth,
              isCurrent: isCurrent,
              onPrev: () => setState(() => _month = addMonths(month, -1)),
              onNext: isCurrent
                  ? null
                  : () => setState(() => _month = addMonths(month, 1)),
              onCurrent: () => setState(() => _month = null),
            ),
          ),
        ),
        Positioned(
          right: space.space5,
          bottom:
              EmptyTabScaffold.navBarReserve -
              OrbitNavBarReserve.inset +
              OrbitNavBarReserve.gap,
          child: AddFab(
            color: colors.money,
            label: 'Add transaction',
            onPressed: () => TransactionSheet.show(
              context,
              day: walletDayKeyOf(ref.read(clockProvider)()),
            ),
          ),
        ),
      ],
    );
  }
}

class _WalletBody extends ConsumerWidget {
  const _WalletBody({
    required this.month,
    required this.currentMonth,
    required this.isCurrent,
    required this.onPrev,
    required this.onNext,
    required this.onCurrent,
  });

  final String month;
  final String currentMonth;
  final bool isCurrent;
  final VoidCallback onPrev;
  final VoidCallback? onNext;
  final VoidCallback onCurrent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final monthAsync = ref.watch(walletMonthProvider(month));
    final catsAsync = ref.watch(allWalletCategoriesProvider);
    final catById = {
      for (final c in catsAsync.value ?? const <MoneyCategory>[]) c.id: c,
    };

    return monthAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('$e')),
      data: (m) {
        // Group transactions by day, preserving newest-first order.
        final byDay = <String, List<Transaction>>{};
        for (final t in m.transactions) {
          byDay.putIfAbsent(t.day, () => []).add(t);
        }
        final today = walletDayKeyOf(ref.watch(clockProvider)());

        return ListView(
          children: [
            // ---- header + overflow ----
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Wallet',
                    style: text.screenTitle.copyWith(color: colors.ink),
                  ),
                ),
                PopupMenuButton<String>(
                  key: const Key('wallet-menu'),
                  icon: Icon(LucideIcons.moreHorizontal, color: colors.ink),
                  onSelected: (v) {
                    if (v == 'manage') {
                      context.push('/wallet/manage');
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'manage',
                      child: Text('Manage categories & budgets'),
                    ),
                  ],
                ),
              ],
            ),
            SizedBox(height: space.space2),

            // ---- month nav ----
            Row(
              children: [
                IconButton(
                  key: const Key('month-prev'),
                  icon: Icon(LucideIcons.chevronLeft, color: colors.ink),
                  onPressed: onPrev,
                ),
                Expanded(
                  child: Center(
                    child: Text(
                      monthLabel(month),
                      style: text.rowTitle.copyWith(color: colors.ink),
                    ),
                  ),
                ),
                IconButton(
                  key: const Key('month-next'),
                  icon: Icon(
                    LucideIcons.chevronRight,
                    color: onNext == null ? colors.hairline : colors.ink,
                  ),
                  onPressed: onNext,
                ),
                if (!isCurrent)
                  TextButton(
                    key: const Key('month-today'),
                    onPressed: onCurrent,
                    child: const Text('This month'),
                  ),
              ],
            ),
            SizedBox(height: space.space3),

            // ---- summary card ----
            _SummaryCard(month: m),
            SizedBox(height: space.space4),

            // ---- budget card ----
            _BudgetCard(month: m, catById: catById),
            SizedBox(height: space.space4),

            // ---- transactions ----
            if (m.transactions.isEmpty)
              Padding(
                padding: EdgeInsets.symmetric(vertical: space.space6),
                child: Center(
                  child: Text(
                    isCurrent
                        ? 'No transactions yet this month.'
                        : 'No transactions in ${monthLabel(month)}.',
                    style: text.body.copyWith(color: colors.muted),
                  ),
                ),
              )
            else ...[
              for (final entry in byDay.entries) ...[
                Padding(
                  padding: EdgeInsets.only(
                    top: space.space3,
                    bottom: space.space1,
                  ),
                  child: Text(
                    walletDayLabel(entry.key, today),
                    style: text.caption.copyWith(color: colors.muted),
                  ),
                ),
                for (final t in entry.value) ...[
                  _TransactionRow(txn: t, category: catById[t.categoryId]),
                  SizedBox(height: space.space2),
                ],
              ],
            ],
            SizedBox(height: space.space2),
          ],
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Summary card: income / expense / net + daily spend chart
// ---------------------------------------------------------------------------

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.month});

  final WalletMonth month;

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

// ---------------------------------------------------------------------------
// Budget card: overall + per-category usage
// ---------------------------------------------------------------------------

class _BudgetCard extends ConsumerWidget {
  const _BudgetCard({required this.month, required this.catById});

  final WalletMonth month;
  final Map<int, MoneyCategory> catById;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final usage = month.overallUsage;
    final hasAnyBudget =
        usage.state != BudgetState.none || month.categoryUsages.isNotEmpty;

    return OrbitCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Budget', style: text.rowTitle.copyWith(color: colors.ink)),
          SizedBox(height: space.space3),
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
              SizedBox(height: space.space3),
            ],
            for (final cu in month.categoryUsages) ...[
              _UsageRow(
                label: catById[cu.categoryId]?.name ?? 'Category',
                spent: cu.usage.spent,
                limit: cu.usage.limit,
                state: cu.usage.state,
              ),
              SizedBox(height: space.space3),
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
    final ratio = limit <= 0 ? 0.0 : (spent / limit).clamp(0.0, 1.0);
    final barColor = switch (state) {
      BudgetState.over => colors.alert,
      BudgetState.warn => colors.food,
      _ => colors.money,
    };
    final remaining = limit - spent;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: text.caption.copyWith(color: colors.ink),
              ),
            ),
            Text(
              '${formatPaisa(spent)} / ${formatPaisa(limit)}',
              style: text.caption.copyWith(color: colors.muted),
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
          remaining >= 0
              ? '${formatPaisa(remaining)} left'
              : '${formatPaisa(-remaining)} over',
          style: text.caption.copyWith(
            color: state == BudgetState.over ? colors.alert : colors.muted,
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Transaction row
// ---------------------------------------------------------------------------

class _TransactionRow extends ConsumerWidget {
  const _TransactionRow({required this.txn, this.category});

  final Transaction txn;
  final MoneyCategory? category;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final isIncome = txn.kind == 'income';
    final iconName = category?.icon;
    final icon = walletIconFor(iconName);

    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(radius.radiusMd),
      child: InkWell(
        onTap: () =>
            TransactionSheet.show(context, day: txn.day, existing: txn),
        borderRadius: BorderRadius.circular(radius.radiusMd),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: space.space4,
            vertical: space.space3,
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: colors.ground,
                  borderRadius: BorderRadius.circular(radius.radiusSm),
                ),
                child: Icon(icon, size: 18, color: colors.money),
              ),
              SizedBox(width: space.space3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      category?.name ?? 'Uncategorized',
                      style: text.rowTitle.copyWith(color: colors.ink),
                    ),
                    if (txn.note != null && txn.note!.isNotEmpty)
                      Text(
                        txn.note!,
                        style: text.caption.copyWith(color: colors.muted),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
              Text(
                '${isIncome ? '+' : '−'}${formatPaisa(txn.amountPaisa)}',
                style: text.rowTitle.copyWith(
                  color: isIncome ? colors.money : colors.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
