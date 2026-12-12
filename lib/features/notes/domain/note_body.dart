/// Pure helpers for the note body checklist format
/// (docs/redesign notes editor): checklist lines are stored inside the
/// plain `body` text as `- [ ] text` / `- [x] text`, so no schema change
/// was needed. Round-tripping through [parseNoteBody] +
/// [serializeNoteBody] is lossless for plain text and list lines.
library;

/// One parsed body line. [checked] is null for a plain text line and
/// non-null (true = done, false = open) for a checklist line.
class NoteLine {
  const NoteLine({required this.text, this.checked});

  /// The line text without the `- [ ]` / `- [x]` marker.
  final String text;

  /// null = plain line; true = `- [x]`; false = `- [ ]`.
  final bool? checked;

  bool get isItem => checked != null;
}

final RegExp _itemPattern = RegExp(r'^- \[( |x|X)\](?: (.*))?$');

/// Parses [body] into lines. Only lines starting exactly with `- [ ] `,
/// `- [x] ` or `- [X] ` (or the bare marker at end of line) become items;
/// everything else stays plain text.
List<NoteLine> parseNoteBody(String body) {
  if (body.isEmpty) return const [];
  return [
    for (final raw in body.split('\n')) _parseLine(raw),
  ];
}

NoteLine _parseLine(String raw) {
  final match = _itemPattern.firstMatch(raw);
  if (match == null) return NoteLine(text: raw);
  return NoteLine(
    text: match.group(2) ?? '',
    checked: match.group(1) != ' ',
  );
}

/// Serializes one line back to body text.
String serializeNoteLine(NoteLine line) {
  final checked = line.checked;
  if (checked == null) return line.text;
  final marker = '- [${checked ? 'x' : ' '}]';
  return line.text.isEmpty ? marker : '$marker ${line.text}';
}

/// Serializes parsed lines back to body text (inverse of
/// [parseNoteBody]).
String serializeNoteBody(List<NoteLine> lines) {
  return lines.map(serializeNoteLine).join('\n');
}

/// Checklist progress for the list cards: `done` of `total` items, or
/// null when the body has no checklist lines.
({int done, int total})? noteChecklistStats(String body) {
  var total = 0;
  var done = 0;
  for (final line in parseNoteBody(body)) {
    final checked = line.checked;
    if (checked == null) continue;
    total++;
    if (checked) done++;
  }
  return total == 0 ? null : (done: done, total: total);
}

/// Body text for the list-card preview: checklist markers stripped so a
/// `- [ ] Buy milk` line reads as plain `Buy milk`.
String notePreviewText(String body) {
  return parseNoteBody(body).map((line) => line.text).join('\n');
}
