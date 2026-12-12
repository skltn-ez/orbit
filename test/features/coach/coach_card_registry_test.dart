import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/features/coach/domain/coach_card_registry.dart';
import 'package:orbit/features/coach/domain/coach_card_tags.dart';

void main() {
  group('registry coverage', () {
    test('every CoachCardId has an entry', () {
      for (final id in CoachCardId.values) {
        expect(coachCardEntry(id), isNotNull, reason: id.tag);
      }
    });

    test('focus_vs_goal is registered with days=7|30', () {
      final entry = coachCardEntry(CoachCardId.focusVsGoal);
      expect(entry, isNotNull);
      // No args -> the 30-day default; explicit windows validate.
      expect(validateCoachCardParams(CoachCardId.focusVsGoal, ''), {
        'days': 30,
      });
      expect(
        validateCoachCardParams(CoachCardId.focusVsGoal, ' days=7'),
        {'days': 7},
      );
      expect(
        validateCoachCardParams(CoachCardId.focusVsGoal, ' days=14'),
        isNull,
      );
    });
  });

  group('validateCoachCardParams', () {
    test('parameterless cards accept empty args only', () {
      expect(validateCoachCardParams(CoachCardId.habitsWeek, ''), {});
      expect(validateCoachCardParams(CoachCardId.habitsWeek, '   '), {});
      expect(validateCoachCardParams(CoachCardId.habitsWeek, ' days=3'), isNull);
      expect(validateCoachCardParams(CoachCardId.budgetProjection, ''), {});
      expect(validateCoachCardParams(CoachCardId.budgetProjection, ' x=1'), isNull);
    });

    test('weight_trend days accepts 30 and 90, defaults to 30', () {
      expect(
        validateCoachCardParams(CoachCardId.weightTrend, ' days=90'),
        {'days': 90},
      );
      expect(
        validateCoachCardParams(CoachCardId.weightTrend, ''),
        {'days': 30},
      );
      expect(
        validateCoachCardParams(CoachCardId.weightTrend, ' days=45'),
        isNull,
      );
      expect(
        validateCoachCardParams(CoachCardId.weightTrend, ' days=30x'),
        isNull,
      );
    });

    test('habit_whatif validates habit, ranges and schedule', () {
      expect(
        validateCoachCardParams(
          CoachCardId.habitWhatif,
          ' habit=Reading days=7 weeks=12 schedule=keep',
        ),
        {'habit': 'Reading', 'days': 7, 'weeks': 12, 'schedule': 'keep'},
      );
      // Boundaries.
      expect(
        validateCoachCardParams(
          CoachCardId.habitWhatif,
          ' habit=Gym days=2 weeks=4 schedule=change',
        ),
        isNotNull,
      );
      // Out of range.
      expect(
        validateCoachCardParams(CoachCardId.habitWhatif, ' habit=Gym days=1'),
        isNull,
      );
      expect(
        validateCoachCardParams(CoachCardId.habitWhatif, ' habit=Gym weeks=13'),
        isNull,
      );
      // Missing required habit.
      expect(
        validateCoachCardParams(CoachCardId.habitWhatif, ' days=3'),
        isNull,
      );
      expect(
        validateCoachCardParams(CoachCardId.habitWhatif, ' habit='),
        isNull,
      );
      // Unknown key.
      expect(
        validateCoachCardParams(CoachCardId.habitWhatif, ' habit=Gym foo=1'),
        isNull,
      );
    });

    test('habit names may contain spaces', () {
      final params = validateCoachCardParams(
        CoachCardId.habitWhatif,
        ' habit=Morning Run days=4',
      );
      expect(params?['habit'], 'Morning Run');
      expect(params?['days'], 4);
      expect(params?['weeks'], 8);
      expect(params?['schedule'], 'change');
    });

    test('key-looking text inside a value is treated as a key', () {
      // "a=" parses as another key token; 'a' is not registered -> drop.
      expect(
        validateCoachCardParams(CoachCardId.habitWhatif, ' habit=a=b'),
        isNull,
      );
    });
  });

  group('coachCardTagSyntax', () {
    test('parameterless cards print the bare tag', () {
      expect(
        coachCardTagSyntax(coachCardEntry(CoachCardId.habitsWeek)!),
        '[[card:habits_week]]',
      );
    });

    test('parameterized cards print every key with its hint', () {
      final syntax = coachCardTagSyntax(
        coachCardEntry(CoachCardId.habitWhatif)!,
      );
      expect(syntax, contains('habit=name'));
      expect(syntax, contains('days=2-7'));
      expect(syntax, contains('weeks=4-12'));
      expect(syntax, contains('schedule=keep|change'));
      expect(
        coachCardTagSyntax(coachCardEntry(CoachCardId.weightTrend)!),
        '[[card:weight_trend days=30|90]]',
      );
    });
  });
}
