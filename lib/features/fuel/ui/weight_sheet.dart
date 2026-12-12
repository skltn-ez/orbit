import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart';
import '../../../core/theme/orbit_sizes.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/kathmandu_day.dart';
import '../../../core/widgets/orbit_sheet.dart';
import '../data/fuel_repository.dart';
import '../engine/fuel_engine.dart';
import '../providers/fuel_providers.dart';
import 'fuel_format.dart';

/// One stepper tap moves the value by 0.1 kg.
const int _stepGrams = 100;

/// Fallback starting value when there is no earlier weigh-in to seed from.
const int _fallbackGrams = 70000;

/// Bottom sheet for logging or editing one day's weigh-in.
///
/// Input is kg with one decimal ("72.4" -> 72400 g). Valid range
/// 20.0–300.0 kg. Saving again for the same day replaces the row
/// (UNIQUE(day) + insertOrReplace in the repository).
///
/// The value moves with the -/+ steppers (0.1 kg) or can be typed. The
/// yesterday and 7-day average tiles come from the saved weigh-ins.
class WeightSheet extends ConsumerStatefulWidget {
  const WeightSheet({required this.day, this.existingGrams, super.key});

  /// 'YYYY-MM-DD' the weigh-in belongs to.
  final String day;

  /// Existing weigh-in in grams (edit mode prefill).
  final int? existingGrams;

  static Future<void> show(
    BuildContext context, {
    required String day,
    int? existingGrams,
  }) {
    return showOrbitSheet<void>(
      context,
      builder: (_) => WeightSheet(day: day, existingGrams: existingGrams),
    );
  }

  @override
  ConsumerState<WeightSheet> createState() => _WeightSheetState();
}

class _WeightSheetState extends ConsumerState<WeightSheet> {
  final _controller = TextEditingController();
  String? _error;
  bool _seeded = false;

  @override
  void initState() {
    super.initState();
    final g = widget.existingGrams;
    if (g != null) {
      _controller.text = formatWeightKg(g);
      _seeded = true;
    } else {
      final loaded = ref.read(allWeightEntriesProvider).valueOrNull;
      if (loaded != null) _seedFrom(loaded);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Current value in grams, or null when the field does not parse.
  int? get _grams => parseWeightKg(_controller.text);

  void _step(int delta) {
    final base = _grams ?? _fallbackGrams;
    final next = (base + delta).clamp(
      (minWeightKg * 1000).round(),
      (maxWeightKg * 1000).round(),
    );
    setState(() {
      _error = null;
      _controller.text = formatWeightKg(next);
    });
  }

  Future<void> _save() async {
    final grams = _grams;
    if (grams == null) {
      setState(
        () => _error =
            'Enter a weight between ${minWeightKg.toStringAsFixed(0)} and '
            '${maxWeightKg.toStringAsFixed(0)} kg.',
      );
      return;
    }
    await ref
        .read(fuelRepositoryProvider)
        .upsertWeightEntry(day: widget.day, weightGrams: grams);
    if (mounted) Navigator.of(context).pop();
  }

  /// Seeds a new entry once the saved weigh-ins have loaded: the value
  /// from the day before, else the latest weigh-in before this day.
  /// Waits for a non-empty list, so a later load can still seed it.
  void _seedFrom(List<WeightEntry> entries) {
    if (_seeded || entries.isEmpty) return;
    _seeded = true;
    final byDay = {for (final e in entries) e.day: e.weightGrams};
    final seed =
        byDay[addDays(widget.day, -1)] ??
        weightOnOrBefore([
          for (final e in entries)
            WeightEntryInfo(day: e.day, weightGrams: e.weightGrams),
        ], widget.day)?.weightGrams;
    if (seed != null) _controller.text = formatWeightKg(seed);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    ref.listen<AsyncValue<List<WeightEntry>>>(allWeightEntriesProvider, (
      _,
      next,
    ) {
      final list = next.valueOrNull;
      if (list != null && !_seeded) setState(() => _seedFrom(list));
    });

    final entries =
        ref.watch(allWeightEntriesProvider).valueOrNull ??
        const <WeightEntry>[];
    final byDay = {for (final e in entries) e.day: e.weightGrams};

    final today = KathmanduDay.dayKey(ref.watch(clockProvider)());
    final yesterdayGrams = byDay[addDays(widget.day, -1)];
    final avgGrams = _sevenDayAverage(byDay, widget.day);

    final current = _grams;
    final deltaLine = (current == null || yesterdayGrams == null)
        ? 'No weigh-in yesterday.'
        : _deltaLabel(current - yesterdayGrams);

    final dateValue = widget.day == today
        ? 'Today, ${fuelDateLabel(widget.day).split(', ').last}'
        : fuelDateLabel(widget.day);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Center(
          child: Padding(
            padding: EdgeInsets.only(top: space.space3, bottom: space.space2),
            child: Container(
              width: OrbitSizes.sheetHandleWidth,
              height: OrbitSizes.sheetHandleHeight,
              decoration: BoxDecoration(
                color: colors.line,
                borderRadius: BorderRadius.circular(
                  OrbitSizes.sheetHandleHeight / 2,
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            space.space5,
            space.space2,
            space.space3,
            space.space3,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Log weight',
                  style: text.sheetTitle.copyWith(color: colors.ink),
                ),
              ),
              Material(
                color: colors.surface2,
                shape: orbitShape(radius.segTrack),
                child: SizedBox(
                  width: OrbitSizes.controlCompact,
                  height: OrbitSizes.controlCompact,
                  child: IconButton(
                    tooltip: 'Close',
                    padding: EdgeInsets.zero,
                    icon: Icon(
                      Icons.close,
                      size: OrbitSizes.iconMedium,
                      color: colors.ink,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ),
              ),
            ],
          ),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              space.space5,
              space.space2,
              space.space5,
              space.space3,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Stepper: -0.1 / value / +0.1.
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _StepButton(
                      label: '−',
                      semanticsLabel: 'Minus 0.1 kg',
                      onTap: () => _step(-_stepGrams),
                    ),
                    SizedBox(width: space.space4),
                    Flexible(
                      child: IntrinsicWidth(
                        child: TextField(
                          key: const Key('weight-kg'),
                          controller: _controller,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                              RegExp(r'[0-9.,]'),
                            ),
                          ],
                          autofocus: true,
                          textAlign: TextAlign.center,
                          style: text.heroNumber.copyWith(
                            color: colors.ink,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                          decoration: InputDecoration(
                            hintText: '72.4',
                            hintStyle: text.heroNumber.copyWith(
                              color: colors.text2,
                            ),
                            isDense: true,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                          ),
                          onChanged: (_) => setState(() => _error = null),
                          onSubmitted: (_) => _save(),
                        ),
                      ),
                    ),
                    SizedBox(width: space.space2),
                    Text(
                      'kg',
                      style: text.rowTitle.copyWith(color: colors.text2),
                    ),
                    SizedBox(width: space.space4),
                    _StepButton(
                      label: '+',
                      semanticsLabel: 'Plus 0.1 kg',
                      onTap: () => _step(_stepGrams),
                    ),
                  ],
                ),
                if (_error != null) ...[
                  SizedBox(height: space.space2),
                  Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: text.caption.copyWith(color: colors.alert),
                  ),
                ],
                SizedBox(height: space.space2),
                Text(
                  deltaLine,
                  textAlign: TextAlign.center,
                  style: text.label.copyWith(color: colors.text2),
                ),
                SizedBox(height: space.space4),

                // Yesterday and 7-day average tiles.
                Row(
                  children: [
                    Expanded(
                      child: _StatTile(
                        value: _kgLabel(yesterdayGrams),
                        label: 'Yesterday',
                      ),
                    ),
                    SizedBox(width: space.space2),
                    Expanded(
                      child: _StatTile(
                        value: _kgLabel(avgGrams),
                        label: '7-day average',
                      ),
                    ),
                  ],
                ),
                SizedBox(height: space.space3),

                // Date: the day this sheet was opened for.
                Container(
                  height: OrbitSizes.controlHeight,
                  padding: EdgeInsets.symmetric(horizontal: space.space4),
                  decoration: ShapeDecoration(
                    color: colors.surface2,
                    shape: orbitShape(radius.card),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Date',
                          style: text.bodyStrong.copyWith(color: colors.text2),
                        ),
                      ),
                      Text(
                        dateValue,
                        style: text.bodyStrong.copyWith(color: colors.ink),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: space.space3),
                Text(
                  "One entry per day. Saving again replaces today's.",
                  textAlign: TextAlign.center,
                  style: text.caption.copyWith(color: colors.text3),
                ),
              ],
            ),
          ),
        ),

        // Footer: divider and the white Save weight CTA.
        Container(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: colors.surface2)),
          ),
          padding: EdgeInsets.fromLTRB(
            space.space5,
            space.space3,
            space.space5,
            space.space5 + MediaQuery.of(context).viewInsets.bottom,
          ),
          child: Material(
            color: colors.accent,
            shape: orbitShape(radius.hero),
            child: InkWell(
              customBorder: orbitShape(radius.hero),
              onTap: _save,
              child: SizedBox(
                width: double.infinity,
                height: OrbitSizes.controlTall,
                child: Center(
                  child: Text(
                    'Save weight',
                    style: text.cardTitle.copyWith(
                      color: colors.onAccent,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Mean of the weigh-ins in the 7 days before [day] that have an entry.
  /// Days without an entry are skipped, not counted as zero.
  static int? _sevenDayAverage(Map<String, int> byDay, String day) {
    final values = <int>[];
    for (var i = 1; i <= 7; i++) {
      final g = byDay[addDays(day, -i)];
      if (g != null) values.add(g);
    }
    if (values.isEmpty) return null;
    final sum = values.fold<int>(0, (a, b) => a + b);
    return (sum / values.length).round();
  }

  static String _kgLabel(int? grams) =>
      grams == null ? '—' : '${formatWeightKg(grams)} kg';

  /// "−0.4 kg since yesterday"; "±0.0" when the change rounds to zero.
  static String _deltaLabel(int deltaGrams) {
    if (deltaGrams.abs() < 50) return '±0.0 kg since yesterday';
    return '${fuelSignedKgLabel(deltaGrams)} since yesterday';
  }
}

/// -/+ stepper button: 52 square, surface2 fill.
class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.label,
    required this.semanticsLabel,
    required this.onTap,
  });

  final String label;
  final String semanticsLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final radius = context.orbitRadius;

    return Semantics(
      button: true,
      label: semanticsLabel,
      child: Material(
        color: colors.surface2,
        shape: orbitShape(radius.hero),
        child: InkWell(
          customBorder: orbitShape(radius.hero),
          onTap: onTap,
          child: SizedBox(
            width: OrbitSizes.controlTall,
            height: OrbitSizes.controlTall,
            child: Center(
              child: Text(
                label,
                style: text.section.copyWith(color: colors.ink),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Stat tile: value over a muted label, surface2 fill.
class _StatTile extends StatelessWidget {
  const _StatTile({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: space.space4,
        vertical: space.space3,
      ),
      decoration: ShapeDecoration(
        color: colors.surface2,
        shape: orbitShape(radius.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: text.section.copyWith(color: colors.ink)),
          SizedBox(height: space.space1 / 2),
          Text(label, style: text.caption.copyWith(color: colors.text2)),
        ],
      ),
    );
  }
}
