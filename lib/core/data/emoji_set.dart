/// Bundled emoji for the icon pickers (habits, wallet categories, plan kinds).
///
/// Grouped roughly by area so a quick scan finds the right glyph: activity,
/// food, money, study, health, home, travel, symbols. Every entry is a single
/// emoji grapheme (`isEmojiGlyph`), so it can be stored verbatim in the same
/// nullable TEXT columns that hold Lucide icon names.
library;

/// One picker group: a short caption and its emoji.
class EmojiGroup {
  const EmojiGroup({required this.label, required this.emojis});

  final String label;
  final List<String> emojis;
}

const List<EmojiGroup> emojiGroups = [
  EmojiGroup(
    label: 'Activity',
    emojis: [
      '🏃',
      '🚶',
      '🚴',
      '🏋️',
      '🤸',
      '🧘',
      '⚽',
      '🏀',
      '🏸',
      '🎾',
      '🏊',
      '🥊',
      '🎯',
      '🎸',
      '🎨',
      '🎮',
    ],
  ),
  EmojiGroup(
    label: 'Food',
    emojis: [
      '🍎',
      '🍌',
      '🥗',
      '🍚',
      '🍞',
      '🥛',
      '☕',
      '🍵',
      '🍕',
      '🍔',
      '🍫',
      '🍪',
      '🥕',
      '🍳',
      '🍜',
      '🍇',
    ],
  ),
  EmojiGroup(
    label: 'Money',
    emojis: [
      '💰',
      '💵',
      '💸',
      '💳',
      '🏦',
      '🪙',
      '🧾',
      '🛒',
      '🛍️',
      '🎁',
      '📈',
      '💼',
    ],
  ),
  EmojiGroup(
    label: 'Study',
    emojis: [
      '📚',
      '📖',
      '✏️',
      '📝',
      '🎓',
      '💻',
      '🧪',
      '🔬',
      '📐',
      '🧮',
      '🗓️',
      '💡',
    ],
  ),
  EmojiGroup(
    label: 'Health',
    emojis: [
      '❤️',
      '💪',
      '🧠',
      '🫀',
      '💊',
      '🩺',
      '🦷',
      '😴',
      '💧',
      '🌙',
      '☀️',
      '🧘‍♀️',
    ],
  ),
  EmojiGroup(
    label: 'Home',
    emojis: [
      '🏠',
      '🛏️',
      '🧹',
      '🧺',
      '🍳',
      '🪴',
      '🐶',
      '🐱',
      '👶',
      '🔧',
      '✂️',
      '🔑',
    ],
  ),
  EmojiGroup(
    label: 'Travel',
    emojis: [
      '🚗',
      '🚌',
      '🚆',
      '✈️',
      '🚲',
      '⛽',
      '🗺️',
      '🏖️',
      '⛰️',
      '🧳',
      '🏨',
      '🚕',
    ],
  ),
  EmojiGroup(
    label: 'Symbols',
    emojis: [
      '⭐',
      '✨',
      '🔥',
      '✅',
      '❌',
      '❓',
      '❗',
      '⚡',
      '🌈',
      '🎵',
      '☮️',
      '💯',
      '🕐',
      '📌',
      '🙂',
      '😊',
    ],
  ),
];

/// All bundled emoji, flattened (for validation and tests).
List<String> get allEmoji => [
  for (final group in emojiGroups) ...group.emojis,
];
