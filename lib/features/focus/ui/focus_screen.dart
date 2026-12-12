import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/db/app_database.dart' show Habit;
import '../../../core/theme/orbit_sizes.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/time/clock.dart';
import '../../../core/widgets/orbit_sheet.dart';
import '../../../core/widgets/segmented_selector.dart';
import '../../habits/providers/habit_providers.dart' show allHabitsProvider;
import '../domain/focus_engine.dart';
import '../providers/focus_providers.dart';
import 'focus_format.dart';
import 'focus_ring.dart';

/// Focus setup and running screen (docs/redesign/REDESIGN-SPEC.md §7).
///
/// Everything about a session lives in the engine/provider layer; this screen
/// only chooses the setup, starts/pauses/stops through [FocusController] and
/// paints values read from the injected clock.
class FocusScreen extends ConsumerStatefulWidget {
  const FocusScreen({super.key});

  @override
  ConsumerState<FocusScreen> createState() => _FocusScreenState();
}

class _FocusScreenState extends ConsumerState<FocusScreen> {
  static const _presetMinutes = <int>[15, 25, 45, 60];

  FocusMode _mode = FocusMode.pomodoro;
  int _plannedMin = 25;
  int? _habitId;
  bool _tickEnabled = true;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final habits = (ref.watch(allHabitsProvider).value ?? const <Habit>[])
        .where((habit) => habit.archivedAt == null)
        .toList(growable: false);

    return Scaffold(
      backgroundColor: colors.ground,
      body: SafeArea(child: _buildSetup(context, habits)),
    );
  }

  // ---------------------------------------------------------------------
  // Setup
  // ---------------------------------------------------------------------

  Widget _buildSetup(BuildContext context, List<Habit> habits) {
    final space = context.orbitSpace;
    final selectedHabit = _habitFor(habits, _habitId);
    final now = ref.watch(nowTickProvider).value ?? ref.read(clockProvider)();

    return Column(
      children: [
        _header(context),
        Expanded(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              space.space5,
              space.space2,
              space.space5,
              space.space4,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: FocusRing(
                    progress: _mode == FocusMode.flowtime ? 0 : 1,
                    showProgress: _mode != FocusMode.flowtime,
                    phaseLabel: _idlePhase,
                    timeText: _mode == FocusMode.flowtime
                        ? '00:00'
                        : '$_plannedMin:00',
                    endsText: _mode == FocusMode.flowtime
                        ? 'Stop when you lose focus'
                        : formatFocusEndsAt(
                            now.add(Duration(minutes: _plannedMin)),
                          ),
                  ),
                ),
                SizedBox(height: space.space3),
                _modePicker(context),
                SizedBox(height: space.space3),
                if (_mode == FocusMode.timer)
                  _timerPresets(context)
                else if (_mode == FocusMode.pomodoro)
                  _pomodoroChips(context),
                SizedBox(height: space.space3),
                _habitCard(context, habits, selectedHabit),
                if (selectedHabit?.focusMinutes != null) ...[
                  SizedBox(height: space.space3),
                  _tickRow(context, selectedHabit!),
                ],
              ],
            ),
          ),
        ),
        _startButton(context),
      ],
    );
  }

  String get _idlePhase => switch (_mode) {
    FocusMode.timer => 'Timer',
    FocusMode.pomodoro => 'Pomodoro',
    FocusMode.flowtime => 'Counts up',
  };

  Widget _header(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;

    Widget iconButton(
      Key key,
      IconData icon,
      String label,
      VoidCallback onTap,
    ) {
      return Semantics(
        button: true,
        label: label,
        child: InkWell(
          key: key,
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(icon, size: 20, color: colors.ink),
          ),
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(
        space.space5,
        space.space4,
        space.space5,
        space.space2,
      ),
      child: Row(
        children: [
          iconButton(const Key('focus-close'), LucideIcons.x, 'Close', _close),
          SizedBox(width: space.space1),
          Text(
            'Focus',
            style: text.pageTitle.copyWith(color: colors.ink),
          ),
          const Spacer(),
          iconButton(
            const Key('focus-stats'),
            LucideIcons.barChart3,
            'Focus stats',
            _openStats,
          ),
          SizedBox(width: space.space1),
          iconButton(
            const Key('focus-history'),
            LucideIcons.history,
            'History',
            _openStats,
          ),
        ],
      ),
    );
  }

  Widget _modePicker(BuildContext context) {
    final colors = context.orbitColors;
    return SegmentedSelector(
      segments: const [
        OrbitSegment(label: 'Timer', icon: LucideIcons.timer),
        OrbitSegment(label: 'Pomodoro', icon: LucideIcons.repeat2),
        OrbitSegment(label: 'Flowtime', icon: LucideIcons.infinity),
      ],
      selectedIndex: _mode.index,
      accentColor: colors.accent,
      onSelected: (index) {
        setState(() => _mode = FocusMode.values[index]);
      },
    );
  }

  Widget _timerPresets(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    Widget preset(int minutes) {
      final selected = _plannedMin == minutes;
      return Expanded(
        child: GestureDetector(
          key: Key('focus-preset-$minutes'),
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _plannedMin = minutes),
          child: Container(
            height: 40,
            alignment: Alignment.center,
            decoration: ShapeDecoration(
              color: colors.surface,
              shape: orbitShape(
                radius.chip,
                side: BorderSide(
                  color: selected ? colors.ink : colors.surface,
                ),
              ),
            ),
            child: Text(
              '$minutes min',
              style: text.label.copyWith(
                color: selected ? colors.ink : colors.text2,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        for (var i = 0; i < _presetMinutes.length; i++) ...[
          if (i > 0) SizedBox(width: space.space2),
          preset(_presetMinutes[i]),
        ],
        SizedBox(width: space.space2),
        Semantics(
          button: true,
          label: 'Custom length',
          child: GestureDetector(
            key: const Key('focus-custom'),
            onTap: _openCustomLength,
            child: Container(
              width: 44,
              height: 40,
              decoration: ShapeDecoration(
                color: colors.surface,
                shape: orbitShape(radius.chip),
              ),
              child: Icon(LucideIcons.pencil, size: 16, color: colors.ink),
            ),
          ),
        ),
      ],
    );
  }

  Widget _pomodoroChips(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    Widget chip(String label) {
      return Expanded(
        child: Container(
          height: 40,
          alignment: Alignment.center,
          decoration: ShapeDecoration(
            color: colors.surface,
            shape: orbitShape(radius.chip),
          ),
          child: Text(
            label,
            style: text.labelS.copyWith(
              color: colors.text2,
              fontWeight: FontWeight.w700,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      );
    }

    return Row(
      children: [
        chip('${FocusController.defaultFocusMinutes} focus'),
        SizedBox(width: space.space2),
        chip('${FocusController.defaultBreakMinutes} break'),
        SizedBox(width: space.space2),
        chip('${FocusController.defaultRounds} rounds'),
      ],
    );
  }

  Widget _habitCard(
    BuildContext context,
    List<Habit> habits,
    Habit? selectedHabit,
  ) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final shown = habits.take(6).toList(growable: false);

    Widget chip({
      required Key key,
      required String label,
      required bool selected,
      required VoidCallback onTap,
    }) {
      return Padding(
        padding: EdgeInsets.only(right: space.space2),
        child: GestureDetector(
          key: key,
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            height: 34,
            padding: EdgeInsets.symmetric(horizontal: space.space3 + 2),
            alignment: Alignment.center,
            decoration: ShapeDecoration(
              color: selected ? colors.accent : Colors.transparent,
              shape: orbitShape(
                radius.chip,
                side: BorderSide(
                  color: selected ? colors.accent : colors.line,
                ),
              ),
            ),
            child: Text(
              label,
              style: text.labelS.copyWith(
                color: selected ? colors.onAccent : colors.text2,
                fontWeight: FontWeight.w700,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      );
    }

    return Container(
      padding: EdgeInsets.all(space.space3),
      decoration: ShapeDecoration(
        color: colors.surface,
        shape: orbitShape(radius.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'What are you focusing on?',
            style: text.caption.copyWith(color: colors.text2),
          ),
          SizedBox(height: space.space3),
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: ShapeDecoration(
                  color: colors.surface2,
                  shape: orbitShape(radius.chip),
                ),
                child: Icon(LucideIcons.target, size: 15, color: colors.ink),
              ),
              SizedBox(width: space.space3),
              Expanded(
                child: Text(
                  selectedHabit?.name ?? 'Free session',
                  style: text.cardTitle.copyWith(
                    color: colors.ink,
                    fontWeight: FontWeight.w800,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Icon(
                LucideIcons.chevronRight,
                size: 16,
                color: colors.text2,
              ),
            ],
          ),
          SizedBox(height: space.space3),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final habit in shown)
                  chip(
                    key: Key('focus-habit-${habit.id}'),
                    label: habit.name,
                    selected: habit.id == _habitId,
                    onTap: () => setState(() {
                      _habitId = _habitId == habit.id ? null : habit.id;
                    }),
                  ),
                chip(
                  key: const Key('focus-habit-free'),
                  label: 'Free session',
                  selected: _habitId == null,
                  onTap: () => setState(() => _habitId = null),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _tickRow(BuildContext context, Habit habit) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    Widget segment(bool on) {
      final selected = _tickEnabled == on;
      return GestureDetector(
        key: Key('focus-tick-${on ? 'on' : 'off'}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _tickEnabled = on),
        child: Container(
          width: 44,
          height: OrbitSizes.segmentHeight,
          alignment: Alignment.center,
          decoration: selected
              ? ShapeDecoration(
                  color: colors.accent,
                  shape: orbitShape(radius.segment),
                )
              : null,
          child: Text(
            on ? 'On' : 'Off',
            style: text.labelS.copyWith(
              color: selected ? colors.onAccent : colors.text3,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      );
    }

    return Container(
      padding: EdgeInsets.only(top: space.space3),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: colors.line, width: OrbitSizes.hairline),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Tick ${habit.name} when done',
                  style: text.label.copyWith(color: colors.ink),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  'After ${habit.focusMinutes} min of focus today',
                  style: text.caption.copyWith(
                    color: colors.text2,
                    fontWeight: FontWeight.w500,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          SizedBox(width: space.space3),
          Semantics(
            label: 'Tick habit when done',
            child: Container(
              padding: EdgeInsets.all(3),
              decoration: ShapeDecoration(
                color: colors.surface2,
                shape: orbitShape(radius.chip),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [segment(false), segment(true)],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _startButton(BuildContext context) {
    final space = context.orbitSpace;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        space.space4,
        space.space3,
        space.space4,
        space.space6 + space.space1,
      ),
      child: _CtaButton(
        key: const Key('focus-start'),
        label: _mode == FocusMode.flowtime
            ? 'Start flow'
            : 'Start session · $_plannedMin min',
        icon: LucideIcons.play,
        onTap: _start,
      ),
    );
  }

  // ---------------------------------------------------------------------
  // Actions
  // ---------------------------------------------------------------------

  Future<void> _start() async {
    await ref
        .read(focusControllerProvider)
        .start(
          mode: _mode,
          plannedMin: _mode == FocusMode.flowtime ? null : _plannedMin,
          habitId: _tickEnabled ? _habitId : null,
        );
  }

  Future<void> _openCustomLength() async {
    final picked = await showOrbitSheet<int>(
      context,
      builder: (context) => _CustomLengthSheet(initial: _plannedMin),
    );
    if (picked != null && mounted) {
      setState(() => _plannedMin = picked);
    }
  }

  void _close() {
    if (context.canPop()) {
      context.pop();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  void _openStats() {
    context.push('/focus/stats');
  }

  Habit? _habitFor(List<Habit> habits, int? id) {
    if (id == null) return null;
    for (final habit in habits) {
      if (habit.id == id) return habit;
    }
    return null;
  }
}

class _CtaButton extends StatelessWidget {
  const _CtaButton({
    required this.label,
    required this.icon,
    required this.onTap,
    super.key,
  });

  final String label;
  final IconData icon;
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
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 54,
          decoration: ShapeDecoration(
            color: colors.accent,
            shape: orbitShape(radius.fab),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: colors.onAccent),
              SizedBox(width: space.space3),
              Flexible(
                child: Text(
                  label,
                  style: text.cardTitle.copyWith(
                    color: colors.onAccent,
                    fontWeight: FontWeight.w800,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The custom Timer length sheet: a 5–180 minute stepper and a white Set.
class _CustomLengthSheet extends StatefulWidget {
  const _CustomLengthSheet({required this.initial});

  final int initial;

  @override
  State<_CustomLengthSheet> createState() => _CustomLengthSheetState();
}

class _CustomLengthSheetState extends State<_CustomLengthSheet> {
  static const _step = 5;
  static const _min = FocusController.minPlannedMinutes;
  static const _max = FocusController.maxPlannedMinutes;

  late int _minutes = widget.initial.clamp(_min, _max);

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    Widget stepButton(Key key, IconData icon, VoidCallback onTap) {
      return GestureDetector(
        key: key,
        onTap: onTap,
        child: Container(
          width: OrbitSizes.controlCompact,
          height: OrbitSizes.controlCompact,
          decoration: ShapeDecoration(
            color: colors.surface2,
            shape: orbitShape(radius.chip),
          ),
          child: Icon(icon, size: OrbitSizes.iconMedium, color: colors.ink),
        ),
      );
    }

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          space.space5,
          space.space5,
          space.space5,
          space.space4,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Custom length',
              style: text.sheetTitle.copyWith(color: colors.ink),
            ),
            SizedBox(height: space.space2),
            Text(
              '5 to 180 minutes, in steps of 5.',
              style: text.caption.copyWith(color: colors.text2),
            ),
            SizedBox(height: space.space5),
            Row(
              children: [
                stepButton(
                  const Key('focus-custom-minus'),
                  LucideIcons.minus,
                  _minutes <= _min
                      ? () {}
                      : () => setState(() => _minutes -= _step),
                ),
                Expanded(
                  child: Center(
                    child: Text(
                      '$_minutes min',
                      style: text.section.copyWith(color: colors.ink),
                    ),
                  ),
                ),
                stepButton(
                  const Key('focus-custom-plus'),
                  LucideIcons.plus,
                  _minutes >= _max
                      ? () {}
                      : () => setState(() => _minutes += _step),
                ),
              ],
            ),
            SizedBox(height: space.space5),
            _CtaButton(
              key: const Key('focus-custom-set'),
              label: 'Set',
              icon: LucideIcons.check,
              onTap: () => Navigator.of(context).pop(_minutes),
            ),
          ],
        ),
      ),
    );
  }
}
