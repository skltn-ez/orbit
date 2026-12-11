import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/db/app_database.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/kathmandu_day.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/orbit_card.dart';
import '../../../core/widgets/segmented_selector.dart';
import '../data/fuel_repository.dart';
import '../engine/fuel_engine.dart';
import '../providers/fuel_providers.dart';
import 'fuel_format.dart';
import 'weight_chart.dart';
import 'weight_sheet.dart';

/// Weight history: range toggle (30 / 90 / all), trend chart with the 7-day
/// average, entry list with edit and delete-with-undo.
class WeightScreen extends ConsumerStatefulWidget {
  const WeightScreen({super.key});

  @override
  ConsumerState<WeightScreen> createState() => _WeightScreenState();
}

class _WeightScreenState extends ConsumerState<WeightScreen> {
  /// 30, 90, or null = all time.
  int? _rangeDays = 30;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final entriesAsync = ref.watch(allWeightEntriesProvider);
    final clock = ref.watch(clockProvider);
    final today = KathmanduDay.dayKey(clock());

    return Scaffold(
      backgroundColor: colors.ground,
      body: SafeArea(
        child: entriesAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('$e')),
          data: (entries) {
            final fromDay = switch (_rangeDays) {
              30 => addDays(today, -29),
              90 => addDays(today, -89),
              _ => entries.isEmpty ? today : entries.last.day,
            };
            final infos = [
              for (final e in entries)
                WeightEntryInfo(day: e.day, weightGrams: e.weightGrams),
            ];
            final series = weightSeries(infos, fromDay, today);
            final ma = calendarAverageGrams(series);
            final mm = minMaxGrams(series);
            final latest = entries.isEmpty ? null : entries.first;
            final delta = series.length < 2
                ? null
                : series.last.weightGrams - series.first.weightGrams;

            return ListView(
              padding: EdgeInsets.symmetric(
                horizontal: space.space5,
                vertical: space.space4,
              ),
              children: [
                Row(
                  children: [
                    IconButton(
                      icon: Icon(LucideIcons.arrowLeft, color: colors.ink),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    Expanded(
                      child: Text(
                        'Weight',
                        style: text.pageTitle.copyWith(
                          color: colors.ink,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: space.space2),

                // ---- chart card ----
                OrbitCard(
                  borderRadius: radius.hero,
                  padding: EdgeInsets.all(space.space5),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Latest',
                                  style: text.label.copyWith(
                                    color: colors.text2,
                                  ),
                                ),
                                Text(
                                  latest == null
                                      ? '-'
                                      : '${formatWeightKg(latest.weightGrams)} kg',
                                  style: text.heroNumber.copyWith(
                                    color: colors.ink,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                _rangeLabel(_rangeDays),
                                style: text.small.copyWith(
                                  color: colors.text2,
                                ),
                              ),
                              Text(
                                delta == null
                                    ? '-'
                                    : fuelSignedKgLabel(delta),
                                style: text.cardTitle.copyWith(
                                  color: colors.ink,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      SizedBox(height: space.space4),
                      SegmentedSelector(
                        segments: const [
                          OrbitSegment(label: '30 days'),
                          OrbitSegment(label: '90 days'),
                          OrbitSegment(label: 'All'),
                        ],
                        selectedIndex: switch (_rangeDays) {
                          30 => 0,
                          90 => 1,
                          _ => 2,
                        },
                        accentColor: colors.accent,
                        onSelected: (i) => setState(
                          () => _rangeDays = switch (i) {
                            0 => 30,
                            1 => 90,
                            _ => null,
                          },
                        ),
                      ),
                      SizedBox(height: space.space4),
                      if (series.isEmpty)
                        Padding(
                          padding: EdgeInsets.symmetric(vertical: space.space6),
                          child: Center(
                            child: Text(
                              'No weigh-ins in this range.',
                              style: text.body.copyWith(color: colors.muted),
                            ),
                          ),
                        )
                      else ...[
                        WeightChart(points: series, movingAverage: ma),
                        SizedBox(height: space.space2),
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _LegendSwatch(color: colors.ink),
                            SizedBox(width: space.space1),
                            Text(
                              '7-day average',
                              style: text.small.copyWith(color: colors.text2),
                            ),
                            SizedBox(width: space.space4),
                            _LegendSwatch(color: colors.text3),
                            SizedBox(width: space.space1),
                            Text(
                              'Daily',
                              style: text.small.copyWith(color: colors.text2),
                            ),
                          ],
                        ),
                        SizedBox(height: space.space2),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Low ${mm.minGrams == null ? '-' : formatWeightKg(mm.minGrams!)} kg',
                                style: text.caption.copyWith(color: colors.text2),
                              ),
                            ),
                            Text(
                              'High ${mm.maxGrams == null ? '-' : formatWeightKg(mm.maxGrams!)} kg',
                              style: text.caption.copyWith(color: colors.text2),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                SizedBox(height: space.space4),

                // ---- entries ----
                Text(
                  'Entries',
                  style: text.section.copyWith(color: colors.ink),
                ),
                SizedBox(height: space.space2),
                if (entries.isEmpty)
                  Text(
                    'No weigh-ins yet — log your first from the Fuel tab.',
                    style: text.body.copyWith(color: colors.muted),
                  )
                else
                  OrbitCard(
                    borderRadius: radius.card,
                    padding: EdgeInsets.symmetric(horizontal: space.space4),
                    child: Column(
                      children: [
                        for (var i = 0; i < entries.length; i++)
                          _WeightRow(
                            entry: entries[i],
                            showDivider: i < entries.length - 1,
                            onEdit: () => _edit(entries[i]),
                          ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  static String _rangeLabel(int? days) => switch (days) {
        30 => 'Last 30 days',
        90 => 'Last 90 days',
        _ => 'All time',
      };

  Future<void> _edit(WeightEntry e) async {
    await WeightSheet.show(
      context,
      day: e.day,
      existingGrams: e.weightGrams,
    );
  }
}

class _LegendSwatch extends StatelessWidget {
  const _LegendSwatch({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    // Values file: 14 px wide swatch; a 2 px stroke sample.
    return SizedBox(
      width: 14,
      height: 2,
      child: ColoredBox(color: color),
    );
  }
}

/// One weigh-in: day, kg, trash. Tap edits. 48 px row, divider in
/// `surface2` except on the last row.
class _WeightRow extends ConsumerWidget {
  const _WeightRow({
    required this.entry,
    required this.showDivider,
    required this.onEdit,
  });

  final WeightEntry entry;
  final bool showDivider;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;

    return InkWell(
      onTap: onEdit,
      child: Container(
        height: 48,
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: showDivider ? colors.surface2 : Colors.transparent,
            ),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                fuelDateLabel(entry.day),
                style: text.bodyM.copyWith(
                  color: colors.text2,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              '${formatWeightKg(entry.weightGrams)} kg',
              style: text.bodyM.copyWith(
                color: colors.ink,
                fontWeight: FontWeight.w800,
              ),
            ),
            SizedBox(width: space.space2),
            IconButton(
              icon: Icon(LucideIcons.trash2, color: colors.alert, size: 18),
              onPressed: () => _delete(context, ref),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final entry = this.entry;
    final repo = ref.read(fuelRepositoryProvider);
    await repo.deleteWeightEntry(entry.id);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Deleted ${entry.day} weigh-in'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => repo.upsertWeightEntry(
            day: entry.day,
            weightGrams: entry.weightGrams,
          ),
        ),
      ),
    );
  }
}
