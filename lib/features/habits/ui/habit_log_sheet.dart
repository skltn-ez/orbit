import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/db/app_database.dart';
import '../../../core/haptics.dart';
import '../../../core/theme/orbit_sizes.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/kathmandu_day.dart';
import '../../../core/widgets/orbit_glyph.dart';
import '../../../core/widgets/orbit_sheet.dart';
import '../../../core/widgets/orbit_stepper.dart';
import '../data/habit_repository.dart';
import '../engine/habit_engine.dart';

/// Bottom sheet for logging or fixing one habit on one day.
///
/// - check: "Mark done" / "Clear" buttons.
/// - count/duration: a slider with − / + steppers and quick chips — no
///   keyboard. Save / Clear; the header X or a drag closes.
///
/// [day] is a 'YYYY-MM-DD' key; [existingLog] is the current log for that
/// day (null = nothing logged yet).
class HabitLogSheet extends ConsumerStatefulWidget {
  const HabitLogSheet({
    required this.habit,
    required this.day,
    this.existingLog,
    super.key,
  });

  final Habit habit;
  final String day;
  final HabitLog? existingLog;

  /// Shows the sheet. Resolves when the sheet closes.
  static Future<void> show(
    BuildContext context, {
    required Habit habit,
    required String day,
    HabitLog? existingLog,
  }) {
    return showOrbitSheet<void>(
      context,
      builder: (_) =>
          HabitLogSheet(habit: habit, day: day, existingLog: existingLog),
    );
  }

  @override
  ConsumerState<HabitLogSheet> createState() => _HabitLogSheetState();
}

class _HabitLogSheetState extends ConsumerState<HabitLogSheet> {
  static const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  late int _value;

  Habit get _habit => widget.habit;
  bool get _isNumeric => _habit.kind == 'count' || _habit.kind == 'duration';
  bool get _isDuration => _habit.kind == 'duration';
  int get _target => _habit.target ?? 0;
  int get _step => _isDuration ? 5 : 1;

  /// Slider range: twice the target, or target + headroom — whichever is
  /// larger (count +5, duration +30).
  int get _sliderMax => _isDuration
      ? math.max(_target * 2, _target + 30)
      : math.max(_target * 2, _target + 5);

  /// Duration values always land on a 5-minute mark; count is whole units.
  int _snap(int raw) => _isDuration ? (raw / 5).round() * 5 : raw;

  HabitInfo get _info => HabitInfo(
    id: _habit.id,
    kind: _habit.kind,
    target: _habit.target,
    scheduleMask: _habit.scheduleMask,
    createdAtMs: _habit.createdAt,
    archivedAtMs: _habit.archivedAt,
    pausedFrom: _habit.pausedFrom,
    pausedUntil: _habit.pausedUntil,
  );

  /// Same "done" rule the Today tile's pop and stats use: today, scheduled,
  /// logged and meeting the target. Past-day edits never count.
  bool _doneOn(int value) {
    final day = widget.day;
    if (day != KathmanduDay.dayKey(ref.read(clockProvider)())) return false;
    return isScheduledDay(_info, day) && habitDayDone(_info, value);
  }

  @override
  void initState() {
    super.initState();
    _value = widget.existingLog?.value ?? 0;
  }

  /// "Today" for today's key, else "Sat 12 Dec" — never a raw day key.
  String get _subtitle {
    if (widget.day == KathmanduDay.dayKey(ref.read(clockProvider)())) {
      return 'Today';
    }
    final d = KathmanduDay.fromDayKey(widget.day);
    if (d == null) return widget.day;
    return '${_weekdays[d.weekday - 1]} ${d.day} ${_months[d.month - 1]}';
  }

  /// "/ 20 glasses" beside the big number; duration reads "/ 60 min".
  String get _targetText {
    if (_target <= 0) return '';
    final unit = _habit.unit;
    if (_isDuration) return '/ $_target ${unit ?? 'min'}';
    return unit == null ? '/ $_target' : '/ $_target $unit';
  }

  /// TalkBack value: "12 of 20 glasses".
  String _semanticsValueFor(int v) {
    if (_target <= 0) return '$v';
    final unit = _isDuration ? (_habit.unit ?? 'min') : _habit.unit;
    return unit == null ? '$v of $_target' : '$v of $_target $unit';
  }

  String get _semanticsValue => _semanticsValueFor(_value);

  void _setValue(int raw, {bool snap = true}) {
    final next = math.max(0, snap ? _snap(raw) : raw);
    if (next == _value) return;
    // A stronger buzz only on the not-done -> done edge (and back).
    final crossed =
        _target > 0 &&
        ((_value < _target && next >= _target) ||
            (_value >= _target && next < _target));
    setState(() => _value = next);
    unawaited(
      orbitHaptic(
        ref,
        crossed ? HapticFeedback.mediumImpact : HapticFeedback.lightImpact,
      ),
    );
  }

  void _bump(int delta) => _setValue(_value + delta);

  Future<void> _save(int value) async {
    final wasDone =
        widget.existingLog != null && _doneOn(widget.existingLog!.value);
    await ref
        .read(habitRepositoryProvider)
        .upsertHabitLog(habitId: _habit.id, day: widget.day, value: value);
    // The tick's haptic fires on the not-done -> done edge only;
    // _clear (undo) never vibrates.
    if (!wasDone && _doneOn(value)) {
      await orbitHaptic(ref, HapticFeedback.lightImpact);
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _clear() async {
    final log = widget.existingLog;
    if (log != null) {
      await ref.read(habitRepositoryProvider).deleteHabitLog(log.id);
    }
    if (mounted) Navigator.of(context).pop();
  }

  List<({String label, int delta, String key, bool exact})> get _chips => [
    for (final c
        in _isDuration
            ? const [
                (label: '+5', delta: 5),
                (label: '+15', delta: 15),
                (label: '+30', delta: 30),
              ]
            : const [
                (label: '+1', delta: 1),
                (label: '+5', delta: 5),
                (label: '+10', delta: 10),
              ])
      (
        label: c.label,
        delta: c.delta,
        key: 'log-chip-${c.label}',
        exact: false,
      ),
    if (_target > 0)
      (
        label: 'Hit target',
        delta: _target,
        key: 'log-chip-target',
        exact: true,
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final hasLog = widget.existingLog != null;
    final done = _target > 0 && _value >= _target;

    return Padding(
      padding: EdgeInsets.only(
        left: space.space5,
        right: space.space5,
        top: space.space4,
        bottom: MediaQuery.of(context).viewInsets.bottom + space.space5,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: glyph tile + name + day, close X.
          Row(
            children: [
              Container(
                width: OrbitSizes.controlSmall,
                height: OrbitSizes.controlSmall,
                decoration: ShapeDecoration(
                  color: colors.surface2,
                  shape: orbitShape(radius.iconTile),
                ),
                child: OrbitGlyph(
                  icon: _habit.icon,
                  fallback: LucideIcons.repeat,
                  size: OrbitSizes.iconLarge,
                  color: colors.ink,
                ),
              ),
              SizedBox(width: space.space3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _habit.name,
                      style: text.cardTitle.copyWith(color: colors.ink),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    SizedBox(height: space.space1),
                    Text(
                      _subtitle,
                      style: text.caption.copyWith(color: colors.muted),
                    ),
                  ],
                ),
              ),
              SizedBox(width: space.space2),
              _CloseButton(onPressed: () => Navigator.of(context).pop()),
            ],
          ),
          SizedBox(height: space.space4),
          if (_isNumeric) ...[
            // Big value + "/ target unit" + Done check.
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  '$_value',
                  style: text.heroNumber.copyWith(color: colors.ink),
                ),
                if (_targetText.isNotEmpty) ...[
                  SizedBox(width: space.space2),
                  Flexible(
                    child: Text(
                      _targetText,
                      style: text.bodyStrong.copyWith(color: colors.muted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
                if (done) ...[
                  SizedBox(width: space.space3),
                  Icon(
                    LucideIcons.check,
                    size: OrbitSizes.iconMedium,
                    color: colors.done,
                  ),
                  SizedBox(width: space.space1),
                  Text('Done', style: text.label.copyWith(color: colors.done)),
                ],
              ],
            ),
            SizedBox(height: space.space3),
            // Slider flanked by round − / + buttons.
            Row(
              children: [
                OrbitStepButton(
                  key: const Key('log-minus'),
                  icon: LucideIcons.minus,
                  tooltip: 'Decrease',
                  onTap: () => _bump(-_step),
                ),
                SizedBox(width: space.space2),
                Expanded(
                  child: _LogSlider(
                    value: _value,
                    max: _sliderMax,
                    target: _target,
                    semanticsLabel: _isDuration ? 'Minutes' : 'Amount',
                    semanticsValue: _semanticsValue,
                    increasedValue: _semanticsValueFor(_value + _step),
                    decreasedValue: _semanticsValueFor(
                      math.max(0, _value - _step),
                    ),
                    onChanged: (v) => _setValue(v),
                    onIncrease: () => _bump(_step),
                    onDecrease: () => _bump(-_step),
                  ),
                ),
                SizedBox(width: space.space2),
                OrbitStepButton(
                  key: const Key('log-plus'),
                  icon: LucideIcons.plus,
                  tooltip: 'Increase',
                  onTap: () => _bump(_step),
                ),
              ],
            ),
            SizedBox(height: space.space3),
            // Quick chips.
            Wrap(
              spacing: space.space2,
              runSpacing: space.space2,
              children: [
                for (final chip in _chips)
                  _LogChip(
                    key: Key(chip.key),
                    label: chip.label,
                    onTap: () => chip.exact
                        ? _setValue(chip.delta, snap: false)
                        : _bump(chip.delta),
                  ),
              ],
            ),
            SizedBox(height: space.space4),
            Row(
              children: [
                Expanded(
                  child: _SheetButton(
                    key: const Key('log-save'),
                    label: 'Save',
                    filled: true,
                    onPressed: () => _save(_value),
                  ),
                ),
                SizedBox(width: space.space3),
                Expanded(
                  child: _SheetButton(
                    key: const Key('log-clear'),
                    label: 'Clear',
                    onPressed: hasLog ? _clear : null,
                  ),
                ),
              ],
            ),
          ] else ...[
            Row(
              children: [
                Expanded(
                  child: _SheetButton(
                    label: 'Mark done',
                    filled: true,
                    onPressed: () => _save(1),
                  ),
                ),
                SizedBox(width: space.space3),
                Expanded(
                  child: _SheetButton(
                    label: 'Clear',
                    onPressed: hasLog ? _clear : null,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// The painted count/duration slider: line track, accent fill to the
/// target, done-colour fill past it, a notch at the target and a thumb.
/// Dragging anywhere on the track jumps to that value.
class _LogSlider extends StatelessWidget {
  const _LogSlider({
    required this.value,
    required this.max,
    required this.target,
    required this.semanticsLabel,
    required this.semanticsValue,
    required this.increasedValue,
    required this.decreasedValue,
    required this.onChanged,
    required this.onIncrease,
    required this.onDecrease,
  });

  final int value;
  final int max;
  final int target;
  final String semanticsLabel;
  final String semanticsValue;
  final String increasedValue;
  final String decreasedValue;
  final ValueChanged<int> onChanged;
  final VoidCallback onIncrease;
  final VoidCallback onDecrease;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      key: const Key('log-slider'),
      slider: true,
      label: semanticsLabel,
      value: semanticsValue,
      increasedValue: increasedValue,
      decreasedValue: decreasedValue,
      onIncrease: onIncrease,
      onDecrease: onDecrease,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          void jump(double dx) {
            final thumb = OrbitSizes.sliderThumb;
            final travel = width - thumb;
            if (travel <= 0) return;
            final fraction = ((dx - thumb / 2) / travel).clamp(0.0, 1.0);
            onChanged((fraction * max).round());
          }

          return GestureDetector(
            key: const Key('log-slider-track'),
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => jump(d.localPosition.dx),
            onHorizontalDragUpdate: (d) => jump(d.localPosition.dx),
            child: SizedBox(
              height: OrbitSizes.controlHeight,
              child: CustomPaint(
                painter: LogSliderPainter(
                  value: value,
                  max: max,
                  target: target,
                  trackColor: context.orbitColors.line,
                  fillColor: context.orbitColors.accent,
                  doneColor: context.orbitColors.done,
                  notchColor: context.orbitColors.surface,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Paints the log slider. Public so widget tests can inspect the
/// past-target state without pixel matching.
class LogSliderPainter extends CustomPainter {
  LogSliderPainter({
    required this.value,
    required this.max,
    required this.target,
    required this.trackColor,
    required this.fillColor,
    required this.doneColor,
    required this.notchColor,
  });

  final int value;
  final int max;
  final int target;
  final Color trackColor;
  final Color fillColor;
  final Color doneColor;
  final Color notchColor;

  double get valueFraction => max <= 0 ? 0 : (value / max).clamp(0.0, 1.0);

  double get targetFraction => max <= 0 ? 0 : (target / max).clamp(0.0, 1.0);

  /// True once the value sits past the target notch — the fill and thumb
  /// switch to the done colour.
  bool get pastTarget => target > 0 && valueFraction > targetFraction;

  @override
  void paint(Canvas canvas, Size size) {
    final colors = <Color, Paint>{};
    Paint paintFor(Color color) =>
        colors.putIfAbsent(color, () => Paint()..color = color);

    final cy = size.height / 2;
    final thumb = OrbitSizes.sliderThumb;
    final trackH = OrbitSizes.sliderTrackHeight;
    final travel = size.width - thumb;
    double xFor(double fraction) => thumb / 2 + fraction * travel;

    final trackRadius = Radius.circular(trackH / 2);

    // Track.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, cy - trackH / 2, size.width, trackH),
        trackRadius,
      ),
      paintFor(trackColor),
    );

    final valueX = xFor(valueFraction);
    final targetX = xFor(targetFraction);

    // Accent fill up to the target (or the value when below it).
    final accentEnd = math.min(valueX, targetX);
    if (accentEnd > 0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, cy - trackH / 2, accentEnd, trackH),
          trackRadius,
        ),
        paintFor(fillColor),
      );
    }
    // Done-colour fill past the target.
    if (valueX > targetX) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(targetX, cy - trackH / 2, valueX - targetX, trackH),
          trackRadius,
        ),
        paintFor(doneColor),
      );
    }
    // Notch at the target.
    if (target > 0) {
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset(targetX, cy),
          width: OrbitSizes.sliderNotchWidth,
          height: OrbitSizes.sliderNotchHeight,
        ),
        paintFor(notchColor),
      );
    }
    // Thumb.
    canvas.drawCircle(
      Offset(valueX, cy),
      thumb / 2,
      paintFor(pastTarget ? doneColor : fillColor),
    );
  }

  @override
  bool shouldRepaint(LogSliderPainter old) =>
      old.value != value ||
      old.max != max ||
      old.target != target ||
      old.trackColor != trackColor ||
      old.fillColor != fillColor ||
      old.doneColor != doneColor ||
      old.notchColor != notchColor;
}

/// One quick-add chip under the slider.
class _LogChip extends StatelessWidget {
  const _LogChip({required this.label, required this.onTap, super.key});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: colors.surface2,
        shape: orbitShape(radius.chip),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: space.space3,
              vertical: space.space2,
            ),
            child: Text(label, style: text.labelS.copyWith(color: colors.ink)),
          ),
        ),
      ),
    );
  }
}

/// Round 44px close button in the sheet header.
class _CloseButton extends StatelessWidget {
  const _CloseButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final radius = context.orbitRadius;
    return Semantics(
      button: true,
      label: 'Close',
      child: Material(
        color: colors.surface2,
        shape: orbitShape(radius.iconTile),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const Key('log-sheet-close'),
          onTap: onPressed,
          child: SizedBox(
            width: OrbitSizes.controlCompact,
            height: OrbitSizes.controlCompact,
            child: Icon(
              LucideIcons.x,
              size: OrbitSizes.iconMedium,
              color: colors.ink,
            ),
          ),
        ),
      ),
    );
  }
}

class _SheetButton extends StatelessWidget {
  const _SheetButton({
    required this.label,
    required this.onPressed,
    this.filled = false,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final radius = context.orbitRadius;

    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: label,
      child: Material(
        color: filled ? colors.accent : colors.surface2,
        shape: orbitShape(radius.fab),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox(
            height: OrbitSizes.controlTall,
            child: Center(
              child: Text(
                label,
                style: text.rowTitle.copyWith(
                  color: filled ? colors.onAccent : colors.ink,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
