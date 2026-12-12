import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/money/paisa.dart';
import '../../../core/theme/orbit_sizes.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/orbit_glyph.dart';
import '../providers/today_providers.dart';

/// The 2-column glance row under the hero: Fuel and Wallet.
///
/// Mono: both blocks are plain `surface` cards with `ink` / `text2` text, no
/// area colour. Each block switches to its tab on tap.
class TodayGlanceRow extends StatelessWidget {
  const TodayGlanceRow({super.key});

  @override
  Widget build(BuildContext context) {
    final space = context.orbitSpace;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Expanded(child: _FuelBlock()),
          SizedBox(width: space.space3),
          const Expanded(child: _WalletBlock()),
        ],
      ),
    );
  }
}

class _FuelBlock extends ConsumerWidget {
  const _FuelBlock();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fuel = ref.watch(todayFuelProvider).value;
    return _GlanceBlock(
      key: const Key('glance-fuel'),
      icon: OrbitGlyph(
        icon: null,
        fallback: LucideIcons.utensils,
        size: _GlanceBlock.iconSize,
      ),
      label: 'Fuel',
      number: fuel?.number,
      caption: fuel?.caption,
      onTap: () => context.go('/fuel'),
    );
  }
}

class _WalletBlock extends ConsumerWidget {
  const _WalletBlock();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final spend = ref.watch(todaySpendProvider).value;
    return _GlanceBlock(
      key: const Key('glance-wallet'),
      icon: OrbitGlyph(
        icon: null,
        fallback: LucideIcons.wallet,
        size: _GlanceBlock.iconSize,
      ),
      label: 'Wallet',
      number: spend == null ? null : formatPaisa(spend.expensePaisa),
      caption: 'spent today',
      onTap: () => context.go('/wallet'),
    );
  }
}

/// One glance block: icon tile and label on top, the number below, a caption
/// under it. Both blocks in the row stretch to the same height.
class _GlanceBlock extends StatelessWidget {
  const _GlanceBlock({
    required this.icon,
    required this.label,
    required this.number,
    required this.caption,
    required this.onTap,
    super.key,
  });

  final Widget icon;
  final String label;
  final String? number;
  final String? caption;
  final VoidCallback onTap;

  /// Icon tile edge (mockup: 28 px) and glyph size inside it.
  static const double tileSize = OrbitSizes.glanceTile;
  static const double iconSize = 15;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final shape = orbitShape(radius.card);

    return Material(
      color: colors.surface,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        customBorder: shape,
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.all(OrbitSizes.glancePad),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    width: tileSize,
                    height: tileSize,
                    decoration: ShapeDecoration(
                      color: colors.surface2,
                      shape: orbitShape(radius.iconTile),
                    ),
                    child: icon,
                  ),
                  SizedBox(width: space.space2),
                  Expanded(
                    child: Text(
                      label,
                      style: text.label.copyWith(color: colors.text2),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              SizedBox(height: space.space3),
              if (number != null)
                Text(
                  number!,
                  style: text.section.copyWith(
                    color: colors.ink,
                    fontSize: OrbitSizes.glanceValue,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              if (caption != null) ...[
                SizedBox(height: space.space1),
                Text(
                  caption!,
                  style: text.caption.copyWith(color: colors.text2),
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
