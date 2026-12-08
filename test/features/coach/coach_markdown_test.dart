import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/features/coach/domain/coach_markdown.dart';

void main() {
  group('parseCoachMarkdown — inline', () {
    test('plain text is one regular span', () {
      final blocks = parseCoachMarkdown('Solid week overall.');
      expect(blocks, hasLength(1));
      expect(blocks.single.bullet, isFalse);
      expect(blocks.single.spans, const [CoachSpan('Solid week overall.')]);
      expect(blocks.single.text, 'Solid week overall.');
    });

    test('**bold** becomes a bold span and the asterisks disappear', () {
      final block = parseCoachMarkdown(
        'Your **sleep** streak is the bright spot.',
      ).single;
      expect(block.text, 'Your sleep streak is the bright spot.');
      expect(block.text, isNot(contains('*')));
      expect(block.spans, const [
        CoachSpan('Your '),
        CoachSpan('sleep', bold: true),
        CoachSpan(' streak is the bright spot.'),
      ]);
    });

    test('two bold runs in one line keep their order', () {
      final block = parseCoachMarkdown('**Sleep** up, **gym** down.').single;
      expect(block.text, 'Sleep up, gym down.');
      expect(block.spans.where((s) => s.bold).map((s) => s.text), [
        'Sleep',
        'gym',
      ]);
    });

    test('bold at the very start and end of a line', () {
      expect(
        parseCoachMarkdown('**Sleep** is best.').single.spans.first,
        const CoachSpan('Sleep', bold: true),
      );
      expect(
        parseCoachMarkdown('Best is **sleep**.').single.spans[1],
        const CoachSpan('sleep', bold: true),
      );
    });

    test('an unmatched ** is stripped, not shown', () {
      final block = parseCoachMarkdown('Try **one small change').single;
      expect(block.text, 'Try one small change');
      expect(block.spans.every((span) => !span.bold), isTrue);
    });

    test('stray * and # are removed', () {
      final block = parseCoachMarkdown(
        '### Heading-ish *starred* text',
      ).single;
      expect(block.text, 'Heading-ish starred text');
      expect(block.text, isNot(contains('*')));
      expect(block.text, isNot(contains('#')));
    });

    test('markers never leave double spaces behind', () {
      final block = parseCoachMarkdown('Keep  it   *tight*').single;
      expect(block.text, 'Keep it tight');
    });
  });

  group('parseCoachMarkdown — blocks', () {
    test('- and * lines become bullets', () {
      final blocks = parseCoachMarkdown('- Walk 10 minutes\n* Log lunch');
      expect(blocks, hasLength(2));
      expect(blocks.every((block) => block.bullet), isTrue);
      expect(blocks.map((block) => block.text), ['Walk 10 minutes', 'Log lunch']);
    });

    test('paragraph then bullets, blank lines dropped', () {
      final blocks = parseCoachMarkdown(
        'Two things stand out.\n\n- Sleep is strong\n- Gym slipped\n',
      );
      expect(blocks.map((block) => block.bullet), [false, true, true]);
      expect(blocks.first.text, 'Two things stand out.');
    });

    test('a bold bullet keeps both the bullet and the bold run', () {
      final block = parseCoachMarkdown('- **Sleep** is your anchor').single;
      expect(block.bullet, isTrue);
      expect(block.text, 'Sleep is your anchor');
      expect(block.spans.first, const CoachSpan('Sleep', bold: true));
    });

    test('marker-only lines vanish instead of leaving empty blocks', () {
      expect(parseCoachMarkdown('**\n###\n- \n#').toList(), isEmpty);
    });

    test('empty input yields no blocks', () {
      expect(parseCoachMarkdown(''), isEmpty);
      expect(parseCoachMarkdown('   \n\n'), isEmpty);
    });

    test('CRLF replies parse like LF ones', () {
      final blocks = parseCoachMarkdown('One\r\n- two\r\n');
      expect(blocks.map((block) => block.text), ['One', 'two']);
    });
  });
}
