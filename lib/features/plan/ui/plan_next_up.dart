import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/orbit_card.dart';
import '../providers/plan_providers.dart';

/// "Next up" — the block running right now, or the next one that has not
/// started yet.
///
/// Reads [planNowUpProvider] directly so the Plan tab, the Today card and a
/// Coach card can never disagree about what is next — a running block shows
/// "Now · … until HH:MM" instead of falling through to "Nothing left today".
class PlanNextUpCard extends ConsumerWidget {
  const PlanNextUpCard({this.cardKey, super.key});

  final Key? cardKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final upAsync = ref.watch(planNowUpProvider);

    final up = upAsync.value;
    final label = !upAsync.hasValue
        ? 'Next up · …'
        : up == null
        ? 'Nothing left today'
        : up.isRunning
        ? 'Now · ${up.occurrence.name} until '
              '${formatMinutes(up.occurrence.endMinute)}'
        : 'Next up · ${up.occurrence.name} '
              '${formatMinutes(up.occurrence.startMinute)}';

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
