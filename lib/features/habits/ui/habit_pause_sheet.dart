import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/db/app_database.dart';
import '../../../core/theme/orbit_sizes.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/orbit_sheet.dart';
import '../../todos/ui/todo_format.dart';
import '../data/habit_repository.dart';

/// Pause / resume one habit (DECISIONS #36). Paused days do not count:
/// no streak loss, no rate penalty. Logs kept, stats skip the window.
///
/// Dates are 'YYYY-MM-DD' day keys. Either bound may be left empty
/// (open-ended). Both empty = no pause.
class HabitPauseSheet extends ConsumerStatefulWidget {
  const HabitPauseSheet({required this.habit, this.today, super.key});

  final Habit habit;

  /// Today's day key — anchors the pickers when no bound is set yet.
  final String? today;

  static Future<void> show(
    BuildContext context, {
    required Habit habit,
    String? today,
  }) => showOrbitSheet<void>(
    context,
    builder: (_) => HabitPauseSheet(habit: habit, today: today),
  );

  @override
  ConsumerState<HabitPauseSheet> createState() => _HabitPauseSheetState();
}

class _HabitPauseSheetState extends ConsumerState<HabitPauseSheet> {
  String? _from;
  String? _until;
  String? _error;

  @override
  void initState() {
    super.initState();
    _from = widget.habit.pausedFrom;
    _until = widget.habit.pausedUntil;
  }

  bool get _isPaused =>
      widget.habit.pausedFrom != null || widget.habit.pausedUntil != null;

  static DateTime _parse(String dayKey) {
    final parts = dayKey.split('-');
    return DateTime(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    );
  }

  String get _fallback =>
      widget.today ?? widget.habit.pausedFrom ?? widget.habit.pausedUntil ?? '';

  Future<void> _pickFrom() =>
      _pickDay(current: _from, onPick: (day) => setState(() => _from = day));

  Future<void> _pickUntil() =>
      _pickDay(current: _until, onPick: (day) => setState(() => _until = day));

  Future<void> _pickDay({
    required String? current,
    required ValueChanged<String> onPick,
  }) async {
    final seed = current ?? _fallback;
    final anchor = _parse(seed.isEmpty ? '2000-01-01' : seed);
    final picked = await showDatePicker(
      context: context,
      initialDate: anchor,
      firstDate: DateTime(anchor.year - 5),
      lastDate: DateTime(anchor.year + 5),
    );
    if (picked == null || !mounted) return;
    onPick(dayKeyOf(picked));
  }

  Future<void> _save() async {
    final from = _from;
    final until = _until;
    if (from != null && until != null && from.compareTo(until) > 0) {
      setState(() => _error = 'Pause end is before the start.');
      return;
    }
    final repo = ref.read(habitRepositoryProvider);
    if (from == null && until == null) {
      await repo.resumeHabit(widget.habit.id);
    } else {
      await repo.pauseHabit(widget.habit.id, from, until);
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _resumeNow() async {
    await ref.read(habitRepositoryProvider).resumeHabit(widget.habit.id);
    if (mounted) Navigator.of(context).pop();
  }

  String _label(String? day) => day ?? 'No date';

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Padding(
      padding: EdgeInsets.only(
        left: space.space5,
        right: space.space5,
        top: space.space3,
        bottom: MediaQuery.of(context).viewInsets.bottom + space.space5,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Drag handle, matching the other sheets.
          Center(
            child: Container(
              width: OrbitSizes.sheetHandleWidth,
              height: OrbitSizes.sheetHandleHeight,
              margin: EdgeInsets.only(bottom: space.space3),
              decoration: BoxDecoration(
                color: colors.line,
                borderRadius: BorderRadius.circular(radius.chip),
              ),
            ),
          ),
          Text(
            _isPaused ? 'Edit pause' : 'Pause habit',
            style: text.sheetTitle.copyWith(color: colors.ink),
          ),
          SizedBox(height: space.space1),
          Text(
            'Paused days do not count. Your streak and history stay.',
            style: text.caption.copyWith(color: colors.text2),
          ),
          SizedBox(height: space.space4),
          _DateRow(
            key: const Key('pause-from'),
            label: 'From',
            value: _label(_from),
            onTap: _pickFrom,
            onClear: _from == null ? null : () => setState(() => _from = null),
          ),
          SizedBox(height: space.space2),
          _DateRow(
            key: const Key('pause-until'),
            label: 'Until',
            value: _label(_until),
            onTap: _pickUntil,
            onClear: _until == null
                ? null
                : () => setState(() => _until = null),
          ),
          if (_error != null) ...[
            SizedBox(height: space.space2),
            Text(_error!, style: text.caption.copyWith(color: colors.alert)),
          ],
          SizedBox(height: space.space4),
          // White CTA, same as every Orbit sheet.
          Material(
            color: colors.accent,
            shape: orbitShape(radius.fab),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: const Key('pause-save'),
              onTap: _save,
              child: SizedBox(
                height: OrbitSizes.controlHeight,
                child: Center(
                  child: Text(
                    'Save pause',
                    style: text.rowTitle.copyWith(color: colors.onAccent),
                  ),
                ),
              ),
            ),
          ),
          SizedBox(height: space.space2),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(
                  'Cancel',
                  style: text.body.copyWith(color: colors.muted),
                ),
              ),
              if (_isPaused)
                TextButton(
                  key: const Key('pause-resume'),
                  onPressed: _resumeNow,
                  child: Text(
                    'Resume now',
                    style: text.label.copyWith(color: colors.habit),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DateRow extends StatelessWidget {
  const _DateRow({
    required this.label,
    required this.value,
    required this.onTap,
    this.onClear,
    super.key,
  });

  final String label;
  final String value;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Row(
      children: [
        SizedBox(
          width: OrbitSizes.rowLabelWidth,
          child: Text(
            label,
            style: text.bodyStrong.copyWith(color: colors.ink),
          ),
        ),
        Expanded(
          child: Semantics(
            button: true,
            label: '$label: $value',
            child: Material(
              color: colors.surface2,
              shape: orbitShape(radius.card),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onTap,
                child: SizedBox(
                  height: OrbitSizes.controlHeight,
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: space.space4),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        value,
                        style: text.bodyStrong.copyWith(
                          color: value == 'No date' ? colors.text3 : colors.ink,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (onClear != null)
          IconButton(
            icon: Icon(
              LucideIcons.x,
              size: OrbitSizes.iconMedium,
              color: colors.muted,
            ),
            onPressed: onClear,
          ),
      ],
    );
  }
}
