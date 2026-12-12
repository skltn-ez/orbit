import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/features/notes/domain/note_body.dart';

/// Note body checklist format: `- [ ] text` / `- [x] text` lines stored
/// inside the plain body string.
void main() {
  group('parseNoteBody', () {
    test('plain text stays plain', () {
      final lines = parseNoteBody('hello\nworld');
      expect(lines, hasLength(2));
      expect(lines[0].isItem, isFalse);
      expect(lines[0].text, 'hello');
      expect(lines[1].text, 'world');
    });

    test('checklist markers become items', () {
      final lines = parseNoteBody('- [ ] buy milk\n- [x] done thing\n- [X] caps');
      expect(lines[0].isItem, isTrue);
      expect(lines[0].checked, isFalse);
      expect(lines[0].text, 'buy milk');
      expect(lines[1].checked, isTrue);
      expect(lines[1].text, 'done thing');
      expect(lines[2].checked, isTrue);
      expect(lines[2].text, 'caps');
    });

    test('bare marker is an empty item', () {
      final lines = parseNoteBody('- [ ]');
      expect(lines.single.isItem, isTrue);
      expect(lines.single.text, '');
    });

    test('near-miss markers stay plain', () {
      for (final raw in [
        '- [] not an item',
        '- [y] not an item',
        '-[ ] no space',
        ' - [ ] leading space',
        'x - [ ] not at start',
      ]) {
        final lines = parseNoteBody(raw);
        expect(lines.single.isItem, isFalse, reason: raw);
        expect(lines.single.text, raw);
      }
    });
  });

  group('round-trip', () {
    for (final body in [
      '',
      'plain note',
      'two\nlines',
      '- [ ] buy milk',
      '- [x] done thing',
      '- [ ] buy milk\nplain line\n- [x] done\n- [ ] last',
      '- [ ]',
      'trailing space  ',
      '- [ ]  double space kept',
    ]) {
      test('serialize(parse($body)) is identical', () {
        expect(serializeNoteBody(parseNoteBody(body)), body);
      });
    }
  });

  group('noteChecklistStats', () {
    test('null without items', () {
      expect(noteChecklistStats('just text'), isNull);
      expect(noteChecklistStats(''), isNull);
    });

    test('counts done of total', () {
      final stats = noteChecklistStats(
        '- [ ] a\n- [x] b\n- [ ] c\n- [x] d\nplain',
      );
      expect(stats, isNotNull);
      expect(stats!.done, 2);
      expect(stats.total, 4);
    });
  });

  group('notePreviewText', () {
    test('strips checklist markers', () {
      expect(
        notePreviewText('- [ ] buy milk\n- [x] done thing'),
        'buy milk\ndone thing',
      );
    });

    test('keeps plain lines', () {
      expect(notePreviewText('hello\n- [ ] item'), 'hello\nitem');
    });
  });
}
