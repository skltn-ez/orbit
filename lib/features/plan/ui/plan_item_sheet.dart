import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/db/app_database.dart';
import '../../../core/theme/orbit_sizes.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/time/kathmandu_day.dart';
import '../../../core/widgets/orbit_glyph.dart';
import '../../../core/widgets/orbit_sheet.dart';
import '../data/plan_repository.dart';
import '../providers/plan_providers.dart';
import 'plan_format.dart';

/// What the sheet did when it closed: a one-line message for the snackbar and
/// the action that undoes it. Null means "saved / cancelled, nothing to say".
class PlanSheetResult {
  const PlanSheetResult({
    required this.message,
    required this.undo,
    this.error,
  });

  /// e.g. "DBMS removed".
  final String message;

  /// Undo action for the snackbar (archive undo / re-insert).
  final Future<void> Function() undo;

  /// Set when [undo] could not be prepared (shown instead of silent failure).
  final String? error;
}

/// All four v1 kinds, in display order (owner decision 2).
const List<(String, PlanKind)> _kinds = [
  ('class', PlanKind.classSession),
  ('training', PlanKind.training),
  ('exam', PlanKind.exam),
  ('other', PlanKind.other),
];

/// Bottom sheet for adding or editing one plan entry — a weekly recurring
/// item or a one-off event. Times go through Flutter's own
/// `showTimePicker` / `showDatePicker`; the form never does date math.
class PlanItemSheet extends ConsumerStatefulWidget {
  const PlanItemSheet({required this.day, this.item, this.event, super.key});

  /// Selected day key — the default date for a new one-off entry.
  final String day;

  /// Existing weekly row (edit mode).
  final PlanItem? item;

  /// Existing one-off row (edit mode).
  final PlanEvent? event;

  static Future<PlanSheetResult?> show(
    BuildContext context, {
    required String day,
    PlanItem? item,
    PlanEvent? event,
  }) {
    return showOrbitSheet<PlanSheetResult>(
      context,
      // Fixed height (owner, 12 Dec): the Plan header and day strip stay
      // visible behind the sheet, and switching Weekly / One-off does not
      // change its size; the form scrolls inside.
      builder: (sheetContext) {
        final media = MediaQuery.of(sheetContext);
        final height = (media.size.height -
                media.viewPadding.top -
                OrbitSizes.planSheetTopGap)
            .clamp(0.0, media.size.height);
        return SizedBox(
          height: height,
          child: PlanItemSheet(day: day, item: item, event: event),
        );
      },
    );
  }

  @override
  ConsumerState<PlanItemSheet> createState() => _PlanItemSheetState();
}

class _PlanItemSheetState extends ConsumerState<PlanItemSheet> {
  final _name = TextEditingController();
  final _location = TextEditingController();

  late bool _weekly;
  String _kind = 'class';
  String _day = '';
  int _weekdayMask = 0;
  int _startMinute = 9 * 60;
  int _endMinute = 10 * 60;
  String? _validFrom;
  String? _validUntil;
  String? _error;

  bool get _isEdit => widget.item != null || widget.event != null;

  /// Days checked for an overlap warning on a weekly entry (two weeks).
  static const int _overlapWindowDays = 14;

  @override
  void initState() {
    super.initState();
    _day = widget.day;
    final item = widget.item;
    final event = widget.event;
    if (item != null) {
      _weekly = true;
      _name.text = item.name;
      _kind = item.kind;
      _weekdayMask = item.weekdayMask;
      _startMinute = item.startMinute;
      _endMinute = item.endMinute;
      _location.text = item.location ?? '';
      _validFrom = item.validFrom;
      _validUntil = item.validUntil;
    } else if (event != null) {
      _weekly = false;
      _name.text = event.name;
      _kind = event.kind;
      _day = event.day;
      _startMinute = event.startMinute;
      _endMinute = event.endMinute;
      _location.text = event.location ?? '';
    } else {
      // New entry: default to a weekly class on the viewed day's weekday.
      _weekly = true;
      _weekdayMask = 1 << (weekdayOf(widget.day) - 1);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _location.dispose();
    super.dispose();
  }

  // ---- form helpers ----

  void _toggleWeekday(int weekday) {
    final bit = 1 << (weekday - 1);
    setState(() {
      _weekdayMask = _weekdayMask & bit == 0
          ? _weekdayMask | bit
          : _weekdayMask & ~bit;
    });
  }

  Future<void> _pickTime({required bool start}) async {
    final current = start ? _startMinute : _endMinute;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: (current ~/ 60).clamp(0, 23),
        minute: current % 60,
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      final minutes = minutesOfDayOf(picked.hour, picked.minute);
      if (start) {
        _startMinute = minutes;
      } else {
        // 00:00 as an end time means midnight at the end of the day.
        _endMinute = minutes == 0 ? 1440 : minutes;
      }
    });
  }

  Future<void> _pickDay({required bool oneOff, required bool isUntil}) async {
    final initialKey = oneOff
        ? _day
        : (isUntil ? _validUntil : _validFrom) ?? _day;
    final initial = KathmanduDay.fromDayKey(initialKey) ?? DateTime(2026);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    final key = KathmanduDay.dayKey(picked);
    setState(() {
      if (oneOff) {
        _day = key;
      } else if (isUntil) {
        _validUntil = key;
      } else {
        _validFrom = key;
      }
    });
  }

  /// Weekly days the candidate block could conflict on, limited to the
  /// overlap window so the check stays cheap.
  List<String> _candidateDays(String today) {
    if (!_weekly) return [_day];
    final days = <String>[];
    for (var i = 0; i < _overlapWindowDays; i++) {
      final day = addDays(today, i);
      if (_weekdayMask & (1 << (weekdayOf(day) - 1)) != 0) days.add(day);
    }
    return days;
  }

  /// Engine-provided conflict check against the rows already stored, with
  /// the row being edited excluded. Overlaps are allowed (owner decision 4) —
  /// this only drives the warning line.
  bool _hasOverlap(String today) {
    final items = [
      for (final i in ref.watch(planItemsProvider).value ?? const <PlanItem>[])
        if (i.id != widget.item?.id) planItemInfoOf(i),
    ];
    final events = [
      for (final e
          in ref.watch(planEventsProvider).value ?? const <PlanEvent>[])
        if (e.id != widget.event?.id) planEventInfoOf(e),
    ];
    for (final day in _candidateDays(today)) {
      for (final other in occurrencesForDay(items, events, day)) {
        if (_startMinute < other.endMinute && other.startMinute < _endMinute) {
          return true;
        }
      }
    }
    return false;
  }

  String? _validate(String name) {
    if (name.isEmpty) return 'Give it a name (max 40 characters).';
    if (name.length > 40) return 'Name must be 40 characters or fewer.';
    if (_location.text.trim().length > 40) {
      return 'Location must be 40 characters or fewer.';
    }
    if (_endMinute <= _startMinute) return 'End time must be after start time.';
    if (_weekly && _weekdayMask == 0) return 'Pick at least one weekday.';
    final from = _validFrom;
    final until = _validUntil;
    if (from != null && until != null && until.compareTo(from) < 0) {
      return 'Semester end must not be before its start.';
    }
    return null;
  }

  // ---- save / delete ----

  Future<void> _save() async {
    final name = _name.text.trim();
    final error = _validate(name);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    final repo = ref.read(planRepositoryProvider);
    final location = _location.text.trim();
    final locationValue = location.isEmpty ? null : location;

    if (_weekly) {
      final item = widget.item;
      if (item != null) {
        await repo.updateItem(
          item.id,
          name: name,
          kind: _kind,
          weekdayMask: _weekdayMask,
          startMinute: _startMinute,
          endMinute: _endMinute,
          location: Value(locationValue),
          validFrom: Value(_validFrom),
          validUntil: Value(_validUntil),
        );
      } else {
        await repo.addItem(
          name: name,
          kind: _kind,
          weekdayMask: _weekdayMask,
          startMinute: _startMinute,
          endMinute: _endMinute,
          location: locationValue,
          validFrom: _validFrom,
          validUntil: _validUntil,
        );
      }
    } else {
      final event = widget.event;
      if (event != null) {
        await repo.updateEvent(
          event.id,
          name: name,
          kind: _kind,
          day: _day,
          startMinute: _startMinute,
          endMinute: _endMinute,
          location: Value(locationValue),
        );
      } else {
        await repo.addEvent(
          name: name,
          kind: _kind,
          day: _day,
          startMinute: _startMinute,
          endMinute: _endMinute,
          location: locationValue,
        );
      }
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final repo = ref.read(planRepositoryProvider);
    final item = widget.item;
    final event = widget.event;
    if (item != null) {
      await repo.archiveItem(item.id);
      if (!mounted) return;
      Navigator.of(context).pop(
        PlanSheetResult(
          message: '${item.name} removed',
          undo: () => repo.unarchiveItem(item.id),
        ),
      );
      return;
    }
    if (event != null) {
      await repo.deleteEvent(event.id);
      if (!mounted) return;
      // A one-off cannot be "un-deleted": undo re-inserts an identical row.
      Navigator.of(context).pop(
        PlanSheetResult(
          message: '${event.name} removed',
          undo: () => repo.addEvent(
            name: event.name,
            kind: event.kind,
            day: event.day,
            startMinute: event.startMinute,
            endMinute: event.endMinute,
            location: event.location,
            note: event.note,
          ),
        ),
      );
    }
  }

  // ---- build ----

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final today = ref.watch(planTodayProvider);
    final overlap = _hasOverlap(today);

    return Padding(
      padding: EdgeInsets.only(
        left: space.space5,
        right: space.space5,
        top: space.space4,
        bottom: MediaQuery.of(context).viewInsets.bottom + space.space5,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _isEdit ? 'Edit entry' : 'Add to plan',
                    style: text.sheetTitle.copyWith(color: colors.ink),
                  ),
                ),
                _closeButton(),
              ],
            ),
            SizedBox(height: space.space4),

            _typeTrack(),
            SizedBox(height: space.space4),

            _label('Title'),
            SizedBox(height: space.space2),
            _field(
              key: const Key('plan-name'),
              controller: _name,
              hint: 'e.g. DBMS class',
            ),
            SizedBox(height: space.space4),

            _label('Kind'),
            SizedBox(height: space.space2),
            Wrap(
              spacing: space.space2,
              runSpacing: space.space2,
              children: [
                for (final (value, kind) in _kinds) _kindChip(value, kind),
              ],
            ),
            SizedBox(height: space.space4),

            if (_weekly) ...[
              _label('Repeats on'),
              SizedBox(height: space.space2),
              _dayRow(),
            ] else
              _valueButton(
                key: const Key('plan-date'),
                caption: 'Date',
                value: planLongDate(_day, today),
                onTap: () => _pickDay(oneOff: true, isUntil: false),
              ),
            SizedBox(height: space.space4),

            // Times — always timed (decision 5).
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _label('Starts'),
                      SizedBox(height: space.space2),
                      _valueButton(
                        key: const Key('plan-start'),
                        value: formatMinutes(_startMinute),
                        onTap: () => _pickTime(start: true),
                      ),
                    ],
                  ),
                ),
                SizedBox(width: space.space2),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _label('Ends'),
                      SizedBox(height: space.space2),
                      _valueButton(
                        key: const Key('plan-end'),
                        value: formatMinutes(_endMinute),
                        onTap: () => _pickTime(start: false),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: space.space4),

            _label('Location (optional)'),
            SizedBox(height: space.space2),
            _field(
              key: const Key('plan-location'),
              controller: _location,
              hint: 'e.g. Room 204',
            ),

            if (_weekly) ...[
              SizedBox(height: space.space4),
              _label('Semester (optional)'),
              SizedBox(height: space.space2),
              Row(
                children: [
                  Expanded(
                    child: _valueButton(
                      key: const Key('plan-valid-from'),
                      caption: 'From',
                      value: _validFrom == null
                          ? 'Not set'
                          : planShortDate(_validFrom!, today),
                      onTap: () => _pickDay(oneOff: false, isUntil: false),
                      onClear: _validFrom == null
                          ? null
                          : () => setState(() => _validFrom = null),
                    ),
                  ),
                  SizedBox(width: space.space2),
                  Expanded(
                    child: _valueButton(
                      key: const Key('plan-valid-until'),
                      caption: 'Until',
                      value: _validUntil == null
                          ? 'Not set'
                          : planShortDate(_validUntil!, today),
                      onTap: () => _pickDay(oneOff: false, isUntil: true),
                      onClear: _validUntil == null
                          ? null
                          : () => setState(() => _validUntil = null),
                    ),
                  ),
                ],
              ),
            ],

            if (overlap) ...[
              SizedBox(height: space.space3),
              Row(
                key: const Key('plan-overlap-warning'),
                children: [
                  Icon(
                    LucideIcons.alertTriangle,
                    size: OrbitSizes.iconSmall,
                    color: colors.alert,
                  ),
                  SizedBox(width: space.space1),
                  Expanded(
                    child: Text(
                      'Overlaps another entry. You can still save.',
                      style: text.caption.copyWith(color: colors.alert),
                    ),
                  ),
                ],
              ),
            ],
            if (_error != null) ...[
              SizedBox(height: space.space2),
              Text(
                _error!,
                key: const Key('plan-error'),
                style: text.caption.copyWith(color: colors.alert),
              ),
            ],

            // Footer: divider, full-width CTA, then Delete for edits.
            SizedBox(height: space.space4),
            Divider(
              height: OrbitSizes.hairline,
              thickness: OrbitSizes.hairline,
              color: colors.line,
            ),
            SizedBox(height: space.space4),
            _saveButton(),
            if (_isEdit)
              Center(
                child: TextButton(
                  key: const Key('plan-delete'),
                  onPressed: () {
                    _delete();
                  },
                  child: Text(
                    'Delete',
                    style: text.body.copyWith(color: colors.alert),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ---- pieces ----

  Widget _label(String label) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    return Text(
      label,
      style: text.caption.copyWith(
        color: colors.text2,
        fontWeight: FontWeight.w700,
      ),
    );
  }

  Widget _closeButton() {
    final colors = context.orbitColors;
    final radius = context.orbitRadius;
    return Semantics(
      label: 'Close',
      button: true,
      child: Material(
        color: colors.surface2,
        shape: orbitShape(radius.segTrack),
        child: InkWell(
          customBorder: orbitShape(radius.segTrack),
          onTap: () => Navigator.of(context).pop(),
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

  /// Weekly / One-off segmented track. Locked while editing: a stored row
  /// already is one or the other.
  Widget _typeTrack() {
    final colors = context.orbitColors;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    return Container(
      padding: EdgeInsets.all(space.space1),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(radius.segTrack),
      ),
      child: Row(
        children: [
          Expanded(
            child: _segment(
              key: const Key('plan-mode-weekly'),
              label: 'Weekly',
              selected: _weekly,
              onTap: _isEdit ? null : () => setState(() => _weekly = true),
            ),
          ),
          SizedBox(width: space.space1),
          Expanded(
            child: _segment(
              key: const Key('plan-mode-oneoff'),
              label: 'One-off',
              selected: !_weekly,
              onTap: _isEdit ? null : () => setState(() => _weekly = false),
            ),
          ),
        ],
      ),
    );
  }

  Widget _segment({
    required Key key,
    required String label,
    required bool selected,
    required VoidCallback? onTap,
  }) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final radius = context.orbitRadius;
    return Material(
      key: key,
      color: selected ? colors.ink : Colors.transparent,
      borderRadius: BorderRadius.circular(radius.segment),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius.segment),
        child: SizedBox(
          height: OrbitSizes.controlHeight,
          child: Center(
            child: Text(
              label,
              style: text.label.copyWith(
                color: selected ? colors.onBlock : colors.muted,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _kindChip(String value, PlanKind kind) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final radius = context.orbitRadius;
    final selected = _kind == value;
    final emoji = ref.watch(planKindEmojiForProvider(value));
    return ChoiceChip(
      key: Key('plan-kind-$value'),
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (emoji != null) ...[
            OrbitGlyph(icon: emoji, fallback: LucideIcons.square, size: 12),
            SizedBox(width: context.orbitSpace.space1),
          ],
          Text(
            planKindLabel(kind),
            style: text.label.copyWith(
              color: selected ? colors.onBlock : colors.muted,
            ),
          ),
        ],
      ),
      selected: selected,
      showCheckmark: false,
      selectedColor: colors.ink,
      backgroundColor: Colors.transparent,
      shape: orbitShape(
        radius.chip,
        side: BorderSide(color: selected ? colors.ink : colors.hairline),
      ),
      onSelected: (_) => setState(() => _kind = value),
    );
  }

  /// Seven day cells, M T W T F S S. Each cell announces its full name.
  Widget _dayRow() {
    final space = context.orbitSpace;
    return Row(
      children: [
        for (var weekday = 1; weekday <= 7; weekday++) ...[
          if (weekday > 1) SizedBox(width: space.space1),
          Expanded(child: _dayCell(weekday)),
        ],
      ],
    );
  }

  Widget _dayCell(int weekday) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final radius = context.orbitRadius;
    final on = _weekdayMask & (1 << (weekday - 1)) != 0;
    return Semantics(
      button: true,
      selected: on,
      label: _dayNames[weekday - 1],
      excludeSemantics: true,
      child: Material(
        key: Key('plan-weekday-$weekday'),
        color: on ? colors.ink : colors.surface,
        shape: orbitShape(
          radius.segTrack,
          side: BorderSide(
            color: on ? colors.ink : colors.hairline,
            width: OrbitSizes.fieldBorder,
          ),
        ),
        child: InkWell(
          customBorder: orbitShape(radius.segTrack),
          onTap: () => _toggleWeekday(weekday),
          child: SizedBox(
            height: OrbitSizes.controlHeight,
            child: Center(
              child: Text(
                _dayLetters[weekday - 1],
                style: text.label.copyWith(
                  fontWeight: FontWeight.w800,
                  color: on ? colors.onBlock : colors.muted,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Bordered 48dp row button. [caption] sits on the left, [value] on the
  /// right; [onClear] swaps the chevron for a clear X.
  Widget _valueButton({
    required Key key,
    required String value,
    required VoidCallback onTap,
    String? caption,
    VoidCallback? onClear,
  }) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    return Material(
      key: key,
      color: colors.surface,
      shape: orbitShape(
        radius.card,
        side: BorderSide(color: colors.hairline, width: OrbitSizes.fieldBorder),
      ),
      child: InkWell(
        customBorder: orbitShape(radius.card),
        onTap: onTap,
        child: SizedBox(
          height: OrbitSizes.controlHeight,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: space.space3),
            child: Row(
              children: [
                if (caption != null) ...[
                  Text(
                    caption,
                    style: text.body.copyWith(
                      color: colors.text2,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  SizedBox(width: space.space2),
                ],
                Expanded(
                  child: Text(
                    value,
                    style: text.body.copyWith(
                      color: colors.ink,
                      fontWeight: FontWeight.w600,
                    ),
                    textAlign: caption == null
                        ? TextAlign.start
                        : TextAlign.end,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (onClear != null)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onClear,
                    child: SizedBox(
                      width: OrbitSizes.controlHeight,
                      height: OrbitSizes.controlHeight,
                      child: Center(
                        child: Icon(
                          LucideIcons.x,
                          size: OrbitSizes.iconSmall,
                          color: colors.text2,
                        ),
                      ),
                    ),
                  )
                else
                  Icon(
                    LucideIcons.chevronDown,
                    size: OrbitSizes.iconSmall,
                    color: colors.text2,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _field({
    Key? key,
    required TextEditingController controller,
    required String hint,
  }) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(radius.card),
      borderSide: BorderSide(
        color: colors.hairline,
        width: OrbitSizes.fieldBorder,
      ),
    );
    return TextField(
      key: key,
      controller: controller,
      maxLength: 40,
      style: text.body.copyWith(color: colors.ink, fontWeight: FontWeight.w600),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: text.body.copyWith(color: colors.muted),
        counterText: '',
        filled: true,
        fillColor: colors.surface,
        contentPadding: EdgeInsets.symmetric(
          horizontal: space.space3,
          vertical: space.space3 + space.space1,
        ),
        border: border,
        enabledBorder: border,
        focusedBorder: border.copyWith(
          borderSide: BorderSide(
            color: colors.ink,
            width: OrbitSizes.fieldBorder,
          ),
        ),
      ),
    );
  }

  /// White full-width CTA (accent fill, onAccent text).
  Widget _saveButton() {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final radius = context.orbitRadius;
    return SizedBox(
      width: double.infinity,
      child: Material(
        key: const Key('plan-save'),
        color: colors.accent,
        shape: orbitShape(radius.hero),
        child: InkWell(
          customBorder: orbitShape(radius.hero),
          onTap: _save,
          child: SizedBox(
            height: OrbitSizes.controlTall,
            child: Center(
              child: Text(
                'Save',
                style: text.rowTitle.copyWith(
                  color: colors.onAccent,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

const List<String> _dayLetters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

const List<String> _dayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];
