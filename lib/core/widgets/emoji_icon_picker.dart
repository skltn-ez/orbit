import 'package:flutter/material.dart';

import '../data/emoji_set.dart';
import '../theme/orbit_theme.dart';
import 'orbit_glyph.dart';

/// Icon picker with two tabs: **Icons** (the caller's Lucide grid, drawn by
/// [iconBuilder]) and **Emoji** (the bundled [emojiGroups] plus a one-line
/// "Type an emoji" field that only accepts a single emoji grapheme).
///
/// The caller owns the stored string: [selected] is a Lucide name or an
/// emoji, and [onSelected] receives whichever the user taps (or null when
/// [allowNone] and the "None" chip is used).
class EmojiIconPicker extends StatefulWidget {
  const EmojiIconPicker({
    required this.selected,
    required this.onSelected,
    required this.iconBuilder,
    this.allowNone = false,
    this.onNone,
    this.emojiColumns = 6,
    this.iconColumns = 6,
    super.key,
  });

  /// Current stored value (Lucide name or emoji).
  final String? selected;

  /// Fired with a Lucide name or an emoji.
  final ValueChanged<String> onSelected;

  /// Tapped "None" (only rendered when [allowNone]).
  final VoidCallback? onNone;

  /// Builds one Lucide tile for the Icons tab.
  final Widget Function(BuildContext context, String name) iconBuilder;

  final bool allowNone;

  /// Emoji tiles per row.
  final int emojiColumns;

  /// Column count hint for the caller's icon grid (unused by the picker
  /// itself; kept so callers can align their own grids).
  final int iconColumns;

  @override
  State<EmojiIconPicker> createState() => _EmojiIconPickerState();
}

class _EmojiIconPickerState extends State<EmojiIconPicker> {
  var _tab = 0;
  final _typeController = TextEditingController();
  String? _typeError;

  @override
  void dispose() {
    _typeController.dispose();
    super.dispose();
  }

  /// Accepts only a full emoji glyph: the field commits on every change and
  /// clears itself, keeping "a single emoji" as the invariant.
  void _onTyped(String value) {
    if (value.isEmpty) return;
    if (isEmojiGlyph(value)) {
      widget.onSelected(value);
      _typeController.clear();
      setState(() => _typeError = null);
    } else {
      setState(() => _typeError = 'One emoji only');
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            for (var i = 0; i < 2; i++) ...[
              if (i > 0) SizedBox(width: space.space2),
              Expanded(
                child: _TabButton(
                  key: Key(i == 0 ? 'glyph-tab-icons' : 'glyph-tab-emoji'),
                  label: i == 0 ? 'Icons' : 'Emoji',
                  selected: _tab == i,
                  onTap: () => setState(() => _tab = i),
                ),
              ),
            ],
          ],
        ),
        SizedBox(height: space.space1),
        if (_tab == 0)
          widget.iconBuilder(context, widget.selected ?? '')
        else ...[
          if (widget.allowNone)
            Padding(
              padding: EdgeInsets.only(bottom: space.space2),
              child: TextButton(
                key: const Key('glyph-none'),
                onPressed: widget.onNone,
                child: Text(
                  'None',
                  style: text.label.copyWith(color: colors.muted),
                ),
              ),
            ),
          TextField(
            key: const Key('glyph-type-emoji'),
            controller: _typeController,
            style: text.body.copyWith(color: colors.ink),
            textAlign: TextAlign.center,
            decoration: InputDecoration(
              hintText: 'Type an emoji',
              hintStyle: text.body.copyWith(color: colors.muted),
              errorText: _typeError,
              counterText: '',
              filled: true,
              fillColor: colors.ground,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(radius.radiusSm),
                borderSide: BorderSide.none,
              ),
            ),
            onChanged: _onTyped,
          ),
          SizedBox(height: space.space3),
          for (final group in emojiGroups) ...[
            Text(
              group.label,
              style: text.caption.copyWith(color: colors.muted),
            ),
            SizedBox(height: space.space1),
            Wrap(
              spacing: space.space1,
              runSpacing: space.space1,
              children: [
                for (final emoji in group.emojis)
                  _EmojiTile(
                    key: Key('glyph-emoji-$emoji'),
                    emoji: emoji,
                    selected: widget.selected == emoji,
                    onTap: () => widget.onSelected(emoji),
                  ),
              ],
            ),
            SizedBox(height: space.space3),
          ],
        ],
      ],
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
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
    return Material(
      color: selected ? colors.ink : Colors.transparent,
      borderRadius: BorderRadius.circular(radius.segment),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius.segment),
        child: SizedBox(
          height: 28,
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
}

class _EmojiTile extends StatelessWidget {
  const _EmojiTile({
    required this.emoji,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String emoji;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    return Semantics(
      button: true,
      selected: selected,
      label: 'Emoji $emoji',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius.chip),
        child: Container(
          width: space.space6 + space.space2,
          height: space.space6 + space.space2,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? colors.ink : colors.ground,
            borderRadius: BorderRadius.circular(radius.chip),
          ),
          child: Text(
            emoji,
            style: TextStyle(fontSize: space.space5, height: 1),
          ),
        ),
      ),
    );
  }
}
