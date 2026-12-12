import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/orbit_theme.dart';
import '../../../../core/time/day_key.dart';
import '../../../fuel/engine/fuel_engine.dart';
import '../../../fuel/providers/fuel_providers.dart';
import '../../../fuel/ui/weight_chart.dart';
import '../../../../core/widgets/segmented_selector.dart';

/// The `weight_trend` Coach card with its local 30/90-day toggle.
///
/// Same chart and numbers as the Fuel tab's [WeightTrendCard] — the series
/// is sliced from [allWeightEntriesProvider] for the chosen window, so
/// flipping the toggle recomputes on the phone with no Coach call.
class CoachWeightTrendCard extends ConsumerStatefulWidget {
  const CoachWeightTrendCard({this.initialDays = 30, this.cardKey, super.key});

  /// Window in days: 30 or 90 (registry-validated).
  final int initialDays;

  /// Test/find key on the chart column.
  final Key? cardKey;

  @override
  ConsumerState<CoachWeightTrendCard> createState() =>
      _CoachWeightTrendCardState();
}

class _CoachWeightTrendCardState extends ConsumerState<CoachWeightTrendCard> {
  late int _days = widget.initialDays == 90 ? 90 : 30;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;

    final entries = ref.watch(allWeightEntriesProvider).value;
    final today = ref.watch(dayKeyProvider);
    if (entries == null) {
      return Text(
        'Reading your weigh-ins…',
        style: text.caption.copyWith(color: colors.muted),
      );
    }

    final infos = [
      for (final e in entries) WeightEntryInfo(day: e.day, weightGrams: e.weightGrams),
    ];
    final series = weightSeries(infos, addDays(today, -(_days - 1)), today);

    return Column(
      key: widget.cardKey,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SegmentedSelector(
          segments: const [
            OrbitSegment(label: '30 days'),
            OrbitSegment(label: '90 days'),
          ],
          selectedIndex: _days == 90 ? 1 : 0,
          accentColor: colors.accent,
          onSelected: (index) =>
              setState(() => _days = index == 1 ? 90 : 30),
        ),
        SizedBox(height: space.space2),
        if (series.isEmpty)
          Text(
            'No weigh-ins in the last $_days days.',
            style: text.caption.copyWith(color: colors.muted),
          )
        else ...[
          WeightChart(
            points: series,
            movingAverage: movingAverageGrams(series),
            height: 88,
          ),
          SizedBox(height: space.space1),
          Builder(
            builder: (context) {
              final mm = minMaxGrams(series);
              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Low ${_kg(mm.minGrams)}',
                    style: text.caption.copyWith(color: colors.muted),
                  ),
                  Text(
                    'High ${_kg(mm.maxGrams)}',
                    style: text.caption.copyWith(color: colors.muted),
                  ),
                ],
              );
            },
          ),
        ],
      ],
    );
  }

  String _kg(int? grams) =>
      grams == null ? '-' : '${(grams / 1000).toStringAsFixed(1)} kg';
}
