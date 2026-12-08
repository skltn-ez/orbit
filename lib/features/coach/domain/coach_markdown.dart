/// A deliberately tiny markdown reader for coach replies.
///
/// The system prompt asks for plain text, but models still emit `**bold**`
/// and `- ` bullet lines now and then. Instead of a markdown package we
/// understand exactly two things — `**bold**` runs and `- `/`* ` bullets —
/// and strip every other stray `*` or `#`, so a reply never shows raw
/// markers.
library;

/// One run of reply text: [text] is drawn bold when [bold].
class CoachSpan {
  const CoachSpan(this.text, {this.bold = false});

  final String text;
  final bool bold;

  @override
  String toString() => bold ? 'bold($text)' : 'text($text)';

  @override
  bool operator ==(Object other) =>
      other is CoachSpan && other.text == text && other.bold == bold;

  @override
  int get hashCode => Object.hash(text, bold);
}

/// One rendered block: a bullet row ([bullet] true) or a plain line.
class CoachBlock {
  const CoachBlock({required this.spans, this.bullet = false});

  final List<CoachSpan> spans;
  final bool bullet;

  /// The block's visible text, markers already gone.
  String get text => spans.map((span) => span.text).join();

  @override
  String toString() => '${bullet ? '- ' : ''}$spans';

  @override
  bool operator ==(Object other) =>
      other is CoachBlock &&
      other.bullet == bullet &&
      other.spans.length == spans.length &&
      _spansEqual(other.spans, spans);

  @override
  int get hashCode => Object.hash(bullet, Object.hashAll(spans));
}

bool _spansEqual(List<CoachSpan> a, List<CoachSpan> b) {
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Matches one `**bold**` run. A lone `*` never matches, so unbalanced
/// markers fall through to the stripper below.
final _boldPattern = RegExp(r'\*\*(.+?)\*\*');

/// Whitespace runs inside a line collapse to a single space, so stripping
/// markers never leaves double gaps.
final _spaceRun = RegExp(r'[ \t]+');

/// Splits [source] into blocks: one per non-empty line, `- `/`* ` lines
/// flagged as bullets, with `**bold**` kept and every other `*`/`#` hidden.
List<CoachBlock> parseCoachMarkdown(String source) {
  final blocks = <CoachBlock>[];
  for (final rawLine in source.replaceAll('\r\n', '\n').split('\n')) {
    var line = rawLine.trim();
    if (line.isEmpty) continue;

    var bullet = false;
    if (line.startsWith('- ') || line.startsWith('* ')) {
      bullet = true;
      line = line.substring(2).trim();
    } else if (line == '-' || line == '*') {
      // A bullet with nothing after it — nothing to draw.
      continue;
    }
    // Heading markers ("# ", "### ") lose their hashes entirely.
    var start = 0;
    while (start < line.length && line[start] == '#') {
      start++;
    }
    if (start > 0) line = line.substring(start).trim();

    final spans = _parseSpans(line);
    if (spans.isEmpty) continue;
    blocks.add(CoachBlock(spans: spans, bullet: bullet));
  }
  return blocks;
}

List<CoachSpan> _parseSpans(String line) {
  final spans = <CoachSpan>[];

  void add(String raw, {required bool bold}) {
    final text = _stripMarkers(raw);
    if (text.isEmpty) return;
    // Same bold-ness as the previous run? Extend it — a stripped marker
    // must never split a sentence in two.
    if (spans.isNotEmpty && spans.last.bold == bold) {
      spans[spans.length - 1] = CoachSpan(spans.last.text + text, bold: bold);
      return;
    }
    spans.add(CoachSpan(text, bold: bold));
  }

  var index = 0;
  for (final match in _boldPattern.allMatches(line)) {
    add(line.substring(index, match.start), bold: false);
    add(match.group(1) ?? '', bold: true);
    index = match.end;
  }
  add(line.substring(index), bold: false);

  // The line around the bold runs is already trimmed; keep inner spaces so
  // "a **b** c" still reads "a b c".
  if (spans.isEmpty) return spans;
  spans[0] = CoachSpan(spans.first.text.trimLeft(), bold: spans.first.bold);
  final last = spans.length - 1;
  spans[last] = CoachSpan(spans.last.text.trimRight(), bold: spans.last.bold);
  spans.removeWhere((span) => span.text.isEmpty);
  return spans;
}

/// Removes every `*` and `#` left over and collapses space runs.
String _stripMarkers(String text) =>
    text.replaceAll('*', '').replaceAll('#', '').replaceAll(_spaceRun, ' ');
