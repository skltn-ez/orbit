import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/db/app_database.dart';
import '../../../core/money/paisa.dart';
import '../../../core/time/clock.dart';
import '../../../core/prefs/prefs_providers.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/appear_on_mount.dart';
import '../../../core/widgets/create_menu.dart';
import '../../../core/widgets/orbit_button.dart';
import '../../../core/widgets/orbit_glyph.dart';
import '../../../core/widgets/orbit_header_button.dart';
import '../../../features/shell/empty_tab_scaffold.dart';
import '../providers/wallet_providers.dart';
import 'transaction_sheet.dart';
import 'wallet_breakdown_card.dart';
import 'wallet_budget_card.dart';
import 'wallet_format.dart';
import 'wallet_summary_card.dart';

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
        // Speed dial (spec 9.4): Expense above, Income left, both preset
        // the Add transaction sheet. Full-bleed so the scrim covers the
        // screen; the FAB itself sits where AddFab sits on other tabs.
        Positioned.fill(
          child: CreateMenu(
            label: 'Add transaction',
            compact: true,
            bottom:
                EmptyTabScaffold.navBarReserve -
                OrbitNavBarReserve.inset +
                OrbitNavBarReserve.gap,
            hapticsEnabled: ref.watch(prefsProvider).value?.haptics ?? true,
            rowItems: [
              CreateMenuItem(
                icon: LucideIcons.arrowDownLeft,
                label: 'Add income',
                onTap: () => TransactionSheet.show(
                  context,
                  day: walletDayKeyOf(ref.read(clockProvider)()),
                  kind: 'income',
                ),
              ),
            ],
            columnItems: [
              CreateMenuItem(
                icon: LucideIcons.arrowUpRight,
                label: 'Add expense',
                onTap: () => TransactionSheet.show(
                  context,
                  day: walletDayKeyOf(ref.read(clockProvider)()),
                  kind: 'expense',
                ),
              ),
            ],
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
                    style: text.tabTitle.copyWith(color: colors.ink),
                  ),
                ),
                PopupMenuButton<String>(
                  key: const Key('wallet-menu'),
                  // The shared button is the visual trigger; IgnorePointer
                  // lets the tap fall through to this menu's own gesture.
                  child: IgnorePointer(
                    child: OrbitHeaderButton(
                      icon: LucideIcons.moreHorizontal,
                      label: 'More',
                      onTap: () {},
                    ),
                  ),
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
                      style: text.cardTitle.copyWith(color: colors.ink),
                    ),
                  ),
                ),
                IconButton(
                  key: const Key('month-next'),
                  icon: Icon(
                    LucideIcons.chevronRight,
                    color: onNext == null ? colors.disabled : colors.ink,
                  ),
                  onPressed: onNext,
                ),
                if (!isCurrent)
                  OrbitButton(
                    key: const Key('month-today'),
                    label: 'This month',
                    variant: OrbitButtonVariant.text,
                    size: OrbitButtonSize.compact,
                    onPressed: onCurrent,
                  ),
              ],
            ),
            SizedBox(height: space.space3),

            // ---- summary card ----
            WalletSummaryCard(
              month: m,
              monthKey: month,
              isCurrent: isCurrent,
              todayDayKey: today,
            ),
            SizedBox(height: space.space3),

            // ---- where it went ----
            if (m.totals.expense > 0 && m.expenseBreakdown.isNotEmpty) ...[
              WalletBreakdownCard(month: m, catById: catById),
              SizedBox(height: space.space3),
            ],

            // ---- budget card ----
            WalletBudgetCard(month: m, catById: catById),
            SizedBox(height: space.space3),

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
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          walletDayLabel(entry.key, today),
                          style: text.label.copyWith(color: colors.text2),
                        ),
                      ),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Text(
                            walletDayTotalLabel(entry.value),
                            style: text.label.copyWith(color: colors.text2),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                for (final t in entry.value) ...[
                  AppearOnMount(
                    key: ValueKey('txn-${t.id}'),
                    child: _TransactionRow(
                      txn: t,
                      category: catById[t.categoryId],
                    ),
                  ),
                  SizedBox(height: space.space3),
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
// Transaction row
// ---------------------------------------------------------------------------

class _TransactionRow extends ConsumerWidget {
  const _TransactionRow({required this.txn, this.category});

  /// Icon tile and glyph sizes from the Wallet values file (no token).
  static const double _tileSize = 40;
  static const double _iconSize = 18;

  final Transaction txn;
  final MoneyCategory? category;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final isIncome = txn.kind == 'income';

    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(radius.card),
      child: InkWell(
        onTap: () =>
            TransactionSheet.show(context, day: txn.day, existing: txn),
        borderRadius: BorderRadius.circular(radius.card),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: space.space4,
            vertical: space.space3,
          ),
          child: Row(
            children: [
              Container(
                width: _tileSize,
                height: _tileSize,
                decoration: BoxDecoration(
                  color: colors.line,
                  borderRadius: BorderRadius.circular(radius.iconTile),
                ),
                child: OrbitGlyph(
                  icon: category?.icon,
                  fallback: LucideIcons.tag,
                  size: _iconSize,
                  color: colors.ink,
                ),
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
                        style: text.caption.copyWith(color: colors.text2),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
              SizedBox(width: space.space2),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    isIncome
                        ? '+${formatPaisa(txn.amountPaisa)}'
                        : '−${formatPaisa(txn.amountPaisa)}',
                    style: text.rowTitle.copyWith(color: colors.ink),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
