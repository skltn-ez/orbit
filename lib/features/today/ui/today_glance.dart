import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/money/paisa.dart';
import '../../../core/theme/orbit_theme.dart';
import '../providers/today_providers.dart';

/// The 2-column glance row under the hero: Fuel and Wallet.
///
/// Each block is owned by its area colour and switches to that tab on tap.
class TodayGlanceRow extends StatelessWidget {
  const TodayGlanceRow({super.key});

  @override
  Widget build(BuildContext context) {
    final space = context.orbitSpace;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Expanded(child: _FuelBlock()),
        SizedBox(width: space.space3),
        const Expanded(child: _WalletBlock()),
      ],
    );
  }
}

class _FuelBlock extends ConsumerWidget {
  const _FuelBlock();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final fuel = ref.watch(todayFuelProvider).value;
    return _GlanceBlock(
      key: const Key('glance-fuel'),
      color: colors.food,
      icon: LucideIcons.utensils,
      label: 'Fuel',
      number: fuel?.number,
      numberIsWord: fuel?.numberIsWord ?? false,
      caption: fuel?.caption,
      onTap: () => context.go('/fuel'),
    );
  }
}

class _WalletBlock extends ConsumerWidget {
  const _WalletBlock();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final spend = ref.watch(todaySpendProvider).value;
    return _GlanceBlock(
      key: const Key('glance-wallet'),
      color: colors.money,
      icon: LucideIcons.wallet,
      label: 'Wallet',
      number: spend == null ? null : formatPaisa(spend.expensePaisa),
      caption: 'spent today',
      onTap: () => context.go('/wallet'),
    );
  }
}

/// One glance block: label + icon on top, the number at the bottom, a
/// caption under it. Tall enough to read as a block, never overflowing.
class _GlanceBlock extends StatelessWidget {
  const _GlanceBlock({
    required this.color,
    required this.icon,
    required this.label,
    required this.number,
    required this.caption,
    required this.onTap,
    this.numberIsWord = false,
    super.key,
  });

  final Color color;
  final IconData icon;
  final String label;
  final String? number;
  final String? caption;
  final VoidCallback onTap;

  /// The number is a word ("Log food") and takes the row-title style.
  final bool numberIsWord;

  /// Minimum block height from the mockup.
  static const double minHeight = 112;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Material(
      color: color,
      borderRadius: BorderRadius.circular(radius.radiusLg),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: minHeight),
          padding: EdgeInsets.all(space.space4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: text.label.copyWith(color: colors.onBlock),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Icon(icon, size: 16, color: colors.onBlock),
                ],
              ),
              SizedBox(height: space.space4),
              if (number != null)
                Text(
                  number!,
                  style:
                      (numberIsWord ? text.rowTitle : text.blockNumber)
                          .copyWith(color: colors.onBlock),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              if (caption != null) ...[
                SizedBox(height: space.space1),
                Text(
                  caption!,
                  style: text.caption.copyWith(color: colors.onBlock),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
