import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart';
import '../../../core/haptics.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/kathmandu_day.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/orbit_sheet.dart';
import '../data/habit_repository.dart';
import '../engine/habit_engine.dart';

/// Bottom sheet for logging or fixing one habit on one day.
///
/// - check: "Mark done" / "Clear" buttons.
/// - count/duration: numeric field + Save / Clear / Cancel.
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
  final _controller = TextEditingController();
  String? _error;

  Habit get _habit => widget.habit;
  bool get _isNumeric => _habit.kind == 'count' || _habit.kind == 'duration';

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
    final log = widget.existingLog;
    if (_isNumeric && log != null) {
      _controller.text = log.value.toString();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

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

  void _submitNumeric() {
    final parsed = int.tryParse(_controller.text.trim());
    if (parsed == null || parsed < 0) {
      setState(() => _error = 'Enter a whole number.');
      return;
    }
    _save(parsed);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final hasLog = widget.existingLog != null;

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
          Text(_habit.name, style: text.rowTitle.copyWith(color: colors.ink)),
          SizedBox(height: space.space1),
          Text(widget.day, style: text.caption.copyWith(color: colors.muted)),
          SizedBox(height: space.space4),
          if (_isNumeric) ...[
            TextField(
              controller: _controller,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              autofocus: true,
              style: text.body.copyWith(color: colors.ink),
              decoration: InputDecoration(
                hintText: _habit.kind == 'duration'
                    ? 'Minutes'
                    : 'Amount${_habit.unit != null ? ' (${_habit.unit})' : ''}',
                hintStyle: text.body.copyWith(color: colors.muted),
                errorText: _error,
                filled: true,
                fillColor: colors.ground,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(
                    context.orbitRadius.radiusSm,
                  ),
                  borderSide: BorderSide.none,
                ),
              ),
              onSubmitted: (_) => _submitNumeric(),
            ),
            SizedBox(height: space.space4),
            Row(
              children: [
                Expanded(
                  child: _SheetButton(
                    label: 'Save',
                    filled: true,
                    onPressed: _submitNumeric,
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
          SizedBox(height: space.space2),
          Center(
            child: TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                'Cancel',
                style: text.body.copyWith(color: colors.muted),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SheetButton extends StatelessWidget {
  const _SheetButton({
    required this.label,
    required this.onPressed,
    this.filled = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Material(
      color: filled ? colors.habit : colors.ground,
      borderRadius: BorderRadius.circular(radius.radiusMd),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(radius.radiusMd),
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: space.space3),
          child: Center(
            child: Text(
              label,
              style: text.label.copyWith(
                color: filled ? colors.onBlock : colors.ink,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
