import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/prefs/prefs_providers.dart';
import '../../../core/theme/orbit_sizes.dart';
import '../../../core/theme/orbit_theme.dart';
import '../providers/quote_providers.dart';
import '../providers/today_providers.dart';

/// The quote under Next up: one line, a 2px left rule, no author.
///
/// The quote is fixed for the Kathmandu day and moves one further on
/// tomorrow. Tapping shows the next one (in memory only). Hidden for a new
/// user with no habits yet, like the other Today cards, and hidden when the
/// `prefs.quotes` flag is off.
class TodayQuote extends ConsumerWidget {
  const TodayQuote({super.key});

  /// Gap above the widget (it hides itself, so the gap lives here).
  static const double topGap = 10;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final quotesOn = ref.watch(prefsProvider).value?.quotes ?? true;
    final hero = ref.watch(todayHeroProvider).value;
    // Same empty-state rule as the other Today cards: no habits, no quote.
    if (!quotesOn || hero == null || hero.scheduled == 0) {
      return const SizedBox.shrink();
    }
    final quote = ref.watch(todayQuoteProvider);

    return Padding(
      padding: EdgeInsets.only(top: space.space3),
      child: Semantics(
        button: true,
        label: 'Next quote',
        child: InkWell(
          key: const Key('today-quote'),
          onTap: () => ref.read(quoteOffsetProvider.notifier).state++,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: OrbitSizes.controlHeight,
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: OrbitSizes.quotePadV),
              child: Row(
                children: [
                  Container(
                    width: OrbitSizes.quoteRuleWidth,
                    height: OrbitSizes.quoteRuleHeight,
                    decoration: BoxDecoration(
                      color: colors.quoteRule,
                      borderRadius: BorderRadius.circular(
                        OrbitSizes.quoteRuleWidth,
                      ),
                    ),
                  ),
                  SizedBox(width: space.space3),
                  Expanded(
                    child: Text(
                      quote,
                      style: text.quote.copyWith(color: colors.quoteText),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
