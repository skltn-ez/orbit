import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/orbit_theme.dart';
import '../engine/fuel_engine.dart' show movingAverageGrams;
import '../providers/fuel_providers.dart';
import 'weight_chart.dart';

/// The last 30 days of weigh-ins: the [WeightChart] the Weight screen draws,
/// fed from the same [weightDashboardProvider] numbers.
class WeightTrendCard extends ConsumerWidget {
  const WeightTrendCard({this.cardKey, super.key});

  final Key? cardKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final dashboard = ref.watch(weightDashboardProvider).value;

    if (dashboard == null) {
      return Text(
        'Reading your weigh-ins…',
        style: text.caption.copyWith(color: colors.muted),
      );
    }
    if (dashboard.series30d.isEmpty) {
      return Text(
        'No weigh-ins in the last 30 days.',
        style: text.caption.copyWith(color: colors.muted),
      );
    }

    return Column(
      key: cardKey,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        WeightChart(
          points: dashboard.series30d,
          movingAverage: movingAverageGrams(dashboard.series30d),
          height: 88,
        ),
        SizedBox(height: space.space1),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Low ${_kg(dashboard.min30dGrams)}',
              style: text.caption.copyWith(color: colors.muted),
            ),
            Text(
              'High ${_kg(dashboard.max30dGrams)}',
              style: text.caption.copyWith(color: colors.muted),
            ),
          ],
        ),
      ],
    );
  }

  String _kg(int? grams) =>
      grams == null ? '-' : '${(grams / 1000).toStringAsFixed(1)} kg';
}
