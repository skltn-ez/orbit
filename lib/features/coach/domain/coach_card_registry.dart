/// The card registry: which `[[card:<id> …]]` parameters each card accepts,
/// their types and ranges, and the defaults applied when the model omits
/// them (docs/redesign/REDESIGN-SPEC.md section 5 — "Cards with parameters").
///
/// Validation is pure and syntactic: unknown keys, malformed pairs,
/// out-of-range numbers and bad choices drop the whole card — never a
/// partial render, never a crash. The one check that needs the database
/// (a `habit_whatif` name must match a live habit) happens in the card
/// widget, which owns the providers.
library;

import 'coach_card_tags.dart';

/// The kind of value a card parameter takes.
enum CoachParamType { integer, choice, text }

/// One allowed `key=value` parameter of a card.
class CoachParamSpec {
  const CoachParamSpec({
    required this.key,
    required this.type,
    this.min,
    this.max,
    this.values,
    this.choices,
    this.fallback,
    this.required = false,
  });

  /// The `key` inside `[[card:id key=value …]]`.
  final String key;
  final CoachParamType type;

  /// Inclusive bounds for [CoachParamType.integer] (ignored otherwise).
  final int? min;
  final int? max;

  /// When set, an integer param must equal one of these (e.g. 30|90).
  final List<int>? values;

  /// Allowed strings for [CoachParamType.choice].
  final List<String>? choices;

  /// Value used when the tag omits the key. Null means the key is required
  /// ([required] must be true then).
  final Object? fallback;
  final bool required;
}

/// Everything the app knows about one card id: its parameters and the
/// one-line description the system prompt shows the model.
class CoachCardRegistryEntry {
  const CoachCardRegistryEntry({
    required this.id,
    required this.params,
    required this.prompt,
  });

  final CoachCardId id;
  final List<CoachParamSpec> params;

  /// When to use the card — goes into the system prompt verbatim.
  final String prompt;
}

/// Every card the model may request, parameterless ones included (an
/// empty [CoachCardRegistryEntry.params] means the tag takes no arguments).
final List<CoachCardRegistryEntry> coachCardRegistry = [
  const CoachCardRegistryEntry(
    id: CoachCardId.habitsWeek,
    params: [],
    prompt: 'habit completion, best and weakest habit for the period.',
  ),
  const CoachCardRegistryEntry(
    id: CoachCardId.fuelToday,
    params: [],
    prompt: 'kcal average, days on target, weight change.',
  ),
  const CoachCardRegistryEntry(
    id: CoachCardId.weightTrend,
    params: [
      CoachParamSpec(
        key: 'days',
        type: CoachParamType.integer,
        values: [30, 90],
        fallback: 30,
      ),
    ],
    prompt: 'weigh-in chart; days=30 (default) or days=90.',
  ),
  const CoachCardRegistryEntry(
    id: CoachCardId.walletMonth,
    params: [],
    prompt: "this month's income, spending and net.",
  ),
  const CoachCardRegistryEntry(
    id: CoachCardId.budgetStatus,
    params: [],
    prompt: "how the month's budgets are being used.",
  ),
  const CoachCardRegistryEntry(
    id: CoachCardId.planToday,
    params: [],
    prompt: 'the next block still to start today.',
  ),
  const CoachCardRegistryEntry(
    id: CoachCardId.nextExam,
    params: [],
    prompt: 'the soonest exam in the next 30 days.',
  ),
  const CoachCardRegistryEntry(
    id: CoachCardId.habitWhatif,
    params: [
      CoachParamSpec(
        key: 'habit',
        type: CoachParamType.text,
        required: true,
      ),
      CoachParamSpec(
        key: 'days',
        type: CoachParamType.integer,
        min: 2,
        max: 7,
        fallback: 3,
      ),
      CoachParamSpec(
        key: 'weeks',
        type: CoachParamType.integer,
        min: 4,
        max: 12,
        fallback: 8,
      ),
      CoachParamSpec(
        key: 'schedule',
        type: CoachParamType.choice,
        choices: ['keep', 'change'],
        fallback: 'change',
      ),
    ],
    prompt:
        'a what-if projection for one habit: habit=<exact habit name>, '
        'days=<2-7> days a week (default 3), weeks=<4-12> (default 8), '
        'schedule=<keep|change> (default change = fewer scheduled days).',
  ),
  const CoachCardRegistryEntry(
    id: CoachCardId.budgetProjection,
    params: [],
    prompt:
        'month-end spend projection from the current pace vs the monthly '
        'budget.',
  ),
  const CoachCardRegistryEntry(
    id: CoachCardId.focusVsGoal,
    params: [
      CoachParamSpec(
        key: 'days',
        type: CoachParamType.integer,
        values: [7, 30],
        fallback: 30,
      ),
    ],
    prompt:
        'focus minutes vs the previous period, split per habit; '
        'days=7 or days=30 (default 30).',
  ),
];

/// The registry entry for [id], or null when the id is not registered.
CoachCardRegistryEntry? coachCardEntry(CoachCardId id) {
  for (final entry in coachCardRegistry) {
    if (entry.id == id) return entry;
  }
  return null;
}

/// `key=value` token inside a card tag: a bare key followed by `=`.
final RegExp _paramKey = RegExp(r'([A-Za-z_][A-Za-z0-9_]*)=');

/// Longest accepted text parameter — a habit name, nothing more.
const int _maxTextParamLength = 60;

/// Validates the raw argument text of `[[card:<id> <args>]]` for [id].
///
/// Returns the typed parameter map (defaults applied) or null when anything
/// is off: an unknown key, a duplicated key, a missing required key,
/// malformed text, an out-of-range integer or a choice outside its list.
/// Callers drop the card on null — a bad tag never becomes a partial card.
Map<String, Object>? validateCoachCardParams(CoachCardId id, String args) {
  final entry = coachCardEntry(id);
  if (entry == null) return null;
  final specs = {for (final spec in entry.params) spec.key: spec};

  final matches = _paramKey.allMatches(args).toList();
  if (matches.isEmpty) {
    // No parameters at all: fine for parameterless cards, fatal otherwise.
    return args.trim().isEmpty &&
            entry.params.every((spec) => !spec.required)
        ? _defaults(entry)
        : null;
  }

  // Everything before the first key must be whitespace (the gap after the id).
  if (args.substring(0, matches.first.start).trim().isNotEmpty) return null;

  final params = <String, Object>{};
  for (var i = 0; i < matches.length; i++) {
    final match = matches[i];
    final key = match.group(1)!;
    final spec = specs[key];
    if (spec == null || params.containsKey(key)) return null;
    final end = i + 1 < matches.length ? matches[i + 1].start : args.length;
    final raw = args.substring(match.end, end).trim();
    final value = _parseParamValue(spec, raw);
    if (value == _invalidParam) return null;
    params[key] = value;
  }

  // Required keys must have been supplied; the rest take their fallback.
  for (final spec in entry.params) {
    if (spec.required && !params.containsKey(spec.key)) return null;
    if (!params.containsKey(spec.key) && spec.fallback != null) {
      params[spec.key] = spec.fallback!;
    }
  }
  return params;
}

const Object _invalidParam = Object();

Object _parseParamValue(CoachParamSpec spec, String raw) {
  switch (spec.type) {
    case CoachParamType.integer:
      if (!RegExp(r'^-?\d+$').hasMatch(raw)) return _invalidParam;
      final value = int.parse(raw);
      final values = spec.values;
      if (values != null) {
        return values.contains(value) ? value : _invalidParam;
      }
      if (spec.min != null && value < spec.min!) return _invalidParam;
      if (spec.max != null && value > spec.max!) return _invalidParam;
      return value;
    case CoachParamType.choice:
      return spec.choices != null && spec.choices!.contains(raw)
          ? raw
          : _invalidParam;
    case CoachParamType.text:
      if (raw.isEmpty ||
          raw.length > _maxTextParamLength ||
          raw.contains('[') ||
          raw.contains(']') ||
          raw.contains('{') ||
          raw.contains('}')) {
        return _invalidParam;
      }
      return raw;
  }
}

Map<String, Object> _defaults(CoachCardRegistryEntry entry) => {
  for (final spec in entry.params)
    if (!spec.required && spec.fallback != null) spec.key: spec.fallback!,
};

/// `[[card:weight_trend days=90]]`-style syntax line for the system prompt.
String coachCardTagSyntax(CoachCardRegistryEntry entry) {
  if (entry.params.isEmpty) return '[[card:${entry.id.tag}]]';
  final args = [
    for (final spec in entry.params)
      '${spec.key}=${_paramHint(spec)}',
  ];
  return '[[card:${entry.id.tag} ${args.join(' ')}]]';
}

String _paramHint(CoachParamSpec spec) {
  switch (spec.type) {
    case CoachParamType.integer:
      final values = spec.values;
      if (values != null) return values.join('|');
      if (spec.min != null && spec.max != null) {
        return '${spec.min}-${spec.max}';
      }
      return 'N';
    case CoachParamType.choice:
      return spec.choices!.join('|');
    case CoachParamType.text:
      return 'name';
  }
}
