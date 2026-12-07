import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/db/app_database.dart';
import '../../../core/theme/orbit_colors.dart';
import '../../../core/theme/orbit_radius.dart';
import '../../../core/theme/orbit_text.dart';
import '../../../core/theme/orbit_theme.dart';
import '../data/habit_repository.dart';
import '../providers/habit_providers.dart';

/// Add (`habitId == null && habit == null`) or edit a habit.
/// See docs/phase2/SCREENS.md.
class HabitFormScreen extends ConsumerWidget {
  const HabitFormScreen({this.habit, this.habitId, super.key});

  /// Pre-loaded habit for edit mode (skips the lookup).
  final Habit? habit;

  /// Habit id for edit mode — resolved via [allHabitsProvider].
  final int? habitId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final habit = this.habit;
    if (habit != null) return _HabitFormView(habit: habit);
    final id = habitId;
    if (id == null) return const _HabitFormView();
    return ref.watch(allHabitsProvider).when(
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Scaffold(body: Center(child: Text('$e'))),
      data: (habits) {
        for (final h in habits) {
          if (h.id == id) return _HabitFormView(habit: h);
        }
        return const Scaffold(
          body: Center(child: Text('Habit not found')),
        );
      },
    );
  }
}

class _HabitFormView extends ConsumerStatefulWidget {
  const _HabitFormView({this.habit});

  /// Null = create mode; a [Habit] = edit mode.
  final Habit? habit;

  @override
  ConsumerState<_HabitFormView> createState() => _HabitFormViewState();
}

class _HabitFormViewState extends ConsumerState<_HabitFormView> {
  static const _dayLabels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _everyDayMask = 127;
  static const _weekdaysMask = 1 | 2 | 4 | 8 | 16; // Mon..Fri = 31

  final _nameController = TextEditingController();
  final _targetController = TextEditingController();
  final _unitController = TextEditingController();

  String _kind = 'check';
  int _mask = _everyDayMask;
  bool _saving = false;

  Habit? get _habit => widget.habit;
  bool get _isEdit => _habit != null;

  @override
  void initState() {
    super.initState();
    final habit = _habit;
    if (habit != null) {
      _nameController.text = habit.name;
      _kind = habit.kind;
      _mask = habit.scheduleMask;
      if (habit.target != null) {
        _targetController.text = habit.target.toString();
      }
      _unitController.text = habit.unit ?? '';
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _targetController.dispose();
    _unitController.dispose();
    super.dispose();
  }

  bool get _isNumericKind => _kind == 'count' || _kind == 'duration';

  bool get _isValid {
    if (_nameController.text.trim().isEmpty) return false;
    if (_nameController.text.trim().length > 40) return false;
    if (_mask == 0) return false;
    if (_isNumericKind) {
      final target = int.tryParse(_targetController.text.trim());
      if (target == null || target <= 0) return false;
    }
    return true;
  }

  void _setMask(int mask) => setState(() => _mask = mask);

  void _toggleDay(int bit) {
    setState(() {
      _mask = _mask & bit != 0 ? _mask & ~bit : _mask | bit;
    });
  }

  Future<void> _save() async {
    if (!_isValid || _saving) return;
    setState(() => _saving = true);
    final repo = ref.read(habitRepositoryProvider);
    final name = _nameController.text.trim();
    final unit = _unitController.text.trim();
    final target = _isNumericKind
        ? int.tryParse(_targetController.text.trim())
        : null;
    try {
      if (_isEdit) {
        await repo.updateHabit(
          _habit!.id,
          name: name,
          kind: _kind,
          target: target,
          unit: unit,
          scheduleMask: _mask,
          clearTarget: !_isNumericKind,
          clearUnit: !_isNumericKind || unit.isEmpty,
        );
      } else {
        await repo.createHabit(
          name: name,
          kind: _kind,
          target: target,
          unit: unit.isEmpty ? null : unit,
          scheduleMask: _mask,
        );
        // createHabit appends to the end automatically.
      }
      if (mounted) context.pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _confirmArchive() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        final colors = context.orbitColors;
        final text = context.orbitText;
        return AlertDialog(
          backgroundColor: colors.surface,
          title: Text('Archive habit?', style: text.rowTitle.copyWith(color: colors.ink)),
          content: Text(
            '"${_habit!.name}" leaves Today but keeps its history.',
            style: text.body.copyWith(color: colors.muted),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text('Cancel', style: text.body.copyWith(color: colors.muted)),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(
                'Archive',
                style: text.label.copyWith(color: colors.alert),
              ),
            ),
          ],
        );
      },
    );
    if (confirmed == true && mounted) {
      await ref.read(habitRepositoryProvider).archiveHabit(_habit!.id);
      if (mounted) context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final habit = _habit;
    final scheduleChanged =
        _isEdit && habit != null && habit.scheduleMask != _mask;

    return Scaffold(
      backgroundColor: colors.ground,
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.symmetric(
            horizontal: space.space5,
            vertical: space.space4,
          ),
          children: [
            // Header
            Row(
              children: [
                IconButton(
                  icon: Icon(LucideIcons.arrowLeft, color: colors.ink),
                  onPressed: () => context.pop(),
                ),
                Expanded(
                  child: Text(
                    _isEdit ? 'Edit habit' : 'New habit',
                    style: text.screenTitle.copyWith(color: colors.ink),
                  ),
                ),
              ],
            ),
            SizedBox(height: space.space4),

            // Name
            _FieldLabel('Name', text, colors),
            SizedBox(height: space.space2),
            TextField(
              controller: _nameController,
              maxLength: 40,
              style: text.body.copyWith(color: colors.ink),
              decoration: _inputDecoration('e.g. Morning run', colors, text, radius),
              onChanged: (_) => setState(() {}),
            ),
            SizedBox(height: space.space4),

            // Kind chips
            _FieldLabel('Kind', text, colors),
            SizedBox(height: space.space2),
            Wrap(
              spacing: space.space2,
              children: [
                for (final (value, label) in [
                  ('check', 'Check'),
                  ('count', 'Count'),
                  ('duration', 'Duration'),
                ])
                  ChoiceChip(
                    label: Text(label),
                    selected: _kind == value,
                    onSelected: (_) => setState(() => _kind = value),
                    selectedColor: colors.habit,
                    backgroundColor: colors.surface,
                    labelStyle: text.label.copyWith(
                      color: _kind == value ? colors.onBlock : colors.muted,
                    ),
                    side: BorderSide.none,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(radius.radiusSm),
                    ),
                  ),
              ],
            ),
            SizedBox(height: space.space4),

            // Target + unit (count/duration only)
            if (_isNumericKind) ...[
              _FieldLabel('Target', text, colors),
              SizedBox(height: space.space2),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _targetController,
                      keyboardType: TextInputType.number,
                      style: text.body.copyWith(color: colors.ink),
                      decoration: _inputDecoration('8', colors, text, radius),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  SizedBox(width: space.space3),
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: _unitController,
                      style: text.body.copyWith(color: colors.ink),
                      decoration: _inputDecoration(
                        _kind == 'duration' ? 'min' : 'glasses',
                        colors,
                        text,
                        radius,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: space.space4),
            ],

            // Schedule
            _FieldLabel('Schedule', text, colors),
            SizedBox(height: space.space2),
            Wrap(
              spacing: space.space2,
              runSpacing: space.space2,
              children: [
                for (var i = 0; i < 7; i++)
                  FilterChip(
                    label: Text(_dayLabels[i]),
                    selected: _mask & (1 << i) != 0,
                    onSelected: (_) => _toggleDay(1 << i),
                    selectedColor: colors.habit,
                    backgroundColor: colors.surface,
                    labelStyle: text.label.copyWith(
                      color: _mask & (1 << i) != 0
                          ? colors.onBlock
                          : colors.muted,
                    ),
                    side: BorderSide.none,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(radius.radiusSm),
                    ),
                  ),
              ],
            ),
            SizedBox(height: space.space2),
            Row(
              children: [
                TextButton(
                  onPressed: () => _setMask(_everyDayMask),
                  child: Text(
                    'Every day',
                    style: text.caption.copyWith(color: colors.habit),
                  ),
                ),
                TextButton(
                  onPressed: () => _setMask(_weekdaysMask),
                  child: Text(
                    'Weekdays',
                    style: text.caption.copyWith(color: colors.habit),
                  ),
                ),
              ],
            ),
            if (scheduleChanged) ...[
              SizedBox(height: space.space1),
              Text(
                'Past streaks are recalculated with the new schedule.',
                style: text.caption.copyWith(color: colors.muted),
              ),
            ],
            SizedBox(height: space.space6),

            // Save
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _isValid && !_saving ? _save : null,
                style: FilledButton.styleFrom(
                  backgroundColor: colors.habit,
                  disabledBackgroundColor: colors.surface,
                  padding: EdgeInsets.symmetric(vertical: space.space4),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(radius.radiusMd),
                  ),
                ),
                child: Text(
                  _isEdit ? 'Save changes' : 'Add habit',
                  style: text.label.copyWith(
                    color: _isValid ? colors.onBlock : colors.muted,
                  ),
                ),
              ),
            ),
            if (_isEdit) ...[
              SizedBox(height: space.space3),
              Center(
                child: TextButton(
                  onPressed: _confirmArchive,
                  child: Text(
                    'Archive habit',
                    style: text.label.copyWith(color: colors.alert),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.label, this.text, this.colors);

  final String label;
  final OrbitText text;
  final OrbitColors colors;

  @override
  Widget build(BuildContext context) {
    return Text(label, style: text.label.copyWith(color: colors.muted));
  }
}

InputDecoration _inputDecoration(
  String hint,
  OrbitColors colors,
  OrbitText text,
  OrbitRadius radius,
) {
  return InputDecoration(
    hintText: hint,
    hintStyle: text.body.copyWith(color: colors.muted),
    filled: true,
    fillColor: colors.surface,
    counterStyle: text.caption.copyWith(color: colors.muted),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(radius.radiusSm),
      borderSide: BorderSide.none,
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(radius.radiusSm),
      borderSide: BorderSide.none,
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(radius.radiusSm),
      borderSide: BorderSide(color: colors.habit, width: 1.5),
    ),
  );
}
