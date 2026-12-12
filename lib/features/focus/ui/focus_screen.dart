import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/alarm/focus_alarm.dart';
import '../../../core/db/app_database.dart' show Habit;
import '../../../core/haptics.dart';
import '../../../core/theme/orbit_sizes.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/time/clock.dart';
import '../../../core/widgets/orbit_glyph.dart';
import '../../../core/widgets/orbit_sheet.dart';
import '../../../core/widgets/segmented_selector.dart';
import '../../appearance/providers/appearance_providers.dart'
    show settingsRepositoryProvider;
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
  static const _alarmId = 7301;
  static const _permissionAskedKey = 'focus.alarmPermissionAsked';

  FocusMode _mode = FocusMode.pomodoro;
  int _plannedMin = 25;
  int? _habitId;
  bool _tickEnabled = true;

  Timer? _ticker;
  bool _syncing = false;
  String? _alarmSignature;

  @override
  void initState() {
    super.initState();
    ref.listenManual<AsyncValue<ActiveFocusSession?>>(
      activeFocusSessionProvider,
      (previous, next) => _handleSession(next.value),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _handleSession(ref.read(activeFocusSessionProvider).value);
      }
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _ticker = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final habits = (ref.watch(allHabitsProvider).value ?? const <Habit>[])
        .where((habit) => habit.archivedAt == null)
        .toList(growable: false);
    final session = ref.watch(activeFocusSessionProvider).value;

    return Scaffold(
      backgroundColor: colors.ground,
      body: SafeArea(
        child: session == null
            ? _buildSetup(context, habits)
            : _buildRunning(context, session, habits),
      ),
    );
  }

  // ---------------------------------------------------------------------
  // Running
  // ---------------------------------------------------------------------

  void _handleSession(ActiveFocusSession? session) {
    if (!mounted) return;
    final paused = session?.pausedAt != null;
    if (session == null || paused) {
      _stopTicker();
    } else {
      _ensureTicker();
      if (ref.read(focusEngineProvider).isBlockComplete(session)) {
        unawaited(_syncIfNeeded());
      }
    }
    unawaited(_updateAlarm(session));
  }

  /// Re-schedules the single native alarm for the current block, or cancels
  /// it when there is nothing to wait for (Flowtime, paused or no session).
  /// The signature dedupes the listener and the post-frame restore call.
  Future<void> _updateAlarm(ActiveFocusSession? session) async {
    final paused = session?.pausedAt != null;
    final running = session != null &&
            session.mode != FocusMode.flowtime &&
            !paused
        ? session
        : null;
    final remaining = running == null
        ? null
        : ref.read(focusEngineProvider).getRemainingMs(running);
    final at = remaining == null
        ? null
        : ref.read(clockProvider)().add(
            Duration(milliseconds: remaining),
          );
    final signature = running == null || at == null
        ? 'none'
        : '${at.millisecondsSinceEpoch}|${running.phase.name}|${running.round}';
    if (signature == _alarmSignature) return;
    _alarmSignature = signature;

    final alarm = ref.read(focusAlarmProvider);
    await alarm.cancel(_alarmId);
    if (running == null || at == null) return;

    final isBreak = running.phase == FocusPhase.breakTime;
    await alarm.schedule(
      id: _alarmId,
      at: at,
      title: isBreak ? 'Break over' : 'Focus done',
      body: _habitName(running.habitId) ?? 'Focus session',
    );
  }

  String? _habitName(int? id) {
    if (id == null) return null;
    final habits = ref.read(allHabitsProvider).value ?? const <Habit>[];
    for (final habit in habits) {
      if (habit.id == id) return habit.name;
    }
    return null;
  }

  Future<void> _askPermissionOnce() async {
    final settings = ref.read(settingsRepositoryProvider);
    if (await settings.get(_permissionAskedKey) == '1') return;
    await ref.read(focusAlarmProvider).requestNotificationPermission();
    await settings.set(_permissionAskedKey, '1');
  }

  void _ensureTicker() {
    if (_ticker != null) return;
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {});
      unawaited(_syncIfNeeded(hapticWhenComplete: true));
    });
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
  }

  Future<void> _syncIfNeeded({bool hapticWhenComplete = false}) async {
    if (_syncing) return;
    final session = ref.read(activeFocusSessionProvider).value;
    if (session == null || session.pausedAt != null) return;
    if (!ref.read(focusEngineProvider).isBlockComplete(session)) return;
    if (hapticWhenComplete) {
      unawaited(orbitHaptic(ref, HapticFeedback.heavyImpact));
    }
    _syncing = true;
    try {
      await ref.read(focusControllerProvider).sync();
    } finally {
      _syncing = false;
    }
  }

  Widget _buildRunning(
    BuildContext context,
    ActiveFocusSession session,
    List<Habit> habits,
  ) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final engine = ref.read(focusEngineProvider);
    final paused = session.pausedAt != null;
    final isFlowtime = session.mode == FocusMode.flowtime;
    final remaining = engine.getRemainingMs(session);
    final elapsed = engine.getElapsedMs(session);
    final planned = engine.getBlockPlannedMs(session);
    final progress = !isFlowtime && planned != null && planned > 0
        ? (remaining ?? 0) / planned
        : 1.0;
    final habit = _habitFor(habits, session.habitId);
    final now = ref.read(clockProvider)();

    return Column(
      children: [
        _header(context),
        Expanded(
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(horizontal: space.space5),
            child: Column(
              children: [
                SizedBox(height: space.space4),
                FocusRing(
                  progress: progress,
                  showProgress: !isFlowtime,
                  phaseLabel: _runningPhase(session, paused: paused),
                  timeText: formatFocusClock(
                    isFlowtime ? elapsed : (remaining ?? 0),
                    countdown: !isFlowtime,
                  ),
                  endsText: isFlowtime || paused
                      ? null
                      : formatFocusEndsAt(
                          now.add(Duration(milliseconds: remaining ?? 0)),
                        ),
                ),
                SizedBox(height: space.space4),
                Text(
                  habit?.name ?? 'Free session',
                  textAlign: TextAlign.center,
                  style: text.section.copyWith(color: colors.ink),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                Text(
                  _runningSubtitle(session, habit),
                  textAlign: TextAlign.center,
                  style: text.label.copyWith(
                    color: colors.text2,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (session.mode == FocusMode.pomodoro) ...[
                  SizedBox(height: space.space2),
                  _roundBars(context, session),
                ],
                SizedBox(height: space.space6),
              ],
            ),
          ),
        ),
        _runningControls(context, session, paused),
      ],
    );
  }

  String _runningPhase(ActiveFocusSession session, {required bool paused}) {
    if (paused) return 'Paused';
    if (session.mode == FocusMode.pomodoro) {
      final label = session.phase == FocusPhase.breakTime ? 'Break' : 'Focus';
      return '$label · round ${session.round} of ${session.rounds}';
    }
    return 'Focusing';
  }

  String _runningSubtitle(ActiveFocusSession session, Habit? habit) {
    final focusMinutes = habit?.focusMinutes;
    if (habit != null && focusMinutes != null && _tickEnabled) {
      return 'Ticks ${habit.name} at $focusMinutes min';
    }
    if (session.mode == FocusMode.pomodoro &&
        session.phase == FocusPhase.focus &&
        session.round < session.rounds) {
      return '${session.breakMin} min break next';
    }
    return 'Focus time only';
  }

  Widget _roundBars(BuildContext context, ActiveFocusSession session) {
    final colors = context.orbitColors;

    Color barColor(int index) {
      if (index < session.round) return colors.accent;
      if (index == session.round) return colors.text2;
      return colors.line;
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < session.rounds; i++)
          Padding(
            padding: EdgeInsets.only(right: i == session.rounds - 1 ? 0 : 6),
            child: Container(
              key: Key('focus-round-bar-${i + 1}'),
              width: 28,
              height: 4,
              decoration: BoxDecoration(
                color: barColor(i + 1),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
      ],
    );
  }

  Widget _runningControls(
    BuildContext context,
    ActiveFocusSession session,
    bool paused,
  ) {
    final colors = context.orbitColors;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        space.space4,
        space.space3,
        space.space4,
        space.space6 + space.space1,
      ),
      child: Row(
        children: [
          Semantics(
            button: true,
            label: 'Stop session',
            child: GestureDetector(
              key: const Key('focus-stop'),
              onTap: _confirmStop,
              child: Container(
                width: 54,
                height: 54,
                decoration: ShapeDecoration(
                  color: colors.surface2,
                  shape: orbitShape(radius.fab),
                ),
                child: Icon(
                  LucideIcons.square,
                  size: OrbitSizes.iconMedium,
                  color: colors.ink,
                ),
              ),
            ),
          ),
          SizedBox(width: space.space3),
          Expanded(
            child: _CtaButton(
              key: const Key('focus-pause'),
              label: paused ? 'Resume' : 'Pause',
              icon: paused ? LucideIcons.play : LucideIcons.pause,
              onTap: paused ? _resume : _pause,
            ),
          ),
        ],
      ),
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
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(left: space.space1),
              child: Text(
                'Focus',
                style: text.pageTitle.copyWith(color: colors.ink),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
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
        unawaited(orbitHaptic(ref, HapticFeedback.selectionClick));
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
          onTap: () {
            unawaited(orbitHaptic(ref, HapticFeedback.selectionClick));
            setState(() => _plannedMin = minutes);
          },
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
                child: OrbitGlyph(
                  icon: selectedHabit?.icon,
                  fallback: LucideIcons.target,
                  size: 15,
                  color: colors.ink,
                ),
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
    await orbitHaptic(ref, HapticFeedback.mediumImpact);
    await _askPermissionOnce();
    await ref
        .read(focusControllerProvider)
        .start(
          mode: _mode,
          plannedMin: _mode == FocusMode.flowtime ? null : _plannedMin,
          habitId: _tickEnabled ? _habitId : null,
        );
  }

  Future<void> _pause() async {
    await orbitHaptic(ref, HapticFeedback.mediumImpact);
    await ref.read(focusControllerProvider).pause();
  }

  Future<void> _resume() async {
    await orbitHaptic(ref, HapticFeedback.mediumImpact);
    await ref.read(focusControllerProvider).resume();
  }

  Future<void> _confirmStop() async {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final session = ref.read(activeFocusSessionProvider).value;
    if (session == null) return;

    final elapsed = ref.read(focusEngineProvider).getElapsedMs(session);
    final needsConfirm = session.phase == FocusPhase.focus &&
        elapsed > Duration.millisecondsPerMinute;
    if (needsConfirm) {
      final minutes = elapsed ~/ Duration.millisecondsPerMinute;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: colors.surface,
          title: Text('Stop session?', style: text.rowTitle),
          content: Text(
            'You have focused $minutes min. Stopping saves this session.',
            style: text.body.copyWith(color: colors.muted),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text('Keep going', style: text.body),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(
                'Stop',
                style: text.label.copyWith(color: colors.alert),
              ),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    await orbitHaptic(ref, HapticFeedback.mediumImpact);
    await ref.read(focusControllerProvider).stop();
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
                      key: const Key('focus-custom-value'),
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
