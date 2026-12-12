/// The `[[card:<id>]]` tags a Coach reply may use to ask Orbit for a card.
///
/// The model never draws a card — it names one, and the app renders that id
/// from the phone's own database (docs/phase6/COACH_CARDS.md). Everything
/// this parser rejects is dropped silently: a stray bracket never reaches
/// the screen and an unknown id never becomes an error the user has to read.
library;

import 'coach_card_registry.dart';

/// Every card a reply may request. [tag] is the exact id inside the tag.
enum CoachCardId {
  /// Completion for the chat's period + best/weakest habit.
  habitsWeek('habits_week'),

  /// kcal average, days on target, weight change.
  fuelToday('fuel_today'),

  /// 30-day weigh-in chart with its moving average.
  weightTrend('weight_trend'),

  /// This month's income / expense / net plus daily spend.
  walletMonth('wallet_month'),

  /// Overall and per-category budget usage.
  budgetStatus('budget_status'),

  /// The next block still to start today.
  planToday('plan_today'),

  /// The soonest exam in the next 30 days.
  nextExam('next_exam'),

  /// What-if projection for one habit at N days a week.
  habitWhatif('habit_whatif'),

  /// Month-end spend projection from the current pace vs budget.
  budgetProjection('budget_projection'),

  /// Focus minutes for the last days=7|30 vs the previous period.
  focusVsGoal('focus_vs_goal');

  const CoachCardId(this.tag);

  /// The exact string that goes inside `[[card:…]]`.
  final String tag;

  /// The id for [tag], or null when it is not one of ours.
  static CoachCardId? fromTag(String tag) {
    for (final id in values) {
      if (id.tag == tag) return id;
    }
    return null;
  }
}

/// At most two cards per reply — a third tag is dropped.
const int coachReplyMaxCards = 2;

/// One piece of a parsed reply: prose or a card request.
sealed class CoachReplyPart {
  const CoachReplyPart();
}

/// Ordinary reply text, markdown-lite still to be applied by the renderer.
final class CoachTextPart extends CoachReplyPart {
  const CoachTextPart(this.text);

  final String text;

  @override
  String toString() => 'text(${text.replaceAll('\n', r'\n')})';

  @override
  bool operator ==(Object other) =>
      other is CoachTextPart && other.text == text;

  @override
  int get hashCode => text.hashCode;
}

/// A card the reply asked for: the id plus its validated parameters
/// (`[[card:<id> key=value …]]`, docs/redesign/REDESIGN-SPEC.md section 5).
/// Parameterless cards carry an empty [params] map.
final class CoachCardRequest {
  const CoachCardRequest(this.id, [this.params = const <String, Object>{}]);

  final CoachCardId id;

  /// Typed values from [validateCoachCardParams] — ints, strings; defaults
  /// already applied. The model never supplies data points, only these
  /// validated knobs.
  final Map<String, Object> params;

  @override
  String toString() => 'card(${id.tag}$params)';

  @override
  bool operator ==(Object other) =>
      other is CoachCardRequest &&
      other.id == id &&
      _mapEquals(other.params, params);

  @override
  int get hashCode => Object.hash(id, Object.hashAllUnordered(
    params.entries.map((e) => Object.hash(e.key, e.value)),
  ));
}

bool _mapEquals(Map<String, Object> a, Map<String, Object> b) {
  if (a.length != b.length) return false;
  for (final entry in a.entries) {
    if (b[entry.key] != entry.value) return false;
  }
  return true;
}

/// A card the reply asked for.
final class CoachCardPart extends CoachReplyPart {
  const CoachCardPart(this.card);

  final CoachCardRequest card;

  @override
  String toString() => 'card(${card.id.tag})';

  @override
  bool operator ==(Object other) =>
      other is CoachCardPart && other.card == card;

  @override
  int get hashCode => card.hashCode;
}

/// A whole line that is nothing but a tag: `[[card:<id> key=value …]]`.
/// Group 2 is the raw argument text, validated by the card registry.
final _wholeLineTag = RegExp(r'^\[\[card:([a-z_]+)([^\]]*)\]\]$');

/// A complete tag anywhere in a line (removed from prose).
final _inlineTag = RegExp(r'\[\[\s*card\s*:[^\]]*\]\]');

/// A broken tag — a double bracket that never closed.
final _brokenTag = RegExp(r'\[\[[^\]]*\]?');

/// Any other double-bracket noise the model invents.
final _otherBracketTag = RegExp(r'\[\[[^\]]*\]\]');

/// Single-bracket form (`[card:x]`) — malformed, stripped all the same.
final _singleBracketTag = RegExp(r'\[\s*card\s*:[^\]]*\]?');

/// Splits [reply] into text parts and card parts.
///
/// Per docs/phase6/COACH_CARDS.md: a tag only counts when it owns its line,
/// the id must be known, at most [coachReplyMaxCards] cards survive, and no
/// tag text ever reaches the caller as prose.
List<CoachReplyPart> parseCoachReply(String reply) {
  final parts = <CoachReplyPart>[];
  final text = StringBuffer();
  var cards = 0;

  void flushText() {
    final body = text.toString().trim();
    text.clear();
    if (body.isNotEmpty) parts.add(CoachTextPart(body));
  }

  for (final rawLine in reply.replaceAll('\r\n', '\n').split('\n')) {
    final line = rawLine.trim();

    final whole = _wholeLineTag.firstMatch(line);
    if (whole != null) {
      final id = CoachCardId.fromTag(whole.group(1)!);
      final params = id == null
          ? null
          : validateCoachCardParams(id, whole.group(2)!);
      if (id != null && params != null && cards < coachReplyMaxCards) {
        flushText();
        parts.add(CoachCardPart(CoachCardRequest(id, params)));
        cards++;
      }
      // Unknown id, bad params, over the cap, or malformed: line vanishes.
      continue;
    }

    final cleaned = _stripTags(line);
    if (cleaned.isEmpty) continue;
    if (text.isNotEmpty) text.write('\n');
    text.write(cleaned);
  }
  flushText();

  return parts;
}

/// Removes every tag-shaped fragment from one line of prose.
String _stripTags(String line) {
  var out = line.replaceAll(_inlineTag, '');
  out = out.replaceAll(_otherBracketTag, '');
  out = out.replaceAll(_brokenTag, '');
  out = out.replaceAll(_singleBracketTag, '');
  return out.trim();
}
