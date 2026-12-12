import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/db/app_database.dart';
import '../../../core/theme/orbit_colors.dart';
import '../../../core/widgets/emoji_icon_picker.dart';
import '../../../core/theme/orbit_radius.dart';
import '../../../core/theme/orbit_sizes.dart';
import '../../../core/theme/orbit_space.dart';
import '../../../core/theme/orbit_text.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/prefs/prefs_providers.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/kathmandu_day.dart';
import '../../../core/time/week_start.dart';
import '../../../core/widgets/orbit_sheet.dart';
import '../../../core/widgets/orbit_stepper.dart';
import '../../../core/widgets/segmented_selector.dart';
import '../../focus/providers/focus_providers.dart';
import '../data/habit_repository.dart';
import '../data/steps_repository.dart';
import '../providers/habit_providers.dart';
import 'habit_pause_sheet.dart';

/// The 12 habit icons offered by the sheet, stored in `habits.icon` as the
/// lucide name. "run" maps to footprints (the running glyph).
const List<({String name, IconData icon})> habitIconChoices = [
  (name: 'footprints', icon: LucideIcons.footprints),
  (name: 'book-open', icon: LucideIcons.bookOpen),
  (name: 'droplet', icon: LucideIcons.droplet),
  (name: 'code', icon: LucideIcons.code),
  (name: 'dumbbell', icon: LucideIcons.dumbbell),
  (name: 'moon', icon: LucideIcons.moon),
  (name: 'pen-tool', icon: LucideIcons.penTool),
  (name: 'heart', icon: LucideIcons.heart),
  (name: 'leaf', icon: LucideIcons.leaf),
  (name: 'music', icon: LucideIcons.music),
  (name: 'target', icon: LucideIcons.target),
  (name: 'check', icon: LucideIcons.check),
];

/// Lucide glyph for a stored `habits.icon` name; [LucideIcons.repeat] when
/// the name is unknown or null.
IconData habitIconFor(String? name) {
  for (final choice in habitIconChoices) {
    if (choice.name == name) return choice.icon;
  }
  return switch (name) {
    'sun' => LucideIcons.sun,
    'star' => LucideIcons.star,
    'zap' => LucideIcons.zap,
    'coffee' => LucideIcons.coffee,
    'timer' => LucideIcons.timer,
    'brain' => LucideIcons.brain,
    'smile' => LucideIcons.smile,
    'activity' => LucideIcons.activity,
    _ => LucideIcons.repeat,
  };
}

/// Route page for `/habit/new` and `/habit/:id/edit`: opens [HabitFormSheet]
/// as a modal sheet over the current page and pops itself when it closes,
/// so every existing `context.push` caller keeps working unchanged.
class HabitFormScreen extends ConsumerStatefulWidget {
  const HabitFormScreen({this.habit, this.habitId, super.key});

  /// Pre-loaded habit for edit mode (skips the lookup).
  final Habit? habit;

  /// Habit id for edit mode — resolved via [allHabitsProvider].
  final int? habitId;

  @override
  ConsumerState<HabitFormScreen> createState() => _HabitFormScreenState();
}

class _HabitFormScreenState extends ConsumerState<HabitFormScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _open());
  }

  Future<void> _open() async {
    await HabitFormSheet.show(
      context,
      habit: widget.habit,
      habitId: widget.habitId,
    );
    if (mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    // Blank page under the sheet; it is never really visible.
    return const Scaffold(body: SizedBox.expand());
  }
}

/// New/Edit habit bottom sheet (redesign spec section 3). Create mode shows
/// "New habit" / "Create habit"; edit mode "Edit habit" / "Save" plus
/// Pause and Archive (QUESTIONS #12). The "Done by Focus" card writes
/// `habits.focus_minutes` (QUESTIONS #13).
class HabitFormSheet extends ConsumerWidget {
  const HabitFormSheet({this.habit, this.habitId, super.key});

  /// Pre-loaded habit for edit mode (skips the lookup).
  final Habit? habit;

  /// Habit id for edit mode — resolved via [allHabitsProvider].
  final int? habitId;

  static Future<void> show(BuildContext context, {Habit? habit, int? habitId}) {
    return showOrbitSheet<void>(
      context,
      builder: (_) => HabitFormSheet(habit: habit, habitId: habitId),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final habit = this.habit;
    if (habit != null) return _HabitFormView(habit: habit);
    final id = habitId;
    if (id == null) return const _HabitFormView();
    return ref
        .watch(allHabitsProvider)
        .when(
          loading: () => _HabitFormView(habitId: id, loading: true),
          error: (e, _) => _HabitFormView(habitId: id, loadError: '$e'),
          data: (habits) {
            for (final h in habits) {
              if (h.id == id) return _HabitFormView(habit: h);
            }
            return const _HabitFormView(loadError: 'Habit not found');
          },
        );
  }
}

class _HabitFormView extends ConsumerStatefulWidget {
  const _HabitFormView({
    this.habit,
    this.habitId,
    this.loading = false,
    this.loadError,
  });

  /// Null = create mode; a [Habit] = edit mode.
  final Habit? habit;

  /// Habit id for edit mode while the row is still being looked up.
  final int? habitId;

  /// True while an edit-mode habit is still being looked up.
  final bool loading;

  /// Lookup failure text (habit deleted meanwhile).
  final String? loadError;

  @override
  ConsumerState<_HabitFormView> createState() => _HabitFormViewState();
}

class _HabitFormViewState extends ConsumerState<_HabitFormView> {
  static const _dayLabels = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
  static const _everyDayMask = 127;
  static const _weekdaysMask = 1 | 2 | 4 | 8 | 16; // Mon..Fri = 31

  /// Type segments in display order; 'steps' stores kind 'count' (DECISIONS
  /// #33) and 'duration' stays reachable for habits that already use it.
  static const _kindSegments = [
    ('check', 'Yes / No'),
    ('count', 'Count'),
    ('steps', 'Steps'),
    ('duration', 'Duration'),
  ];

  /// Schedule segments in display order.
  static const _scheduleSegments = [
    ('daily', 'Daily'),
    ('weekdays', 'Weekdays'),
    ('custom', 'Custom'),
    ('weekly', 'Weekly'),
  ];

  final _nameController = TextEditingController();
  final _unitController = TextEditingController();

  String _kind = 'check';
  String _schedule = 'custom';
  int _mask = _everyDayMask;
  int _weeklyCount = 3;
  String? _icon;
  bool _saving = false;

  /// Daily target for count/duration kinds — stepped, never typed.
  /// Count: 1..999 step 1; duration: 5..600 step 5.
  int _target = 10;

  /// The step checklist while the "Steps" kind is selected (2..10 rows).
  final List<_StepField> _steps = [];
  bool _stepsLoaded = false;

  /// "Done by Focus" card: off stores NULL in habits.focus_minutes.
  bool _focusOn = false;
  int _focusMinutes = FocusController.defaultFocusMinutes;

  Habit? get _habit => widget.habit;
  bool get _isEdit => _habit != null || widget.habitId != null;

  @override
  void initState() {
    super.initState();
    final habit = _habit;
    if (habit != null) {
      _nameController.text = habit.name;
      _kind = habit.kind;
      _schedule = _scheduleModeFor(habit.scheduleMask);
      _mask = habit.scheduleMask;
      _weeklyCount = _popcount(habit.scheduleMask).clamp(1, 7);
      _icon = habit.icon;
      if (habit.target != null) {
        _target = _clampTarget(habit.kind, habit.target!);
      } else {
        _target = _defaultTarget(habit.kind);
      }
      _unitController.text = habit.unit ?? '';
      _focusOn = habit.focusMinutes != null;
      _focusMinutes = habit.focusMinutes ?? FocusController.defaultFocusMinutes;
      // A steps habit looks like a count habit in the DB; read its rows to
      // show the checklist editor.
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadSteps());
    } else if (_isEdit) {
      // Create sheet opened without a pre-loaded habit: every-day default.
      _schedule = 'custom';
      _mask = _everyDayMask;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _unitController.dispose();
    for (final step in _steps) {
      step.controller.dispose();
    }
    super.dispose();
  }

  /// Loads the existing checklist once for an edit and switches the selector
  /// to Steps. A habit with steps is `kind = 'count'` in the database, so the
  /// rows are what tell us it is a checklist.
  Future<void> _loadSteps() async {
    final habit = _habit;
    if (habit == null || _stepsLoaded) return;
    _stepsLoaded = true;
    final rows = await ref.read(stepsRepositoryProvider).getSteps(habit.id);
    if (!mounted || rows.isEmpty) return;
    setState(() {
      _steps
        ..clear()
        ..addAll(
          rows.map(
            (row) => _StepField(
              id: row.id,
              controller: TextEditingController(text: row.title),
            ),
          ),
        );
      _kind = 'steps';
    });
  }

  void _addStep() {
    if (_steps.length >= 10) return;
    setState(() {
      _steps.add(_StepField(controller: TextEditingController()));
    });
  }

  void _removeStep(int index) {
    setState(() {
      _steps.removeAt(index).controller.dispose();
    });
  }

  void _moveStep(int from, int to) {
    if (to < 0 || to >= _steps.length) return;
    setState(() {
      final step = _steps.removeAt(from);
      _steps.insert(to, step);
    });
  }

  /// 2..10 steps, every one named, max 60 characters each.
  bool get _stepsValid {
    if (_steps.length < 2 || _steps.length > 10) return false;
    for (final step in _steps) {
      final title = step.controller.text.trim();
      if (title.isEmpty || title.length > 60) return false;
    }
    return true;
  }

  bool get _isStepsKind => _kind == 'steps';

  bool get _isNumericKind => _kind == 'count' || _kind == 'duration';

  /// Step size and bounds for the target stepper of the current kind.
  ({int step, int min, int max}) get _targetRule => _kind == 'duration'
      ? (step: 5, min: 5, max: 600)
      : (step: 1, min: 1, max: 999);

  static int _defaultTarget(String kind) => kind == 'duration' ? 30 : 10;

  /// Keeps [_target] inside the kind's step/range when the Type changes.
  static int _clampTarget(String kind, int value) {
    if (kind == 'duration') {
      return ((value / 5).round() * 5).clamp(5, 600);
    }
    if (kind == 'count') return value.clamp(1, 999);
    return value;
  }

  /// The mask the current schedule selection stores. "Weekly N times" has
  /// no column of its own, so it spreads N weekdays across the week —
  /// the engine only understands weekday masks. The spread starts on the
  /// user's Week starts day.
  int get _effectiveMask => switch (_schedule) {
    'daily' => _everyDayMask,
    'weekdays' => _weekdaysMask,
    'weekly' => _weeklyMask(_weeklyCount, _firstWeekday),
    _ => _mask,
  };

  /// The Week starts choice as a `DateTime.weekday` int (Mon=1 default).
  int get _firstWeekday => ref.read(weekStartWeekdayProvider);

  bool get _isValid {
    if (_nameController.text.trim().isEmpty) return false;
    if (_nameController.text.trim().length > 40) return false;
    if (_effectiveMask == 0) return false;
    if (_isStepsKind && !_stepsValid) return false;
    // The target stepper always holds an in-range value for count/duration.
    return true;
  }

  void _selectSchedule(String mode) {
    if (mode == _schedule) return;
    setState(() {
      final previous = _effectiveMask;
      _schedule = mode;
      if (mode == 'weekly') {
        // Keep the weekly count sensible: the previous mask's width, capped.
        // A full-week mask (Daily) starts back at the default of 3.
        final count = _popcount(previous);
        _weeklyCount = previous == _everyDayMask || count == 0
            ? 3
            : count.clamp(1, 7);
      }
      if (mode == 'custom') {
        // Entering Custom keeps the days the other modes implied.
        _mask = previous;
      }
    });
  }

  void _setWeeklyCount(int count) {
    setState(() => _weeklyCount = count.clamp(1, 7));
  }

  void _toggleDay(int bit) {
    setState(() {
      _mask = _mask & bit != 0 ? _mask & ~bit : _mask | bit;
    });
  }

  /// The Custom schedule's seven day toggles in Week starts order. The key
  /// stays the weekday bit (`habit-day-<Mon=0..Sun=6>`), so tests and the
  /// stored mask are unaffected by the pref.
  Widget _buildDayRow(OrbitSpace space) {
    final order = weekWeekdays(_firstWeekday);
    return Row(
      children: [
        for (var i = 0; i < order.length; i++)
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(
                right: i == order.length - 1 ? 0 : space.space1,
              ),
              child: _DayCell(
                key: Key('habit-day-${order[i] - 1}'),
                label: _dayLabels[order[i] - 1],
                selected: _mask & (1 << (order[i] - 1)) != 0,
                onTap: () => _toggleDay(1 << (order[i] - 1)),
              ),
            ),
          ),
      ],
    );
  }

  static int _popcount(int mask) {
    var count = 0;
    var m = mask;
    while (m != 0) {
      count += m & 1;
      m >>= 1;
    }
    return count;
  }

  /// N evenly-spread weekdays starting on [firstWeekday]: N=3, Mon-start
  /// -> Mon/Wed/Sat; Sun-start -> Sun/Tue/Fri.
  static int _weeklyMask(int n, int firstWeekday) {
    final order = weekWeekdays(firstWeekday);
    var mask = 0;
    for (var i = 0; i < n; i++) {
      mask |= 1 << (order[(i * 7 / n).round()] - 1);
    }
    return mask;
  }

  /// Which schedule segment a stored mask maps back to. A mask that equals
  /// its own evenly-spread weekly pattern under ANY supported week start
  /// reads as Weekly (the pref may have changed since the habit was made);
  /// anything else is Custom.
  static String _scheduleModeFor(int mask) {
    if (mask == _everyDayMask) return 'daily';
    if (mask == _weekdaysMask) return 'weekdays';
    final count = _popcount(mask);
    if (count > 0 &&
        [
          DateTime.monday,
          DateTime.saturday,
          DateTime.sunday,
        ].any((start) => mask == _weeklyMask(count, start))) {
      return 'weekly';
    }
    return 'custom';
  }

  Future<void> _save() async {
    if (!_isValid || _saving) return;
    setState(() => _saving = true);
    final repo = ref.read(habitRepositoryProvider);
    final stepsRepo = ref.read(stepsRepositoryProvider);
    final name = _nameController.text.trim();
    final unit = _unitController.text.trim();
    // A steps habit is stored as kind 'count' with target = number of active
    // steps (docs/phase8/SPEC.md); the CHECK constraint is untouched.
    final isSteps = _isStepsKind;
    final target = isSteps
        ? _steps.length
        : _isNumericKind
        ? _target
        : null;
    final kind = isSteps ? 'count' : _kind;
    try {
      late final int habitId;
      if (_habit != null) {
        habitId = _habit!.id;
        await repo.updateHabit(
          habitId,
          name: name,
          icon: _icon,
          kind: kind,
          target: target,
          unit: unit,
          scheduleMask: _effectiveMask,
          clearTarget: !isSteps && !_isNumericKind,
          clearUnit: isSteps || !_isNumericKind || unit.isEmpty,
          focusMinutes: _focusOn ? _focusMinutes : null,
          clearFocusMinutes: !_focusOn,
        );
      } else {
        habitId = await repo.createHabit(
          name: name,
          icon: _icon,
          kind: kind,
          target: target,
          unit: unit.isEmpty ? null : unit,
          scheduleMask: _effectiveMask,
          focusMinutes: _focusOn ? _focusMinutes : null,
        );
        // createHabit appends to the end automatically.
      }
      // Writing the checklist (or archiving the old one) also re-syncs
      // habits.target, so it must run after the habit row exists.
      if (isSteps) {
        await stepsRepo.setSteps(habitId, [
          for (final step in _steps)
            (id: step.id, title: step.controller.text.trim()),
        ]);
      } else if (_habit != null && _steps.isNotEmpty) {
        // Switching away from Steps archives the old checklist. archiveAllSteps
        // (not setSteps) so habits.target keeps the value updateHabit just
        // wrote for the new kind.
        await stepsRepo.archiveAllSteps(habitId);
      }
      if (mounted) Navigator.of(context).pop();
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
          title: Text('Archive habit?', style: text.rowTitle),
          content: Text(
            '"${_habit!.name}" leaves Today but keeps its history.',
            style: text.body.copyWith(color: colors.muted),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text('Cancel', style: text.body),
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
      if (mounted) Navigator.of(context).pop();
    }
  }

  Future<void> _openPause() async {
    final habit = _habit;
    if (habit == null) return;
    final today = KathmanduDay.dayKey(ref.read(clockProvider)());
    await HabitPauseSheet.show(context, habit: habit, today: today);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final habit = _habit;
    final scheduleChanged =
        _isEdit && habit != null && habit.scheduleMask != _effectiveMask;

    // Cap the sheet at ~92% of the screen (mockup max-height 790 on 844);
    // the body scrolls and the footer CTA stays pinned above the keyboard.
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.92,
      ),
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Drag handle.
            Center(
              child: Container(
                width: OrbitSizes.sheetHandleWidth,
                height: OrbitSizes.sheetHandleHeight,
                margin: EdgeInsets.only(
                  top: space.space3,
                  bottom: space.space1,
                ),
                decoration: BoxDecoration(
                  color: colors.line,
                  borderRadius: BorderRadius.circular(radius.chip),
                ),
              ),
            ),
            // Header: title + close.
            Padding(
              padding: EdgeInsets.symmetric(horizontal: space.space5),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _isEdit ? 'Edit habit' : 'New habit',
                      style: text.sheetTitle.copyWith(color: colors.ink),
                    ),
                  ),
                  _SheetIconButton(
                    key: const Key('habit-sheet-close'),
                    icon: LucideIcons.x,
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            SizedBox(height: space.space3),

            if (widget.loading)
              const Padding(
                padding: EdgeInsets.all(OrbitSizes.loadingInset),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (widget.loadError != null)
              Padding(
                padding: EdgeInsets.all(space.space5),
                child: Center(
                  child: Text(
                    widget.loadError!,
                    style: text.body.copyWith(color: colors.muted),
                  ),
                ),
              )
            else
              Flexible(
                child: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(horizontal: space.space5),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Name
                      _FieldLabel('Name', text, colors),
                      SizedBox(height: space.space2),
                      TextField(
                        controller: _nameController,
                        maxLength: 40,
                        style: text.bodyStrong.copyWith(color: colors.ink),
                        decoration: _sheetInputDecoration(
                          'e.g. Morning run',
                          colors,
                          text,
                          radius,
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                      SizedBox(height: space.space4),

                      // Icon grid
                      _FieldLabel('Icon', text, colors),
                      SizedBox(height: space.space2),
                      EmojiIconPicker(
                        selected: _icon,
                        onSelected: (value) => setState(() => _icon = value),
                        iconBuilder: (context, selected) => GridView.count(
                          crossAxisCount: 6,
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          mainAxisSpacing: space.space2,
                          crossAxisSpacing: space.space2,
                          childAspectRatio: 1,
                          children: [
                            for (final choice in habitIconChoices)
                              _IconTile(
                                key: Key('habit-icon-${choice.name}'),
                                icon: choice.icon,
                                selected: selected == choice.name,
                                tooltip: choice.name,
                                onTap: () =>
                                    setState(() => _icon = choice.name),
                              ),
                          ],
                        ),
                      ),
                      SizedBox(height: space.space4),

                      // Type
                      _FieldLabel('Type', text, colors),
                      SizedBox(height: space.space2),
                      SegmentedSelector(
                        segments: [
                          for (final segment in _kindSegments)
                            OrbitSegment(label: segment.$2),
                        ],
                        selectedIndex: _kindSegments.indexWhere(
                          (s) => s.$1 == _kind,
                        ),
                        accentColor: colors.habit,
                        onSelected: (i) => setState(() {
                          final value = _kindSegments[i].$1;
                          _kind = value;
                          if (_isNumericKind) {
                            _target = _clampTarget(value, _target);
                          }
                          // A steps habit needs at least two rows to be valid.
                          if (value == 'steps' && _steps.isEmpty) {
                            _steps.addAll([
                              _StepField(controller: TextEditingController()),
                              _StepField(controller: TextEditingController()),
                            ]);
                          }
                        }),
                      ),
                      SizedBox(height: space.space4),

                      // Daily target + unit (count/duration only)
                      if (_isNumericKind) ...[
                        _FieldLabel(
                          _kind == 'duration'
                              ? 'Target (minutes)'
                              : 'Daily target',
                          text,
                          colors,
                        ),
                        SizedBox(height: space.space2),
                        Row(
                          children: [
                            _TargetStepper(
                              value: _target,
                              rule: _targetRule,
                              onChanged: (v) => setState(() => _target = v),
                            ),
                            SizedBox(width: space.space3),
                            Expanded(
                              child: TextField(
                                controller: _unitController,
                                style: text.bodyStrong.copyWith(
                                  color: colors.ink,
                                ),
                                decoration: _sheetInputDecoration(
                                  _kind == 'duration'
                                      ? 'min'
                                      : 'Unit (optional)',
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

                      // Steps (only for the Steps kind)
                      if (_isStepsKind) ...[
                        _FieldLabel('Steps', text, colors),
                        SizedBox(height: space.space1),
                        Text(
                          '2 to 10 steps. Ticking them on Today fills the day.',
                          style: text.caption.copyWith(color: colors.text2),
                        ),
                        SizedBox(height: space.space2),
                        for (var i = 0; i < _steps.length; i++)
                          Padding(
                            padding: EdgeInsets.only(bottom: space.space2),
                            child: _StepRow(
                              step: _steps[i],
                              index: i,
                              onChanged: (_) => setState(() {}),
                              onMoveUp: i == 0
                                  ? null
                                  : () => _moveStep(i, i - 1),
                              onMoveDown: i == _steps.length - 1
                                  ? null
                                  : () => _moveStep(i, i + 1),
                              onRemove: () => _removeStep(i),
                            ),
                          ),
                        _AddStepButton(
                          key: const Key('add-step'),
                          enabled: _steps.length < 10,
                          onTap: _addStep,
                        ),
                        SizedBox(height: space.space4),
                      ],

                      // Schedule
                      _FieldLabel('Schedule', text, colors),
                      SizedBox(height: space.space2),
                      SegmentedSelector(
                        segments: [
                          for (final segment in _scheduleSegments)
                            OrbitSegment(label: segment.$2),
                        ],
                        selectedIndex: _scheduleSegments.indexWhere(
                          (s) => s.$1 == _schedule,
                        ),
                        accentColor: colors.habit,
                        onSelected: (i) =>
                            _selectSchedule(_scheduleSegments[i].$1),
                      ),
                      SizedBox(height: space.space3),
                      if (_schedule == 'custom')
                        _buildDayRow(space)
                      else if (_schedule == 'weekly')
                        _WeeklyStepper(
                          count: _weeklyCount,
                          onChanged: _setWeeklyCount,
                        ),
                      if (scheduleChanged) ...[
                        SizedBox(height: space.space2),
                        Text(
                          'Past streaks are recalculated with the new schedule.',
                          style: text.caption.copyWith(color: colors.text2),
                        ),
                      ],
                      SizedBox(height: space.space4),

                      // Done by Focus
                      _FocusCard(
                        on: _focusOn,
                        minutes: _focusMinutes,
                        onChanged: (on) => setState(() => _focusOn = on),
                        onMinutes: (minutes) =>
                            setState(() => _focusMinutes = minutes),
                      ),
                      SizedBox(height: space.space4),

                      // Edit-only actions.
                      if (_isEdit && habit != null) ...[
                        Row(
                          children: [
                            Expanded(
                              child: _SheetActionButton(
                                key: const Key('habit-pause'),
                                label: 'Pause habit…',
                                color: colors.ink,
                                onTap: _openPause,
                              ),
                            ),
                            SizedBox(width: space.space2),
                            Expanded(
                              child: _SheetActionButton(
                                key: const Key('habit-archive'),
                                label: 'Archive',
                                color: colors.alert,
                                onTap: _confirmArchive,
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: space.space4),
                      ],
                    ],
                  ),
                ),
              ),

            // Footer CTA.
            Container(
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: colors.hairline,
                    width: OrbitSizes.hairline,
                  ),
                ),
              ),
              padding: EdgeInsets.fromLTRB(
                space.space5,
                space.space3,
                space.space5,
                space.space5,
              ),
              child: _SheetCta(
                key: const Key('habit-save'),
                label: _isEdit ? 'Save' : 'Create habit',
                enabled: _isValid && !_saving,
                onTap: _save,
              ),
            ),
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
    return Text(label, style: text.labelS.copyWith(color: colors.text2));
  }
}

InputDecoration _sheetInputDecoration(
  String hint,
  OrbitColors colors,
  OrbitText text,
  OrbitRadius radius,
) {
  return InputDecoration(
    hintText: hint,
    hintStyle: text.body.copyWith(color: colors.text3),
    filled: true,
    fillColor: colors.surface2,
    isDense: true,
    contentPadding: EdgeInsets.symmetric(
      horizontal: OrbitSpace.standard.space4,
      vertical: OrbitSizes.fieldPaddingVertical,
    ),
    counterStyle: text.caption.copyWith(color: colors.text3),
    counterText: '',
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(radius.card),
      borderSide: BorderSide(color: colors.line, width: OrbitSizes.fieldBorder),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(radius.card),
      borderSide: BorderSide(color: colors.line, width: OrbitSizes.fieldBorder),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(radius.card),
      borderSide: BorderSide(
        color: colors.habit,
        width: OrbitSizes.fieldBorder,
      ),
    ),
  );
}

/// One icon-grid tile: surface2 unselected, accent when picked.
class _IconTile extends StatelessWidget {
  const _IconTile({
    required this.icon,
    required this.selected,
    required this.onTap,
    this.tooltip,
    super.key,
  });

  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final radius = context.orbitRadius;
    final color = selected ? colors.onAccent : colors.ink;
    return Semantics(
      button: true,
      selected: selected,
      label: tooltip,
      child: Material(
        color: selected ? colors.accent : colors.surface2,
        shape: orbitShape(
          radius.iconTile,
          side: BorderSide(color: selected ? colors.accent : colors.surface2),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Center(
            child: Icon(icon, size: OrbitSizes.iconLarge, color: color),
          ),
        ),
      ),
    );
  }
}

/// One weekday cell in the Custom schedule row.
class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final radius = context.orbitRadius;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: selected ? colors.accent : Colors.transparent,
        shape: orbitShape(
          radius.chip,
          side: BorderSide(color: selected ? colors.accent : colors.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: OrbitSizes.controlCompact,
            child: Center(
              child: Text(
                label,
                style: text.label.copyWith(
                  color: selected ? colors.onAccent : colors.text2,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Daily target" stepper for count/duration kinds: − [value] + with
/// tap = one step and accelerating long-press repeat. The value clamps
/// to the kind's range; the unit stays a plain text field beside it.
class _TargetStepper extends StatelessWidget {
  const _TargetStepper({
    required this.value,
    required this.rule,
    required this.onChanged,
  });

  final int value;
  final ({int step, int min, int max}) rule;
  final ValueChanged<int> onChanged;

  void _bump(int delta) {
    onChanged((value + delta * rule.step).clamp(rule.min, rule.max));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: space.space2,
        vertical: space.space2,
      ),
      decoration: ShapeDecoration(
        color: colors.surface2,
        shape: orbitShape(radius.card),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          OrbitStepButton(
            key: const Key('habit-target-minus'),
            icon: LucideIcons.minus,
            tooltip: 'Lower target',
            onTap: () => _bump(-1),
          ),
          SizedBox(
            width: OrbitSizes.stepperValueWidth * 2,
            child: Center(
              child: Text(
                '$value',
                key: const Key('habit-target-value'),
                style: text.cardTitle.copyWith(color: colors.ink),
              ),
            ),
          ),
          OrbitStepButton(
            key: const Key('habit-target-plus'),
            icon: LucideIcons.plus,
            tooltip: 'Raise target',
            onTap: () => _bump(1),
          ),
        ],
      ),
    );
  }
}

/// "Times per week" row with − / + steppers (Weekly schedule).
class _WeeklyStepper extends StatelessWidget {
  const _WeeklyStepper({required this.count, required this.onChanged});

  final int count;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: space.space2,
        vertical: space.space2,
      ),
      decoration: ShapeDecoration(
        color: colors.surface2,
        shape: orbitShape(radius.card),
      ),
      child: Row(
        children: [
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(left: space.space2),
              child: Text(
                'Times per week',
                style: text.bodyStrong.copyWith(color: colors.ink),
              ),
            ),
          ),
          _StepperButton(
            key: const Key('weekly-minus'),
            icon: LucideIcons.minus,
            tooltip: 'Fewer',
            onTap: count <= 1 ? null : () => onChanged(count - 1),
          ),
          SizedBox(
            width: OrbitSizes.stepperValueWidth,
            child: Center(
              child: Text(
                '$count',
                style: text.cardTitle.copyWith(color: colors.ink),
              ),
            ),
          ),
          _StepperButton(
            key: const Key('weekly-plus'),
            icon: LucideIcons.plus,
            tooltip: 'More',
            onTap: count >= 7 ? null : () => onChanged(count + 1),
          ),
        ],
      ),
    );
  }
}

class _StepperButton extends StatelessWidget {
  const _StepperButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    super.key,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final radius = context.orbitRadius;
    return Semantics(
      button: true,
      label: tooltip,
      child: Material(
        color: colors.surface,
        shape: orbitShape(radius.iconTile),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: OrbitSizes.controlSmall,
            height: OrbitSizes.controlSmall,
            child: Center(
              child: Icon(
                icon,
                size: OrbitSizes.iconMedium,
                color: onTap == null ? colors.disabled : colors.ink,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One editable step row: text field plus move/remove controls.
class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.step,
    required this.index,
    required this.onChanged,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onRemove,
  });

  final _StepField step;
  final int index;
  final ValueChanged<String> onChanged;
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Container(
      decoration: ShapeDecoration(
        color: colors.surface2,
        shape: orbitShape(radius.card),
      ),
      padding: EdgeInsets.only(left: space.space4, right: space.space1),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              key: Key('step-field-$index'),
              controller: step.controller,
              maxLength: 60,
              style: text.bodyStrong.copyWith(color: colors.ink),
              decoration: InputDecoration(
                hintText: 'Step ${index + 1}',
                hintStyle: text.body.copyWith(color: colors.text3),
                counterText: '',
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                isDense: true,
                contentPadding: EdgeInsets.symmetric(vertical: space.space3),
              ),
              onChanged: onChanged,
            ),
          ),
          _StepIcon(
            tooltip: 'Move up',
            icon: LucideIcons.arrowUp,
            enabled: onMoveUp != null,
            onTap: onMoveUp,
          ),
          _StepIcon(
            tooltip: 'Move down',
            icon: LucideIcons.arrowDown,
            enabled: onMoveDown != null,
            onTap: onMoveDown,
          ),
          _StepIcon(
            tooltip: 'Remove step',
            icon: LucideIcons.trash2,
            color: colors.alert,
            enabled: true,
            onTap: onRemove,
          ),
        ],
      ),
    );
  }
}

class _StepIcon extends StatelessWidget {
  const _StepIcon({
    required this.tooltip,
    required this.icon,
    required this.enabled,
    required this.onTap,
    this.color,
  });

  final String tooltip;
  final IconData icon;
  final bool enabled;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    return IconButton(
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      icon: Icon(
        icon,
        size: OrbitSizes.iconSmall,
        color: !enabled ? colors.disabled : (color ?? colors.muted),
      ),
      onPressed: enabled ? onTap : null,
    );
  }
}

/// Dashed-looking "add step" row (solid `line` border — Flutter has no
/// dashed border; nearest token).
class _AddStepButton extends StatelessWidget {
  const _AddStepButton({required this.enabled, required this.onTap, super.key});

  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final radius = context.orbitRadius;
    return Semantics(
      button: true,
      label: 'Add step',
      child: Material(
        color: Colors.transparent,
        shape: orbitShape(
          radius.card,
          side: BorderSide(color: colors.line, width: OrbitSizes.fieldBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onTap : null,
          child: SizedBox(
            height: OrbitSizes.controlSmall,
            child: Center(
              child: Text(
                '+ Add step',
                style: text.labelS.copyWith(
                  color: enabled ? colors.text2 : colors.disabled,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Edit-mode row button: Pause habit… / Archive.
class _SheetActionButton extends StatelessWidget {
  const _SheetActionButton({
    required this.label,
    required this.color,
    required this.onTap,
    super.key,
  });

  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final radius = context.orbitRadius;
    return Material(
      color: colors.surface2,
      shape: orbitShape(radius.card),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: OrbitSizes.controlCompact,
          child: Center(
            child: Text(label, style: text.label.copyWith(color: color)),
          ),
        ),
      ),
    );
  }
}

/// 44px circular-ish icon button used by the sheet header.
class _SheetIconButton extends StatelessWidget {
  const _SheetIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    super.key,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final radius = context.orbitRadius;
    return Semantics(
      button: true,
      label: tooltip,
      child: Material(
        color: colors.surface2,
        shape: orbitShape(radius.iconTile),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox(
            width: OrbitSizes.controlCompact,
            height: OrbitSizes.controlCompact,
            child: Icon(icon, size: OrbitSizes.iconMedium, color: colors.ink),
          ),
        ),
      ),
    );
  }
}

/// Full-width white CTA (accent fill, onAccent text, 52dp).
class _SheetCta extends StatelessWidget {
  const _SheetCta({
    required this.label,
    required this.enabled,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final radius = context.orbitRadius;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: Material(
        color: colors.accent,
        shape: orbitShape(radius.fab),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onTap : null,
          child: SizedBox(
            height: OrbitSizes.controlTall,
            child: Center(
              child: Text(
                label,
                style: text.rowTitle.copyWith(color: colors.onAccent),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One editable step row: an existing step id (null = new) plus its text.
class _StepField {
  _StepField({this.id, required this.controller});

  final int? id;
  final TextEditingController controller;
}

/// "Done by Focus" card (values/sheet-habit.md): title + helper on the
/// left, an Off/On toggle on the right. When on, a minutes stepper
/// (5-180, step 5 — the Focus session bounds) appears below.
class _FocusCard extends StatelessWidget {
  const _FocusCard({
    required this.on,
    required this.minutes,
    required this.onChanged,
    required this.onMinutes,
  });

  final bool on;
  final int minutes;
  final ValueChanged<bool> onChanged;
  final ValueChanged<int> onMinutes;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Container(
      key: const Key('habit-focus-card'),
      padding: EdgeInsets.symmetric(
        horizontal: space.space3,
        vertical: space.space3,
      ),
      decoration: ShapeDecoration(
        color: colors.surface,
        shape: orbitShape(radius.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Done by Focus',
                      style: text.bodyStrong.copyWith(color: colors.ink),
                    ),
                    SizedBox(height: space.space1),
                    Text(
                      'Ticks itself after $minutes min of Focus on it',
                      style: text.caption.copyWith(color: colors.text2),
                    ),
                  ],
                ),
              ),
              SizedBox(width: space.space2),
              _FocusToggle(on: on, onChanged: onChanged),
            ],
          ),
          if (on) ...[
            SizedBox(height: space.space3),
            _FocusMinutesStepper(minutes: minutes, onChanged: onMinutes),
          ],
        ],
      ),
    );
  }
}

/// Off/On segmented toggle inside the Focus card: surface2 track,
/// accent segment when selected (values/sheet-habit.md).
class _FocusToggle extends StatelessWidget {
  const _FocusToggle({required this.on, required this.onChanged});

  final bool on;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Container(
      padding: EdgeInsets.all(space.space1),
      decoration: ShapeDecoration(
        color: colors.surface2,
        shape: orbitShape(radius.chip),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _FocusToggleButton(
            key: const Key('habit-focus-off'),
            label: 'Off',
            selected: !on,
            onTap: () => onChanged(false),
          ),
          _FocusToggleButton(
            key: const Key('habit-focus-on'),
            label: 'On',
            selected: on,
            onTap: () => onChanged(true),
          ),
        ],
      ),
    );
  }
}

class _FocusToggleButton extends StatelessWidget {
  const _FocusToggleButton({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final radius = context.orbitRadius;

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: selected ? colors.accent : Colors.transparent,
        shape: orbitShape(radius.segment),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: OrbitSizes.controlCompact,
            height: OrbitSizes.segmentHeight,
            child: Center(
              child: Text(
                label,
                style: text.labelS.copyWith(
                  fontWeight: FontWeight.w800,
                  color: selected ? colors.onAccent : colors.text3,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Focus minutes" row with − / + steppers, 5-180 in steps of 5.
class _FocusMinutesStepper extends StatelessWidget {
  const _FocusMinutesStepper({required this.minutes, required this.onChanged});

  final int minutes;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;

    return Row(
      children: [
        Expanded(
          child: Text(
            'Focus minutes',
            style: text.bodyStrong.copyWith(color: colors.ink),
          ),
        ),
        _StepperButton(
          key: const Key('focus-minutes-minus'),
          icon: LucideIcons.minus,
          tooltip: 'Fewer',
          onTap: minutes <= FocusController.minPlannedMinutes
              ? null
              : () => onChanged(minutes - 5),
        ),
        SizedBox(
          width: OrbitSizes.stepperValueWidth * 2,
          child: Center(
            child: Text(
              '$minutes min',
              style: text.bodyStrong.copyWith(color: colors.ink),
            ),
          ),
        ),
        _StepperButton(
          key: const Key('focus-minutes-plus'),
          icon: LucideIcons.plus,
          tooltip: 'More',
          onTap: minutes >= FocusController.maxPlannedMinutes
              ? null
              : () => onChanged(minutes + 5),
        ),
        SizedBox(width: space.space1),
      ],
    );
  }
}
