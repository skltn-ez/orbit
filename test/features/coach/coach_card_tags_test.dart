import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/features/coach/domain/coach_card_tags.dart';

/// The text parts of a parsed reply, joined — handy for assertions.
String _textOf(List<CoachReplyPart> parts) => parts
    .whereType<CoachTextPart>()
    .map((part) => part.text)
    .join('\n');

List<CoachCardRequest> _cardsOf(List<CoachReplyPart> parts) => parts
    .whereType<CoachCardPart>()
    .map((part) => part.card)
    .toList();

List<CoachCardId> _cardIdsOf(List<CoachReplyPart> parts) =>
    _cardsOf(parts).map((card) => card.id).toList();

/// A tag line that parses for [card] — parameterized cards need valid args.
String _tagFor(CoachCardId card) => switch (card) {
  CoachCardId.habitWhatif => '[[card:habit_whatif habit=Gym]]',
  _ => '[[card:${card.tag}]]',
};

void main() {
  group('every allowed id', () {
    test('parses to its card', () {
      for (final card in CoachCardId.values) {
        final parts = parseCoachReply(_tagFor(card));
        expect(_cardIdsOf(parts), [card], reason: card.tag);
        expect(_textOf(parts), isEmpty, reason: card.tag);
      }
    });

    test('the id list is exactly the documented ten', () {
      expect(CoachCardId.values.map((card) => card.tag), [
        'habits_week',
        'fuel_today',
        'weight_trend',
        'wallet_month',
        'budget_status',
        'plan_today',
        'next_exam',
        'habit_whatif',
        'budget_projection',
        'focus_vs_goal',
      ]);
    });
  });

  group('text and cards', () {
    test('text before and after a tag keeps its order', () {
      final parts = parseCoachReply(
        'Your sleep streak is carrying the week.\n'
        '[[card:habits_week]]\n'
        'Keep the gym slot on Monday.',
      );
      expect(parts, hasLength(3));
      expect(parts[0], const CoachTextPart('Your sleep streak is carrying the week.'));
      expect(
        parts[1],
        const CoachCardPart(CoachCardRequest(CoachCardId.habitsWeek)),
      );
      expect(parts[2], const CoachTextPart('Keep the gym slot on Monday.'));
    });

    test('two cards with text between them', () {
      final parts = parseCoachReply(
        'Money first.\n[[card:wallet_month]]\nAnd the budget:\n'
        '[[card:budget_status]]',
      );
      expect(_cardIdsOf(parts), [
        CoachCardId.walletMonth,
        CoachCardId.budgetStatus,
      ]);
      expect(_textOf(parts), 'Money first.\nAnd the budget:');
    });

    test('surrounding spaces and tabs around a tag are fine', () {
      final parts = parseCoachReply('  [[card:fuel_today]]\t');
      expect(_cardIdsOf(parts), [CoachCardId.fuelToday]);
    });

    test('a reply with no tags is one text part', () {
      final parts = parseCoachReply('Just an answer.\nSecond line.');
      expect(parts, [const CoachTextPart('Just an answer.\nSecond line.')]);
    });

    test('an empty reply has no parts', () {
      expect(parseCoachReply(''), isEmpty);
      expect(parseCoachReply('   \n\n  '), isEmpty);
    });

    test('CRLF replies parse like LF ones', () {
      final parts = parseCoachReply('Hi\r\n[[card:plan_today]]\r\nBye');
      expect(_cardIdsOf(parts), [CoachCardId.planToday]);
      expect(_textOf(parts), 'Hi\nBye');
    });

    test('blank lines around a card do not create empty text parts', () {
      final parts = parseCoachReply('\n\n[[card:next_exam]]\n\n');
      expect(
        parts,
        [const CoachCardPart(CoachCardRequest(CoachCardId.nextExam))],
      );
    });
  });

  group('cards with parameters', () {
    test('a parameterized tag carries its validated params', () {
      final parts = parseCoachReply(
        'What if?\n'
        '[[card:habit_whatif habit=Morning Run days=5 weeks=6 schedule=keep]]',
      );
      expect(parts, hasLength(2));
      final card = _cardsOf(parts).single;
      expect(card.id, CoachCardId.habitWhatif);
      expect(card.params, {
        'habit': 'Morning Run',
        'days': 5,
        'weeks': 6,
        'schedule': 'keep',
      });
    });

    test('omitted params take their registry defaults', () {
      final parts = parseCoachReply('[[card:weight_trend]]');
      expect(_cardsOf(parts).single.params, {'days': 30});
      final whatIf = parseCoachReply(
        '[[card:habit_whatif habit=Gym]]',
      );
      expect(_cardsOf(whatIf).single.params, {
        'habit': 'Gym',
        'days': 3,
        'weeks': 8,
        'schedule': 'change',
      });
    });

    test('an invalid param drops the whole card, text survives', () {
      for (final tag in [
        '[[card:habit_whatif habit=Gym days=9]]', // days out of range
        '[[card:habit_whatif habit=Gym days=two]]', // not an int
        '[[card:habit_whatif habit=Gym schedule=maybe]]', // bad choice
        '[[card:habit_whatif days=3]]', // missing required habit
        '[[card:habit_whatif habit=Gym bogus=1]]', // unknown key
        '[[card:weight_trend days=45]]', // not 30 or 90
        '[[card:habits_week days=3]]', // parameterless card + params
        '[[card:budget_projection x=y]]', // parameterless card + params
        '[[card:habit_whatif habit=]]', // empty required value
      ]) {
        final parts = parseCoachReply('Before\n$tag\nAfter');
        expect(_cardsOf(parts), isEmpty, reason: tag);
        expect(_textOf(parts), 'Before\nAfter', reason: tag);
      }
    });

    test('a duplicated key drops the card', () {
      final parts = parseCoachReply(
        '[[card:habit_whatif habit=Gym habit=Run]]',
      );
      expect(_cardsOf(parts), isEmpty);
    });

    test('stray text inside the tag args drops the card', () {
      // "90 junk" is not an integer, so the whole card is dropped.
      final parts = parseCoachReply(
        '[[card:weight_trend days=90 junk]]',
      );
      expect(_cardsOf(parts), isEmpty);
    });

    test('a parameterized tag glued into a sentence is stripped', () {
      final parts = parseCoachReply(
        'Try [[card:weight_trend days=90]] maybe.',
      );
      expect(_cardsOf(parts), isEmpty);
      expect(_textOf(parts), 'Try  maybe.');
    });
  });

  group('unknown and malformed tags', () {
    test('an unknown id is dropped silently', () {
      final parts = parseCoachReply(
        'Try this.\n[[card:mood_week]]\nThat is all.',
      );
      expect(parts, [const CoachTextPart('Try this.\nThat is all.')]);
    });

    test('malformed tags are dropped and never shown', () {
      for (final tag in [
        '[[card:]]',
        '[[card:habits_week',
        '[[card:Habits_Week]]',
        '[[card:habits week]]',
        '[[card]]',
        '[card:habits_week]',
      ]) {
        final parts = parseCoachReply('Before\n$tag\nAfter');
        expect(_cardsOf(parts), isEmpty, reason: tag);
        final text = _textOf(parts);
        expect(text, isNot(contains('[[')), reason: tag);
        expect(text, isNot(contains('card:')), reason: tag);
        expect(text, 'Before\nAfter', reason: tag);
      }
    });

    test('a tag glued into a sentence is stripped, not turned into a card', () {
      final parts = parseCoachReply(
        'Your habits [[card:habits_week]] look steady.',
      );
      expect(_cardsOf(parts), isEmpty);
      expect(_textOf(parts), 'Your habits  look steady.');
      expect(_textOf(parts), isNot(contains('[')));
    });

    test('an unknown tag glued into a sentence leaves clean text', () {
      final parts = parseCoachReply('Here: [[card:budget_left]] done.');
      expect(_cardsOf(parts), isEmpty);
      expect(_textOf(parts), 'Here:  done.');
    });
  });

  group('the two-card cap', () {
    test('three cards keep the first two', () {
      final parts = parseCoachReply(
        'A\n[[card:habits_week]]\nB\n[[card:fuel_today]]\nC\n'
        '[[card:wallet_month]]',
      );
      expect(_cardIdsOf(parts), [
        CoachCardId.habitsWeek,
        CoachCardId.fuelToday,
      ]);
      // The prose around the dropped third tag still shows.
      expect(_textOf(parts), 'A\nB\nC');
      expect(_textOf(parts), isNot(contains('wallet_month')));
    });

    test('a card with bad params does not use up a slot', () {
      final parts = parseCoachReply(
        '[[card:habit_whatif habit=Gym days=99]]\n'
        '[[card:plan_today]]\n[[card:next_exam]]\n[[card:wallet_month]]',
      );
      expect(_cardIdsOf(parts), [
        CoachCardId.planToday,
        CoachCardId.nextExam,
      ]);
    });

    test('an unknown tag does not use up a slot', () {
      final parts = parseCoachReply(
        '[[card:nonsense]]\n[[card:plan_today]]\n[[card:next_exam]]',
      );
      expect(_cardIdsOf(parts), [
        CoachCardId.planToday,
        CoachCardId.nextExam,
      ]);
    });

    test('the cap is two', () {
      expect(coachReplyMaxCards, 2);
    });
  });
}
