import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/orbit_card.dart';
import '../providers/plan_providers.dart';

/// "Next up" — the next block today that has not started yet.
///
/// Reads [nextUpProvider] directly so the Plan tab and a Coach card can
/// never disagree about what is next.
class PlanNextUpCard extends ConsumerWidget {
  const PlanNextUpCard({this.cardKey, super.key});

  final Key? cardKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final nextAsync = ref.watch(nextUpProvider);

    final next = nextAsync.value;
    final label = nextAsync.hasValue
        ? (next == null
              ? 'Nothing left today'
              : 'Next up · ${next.name} ${formatMinutes(next.startMinute)}')
        : 'Next up · …';

    return OrbitCard(
      key: cardKey ?? const Key('plan-next-up'),
      child: Row(
        children: [
          Icon(LucideIcons.clock, size: 18, color: colors.train),
          SizedBox(width: space.space2),
          Expanded(
            child: Text(label, style: text.body.copyWith(color: colors.ink)),
          ),
        ],
      ),
    );
  }
}
