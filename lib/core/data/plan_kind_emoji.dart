import '../../features/plan/engine/plan_engine.dart' show PlanKind;

/// `app_settings` keys for one optional emoji per Plan kind. Plan kinds are a
/// fixed enum with no icon column, so the emoji lives beside them as plain
/// key/value rows (no schema change, included in backups like other
/// `app_settings`).
const List<String> planKindKeys = ['class', 'training', 'exam', 'other'];

/// `plan.kindEmoji.<class|training|exam|other>`.
String planKindEmojiKey(String kind) => 'plan.kindEmoji.$kind';

/// The stored kind string ('class' | 'training' | 'exam' | 'other') for a
/// [PlanKind] — the inverse of `planKindFromString`.
String planKindKeyOf(PlanKind kind) => switch (kind) {
  PlanKind.classSession => 'class',
  PlanKind.training => 'training',
  PlanKind.exam => 'exam',
  PlanKind.other => 'other',
};

/// Emoji per stored kind string, read from an `app_settings` snapshot.
/// Missing or empty values stay absent (the UI falls back to the dot).
Map<String, String> planKindEmojiFrom(Map<String, String> settings) {
  final emoji = <String, String>{};
  for (final kind in planKindKeys) {
    final value = settings[planKindEmojiKey(kind)];
    if (value != null && value.isNotEmpty) emoji[kind] = value;
  }
  return emoji;
}
