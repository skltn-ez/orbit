import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/db/app_database.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/kathmandu_day.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/segmented_selector.dart';
import '../data/fuel_repository.dart';
import '../engine/fuel_engine.dart';
import '../providers/fuel_providers.dart';
import 'fuel_format.dart';
import 'weight_chart.dart';
import 'weight_sheet.dart';

/// Weight history: range toggle (30 / 90 / all), trend chart, entry list
/// with edit and delete-with-undo.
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
            final ma = movingAverageGrams(series);
            final mm = minMaxGrams(series);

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
                        style: text.screenTitle.copyWith(color: colors.ink),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: space.space2),

                // Range toggle.
                SegmentedSelector(
                  segments: const [
                    OrbitSegment(label: '30d'),
                    OrbitSegment(label: '90d'),
                    OrbitSegment(label: 'All'),
                  ],
                  selectedIndex: switch (_rangeDays) {
                    30 => 0,
                    90 => 1,
                    _ => 2,
                  },
                  accentColor: colors.food,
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
                  WeightChart(points: series, movingAverage: ma, height: 140),
                  SizedBox(height: space.space2),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Low ${mm.minGrams == null ? '-' : formatWeightKg(mm.minGrams!)} kg',
                        style: text.caption.copyWith(color: colors.muted),
                      ),
                      Text(
                        'High ${mm.maxGrams == null ? '-' : formatWeightKg(mm.maxGrams!)} kg',
                        style: text.caption.copyWith(color: colors.muted),
                      ),
                    ],
                  ),
                  SizedBox(height: space.space4),
                ],

                // Entry list, newest first.
                for (final e in entries) ...[
                  _WeightRow(entry: e, onEdit: () => _edit(e)),
                  SizedBox(height: space.space2),
                ],
                if (entries.isEmpty)
                  Text(
                    'No weigh-ins yet — log your first from the Fuel tab.',
                    style: text.body.copyWith(color: colors.muted),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _edit(WeightEntry e) async {
    await WeightSheet.show(
      context,
      day: e.day,
      existingGrams: e.weightGrams,
    );
  }
}

class _WeightRow extends ConsumerWidget {
  const _WeightRow({required this.entry, required this.onEdit});

  final WeightEntry entry;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(radius.radiusMd),
      child: InkWell(
        onTap: onEdit,
        borderRadius: BorderRadius.circular(radius.radiusMd),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: space.space4,
            vertical: space.space3,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  fuelDateLabel(entry.day),
                  style: text.body.copyWith(color: colors.muted),
                ),
              ),
              Text(
                '${formatWeightKg(entry.weightGrams)} kg',
                style: text.rowTitle.copyWith(color: colors.ink),
              ),
              IconButton(
                icon: Icon(LucideIcons.trash2, color: colors.alert, size: 18),
                onPressed: () => _delete(context, ref),
              ),
            ],
          ),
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
