import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/features/wallet/amount_expr.dart';

/// Feeds [keys] into a fresh [AmountExpr] one press at a time.
AmountExpr exprOf(String keys) {
  final e = AmountExpr();
  for (final k in keys.split(' ')) {
    e.press(k);
  }
  return e;
}

void main() {
  group('plain numbers', () {
    test('digits build a number and evaluate to paisa', () {
      final e = exprOf('6 9 0');
      expect(e.exprText, '690');
      expect(e.hasOperator, isFalse);
      expect(e.resultPaisa, 69000);
      expect(e.isValid, isTrue);
    });

    test('decimals are kept, max 2', () {
      final e = exprOf('1 2 . 5');
      expect(e.resultPaisa, 1250);
      e.press('3');
      e.press('4');
      e.press('5'); // third decimal is dropped
      expect(e.exprText, '12.53');
      expect(e.resultPaisa, 1253);
    });

    test('one dot per number', () {
      final e = exprOf('1 . 2 . 3');
      expect(e.exprText, '1.23');
      expect(e.resultPaisa, 123);
    });

    test('dot after an operator starts 0.', () {
      final e = exprOf('5 + . 5');
      expect(e.exprText, '5 + 0.5');
      expect(e.resultPaisa, 550);
    });

    test('integer part capped at 9 digits', () {
      final e = exprOf(
        '9 9 9 9 9 9 9 9 9 9 9 9',
      );
      expect(e.exprText, '999999999');
      expect(e.resultPaisa, 99999999900);
    });

    test('leading zeros are harmless', () {
      final e = exprOf('0 0 7');
      expect(e.resultPaisa, 700);
    });
  });

  group('operators', () {
    test('precedence: × ÷ before + −', () {
      expect(exprOf('4 5 0 + 1 2 0 × 2').resultPaisa, 69000);
      expect(exprOf('2 + 3 × 4').resultPaisa, 1400);
      expect(exprOf('2 × 3 + 4 × 5').resultPaisa, 2600);
      expect(exprOf('1 0 - 2 × 3').resultPaisa, 400);
    });

    test('left to right inside a level', () {
      expect(exprOf('1 0 - 4 - 3').resultPaisa, 300);
      expect(exprOf('8 ÷ 2 × 3').resultPaisa, 1200);
      expect(exprOf('1 0 0 ÷ 2 ÷ 5').resultPaisa, 1000);
    });

    test('exprText shows the typed expression', () {
      expect(exprOf('4 5 0 + 1 2 0 × 2').exprText, '450 + 120 × 2');
      expect(exprOf('5 − 2').exprText, '5 − 2');
    });

    test('a second operator in a row replaces the last', () {
      final e = exprOf('5 + × 2');
      expect(e.exprText, '5 × 2');
      expect(e.resultPaisa, 1000);
    });

    test('a leading operator is ignored', () {
      expect(exprOf('+ 5').exprText, '5');
      expect(exprOf('× ÷ 5').exprText, '5');
      expect(exprOf('− 5').exprText, '5');
    });

    test('a trailing operator is ignored for the result', () {
      final e = exprOf('4 5 0 +');
      expect(e.exprText, '450 +');
      expect(e.resultPaisa, 45000);
      expect(e.isValid, isTrue);
    });

    test('division by zero is invalid', () {
      final e = exprOf('5 ÷ 0');
      expect(e.resultPaisa, isNull);
      expect(e.isValid, isFalse);
      // Non-zero denominator after more typing evaluates again.
      e.press('backspace');
      e.press('2');
      expect(e.resultPaisa, 250);
    });

    test('zero and negative results are invalid', () {
      expect(exprOf('0').isValid, isFalse);
      expect(exprOf('0').resultPaisa, 0);
      final neg = exprOf('5 - 1 0');
      expect(neg.resultPaisa, -500);
      expect(neg.isValid, isFalse);
    });

    test('rounds to paisa half-up', () {
      expect(exprOf('1 ÷ 3').resultPaisa, 33); // 0.3333 Rs -> 33 paisa
      expect(exprOf('0 . 0 5 ÷ 2').resultPaisa, 3); // 2.5 paisa -> 3
      expect(exprOf('0 . 0 4 ÷ 2').resultPaisa, 2); // 2.0 paisa -> 2
    });

    test('over the 1 crore cap is invalid', () {
      final e = exprOf('9 9 9 9 9 9 9 9'); // Rs 9,99,99,999
      expect(e.resultPaisa, 9999999900);
      expect(e.isValid, isFalse);
      expect(AmountExpr.seedPaisa(1000000000).isValid, isTrue);
      expect(AmountExpr.seedPaisa(1000000001).isValid, isFalse);
    });
  });

  group('backspace', () {
    test('removes digits one at a time', () {
      final e = exprOf('1 2 3');
      e.press('backspace');
      expect(e.exprText, '12');
      e.press('backspace');
      e.press('backspace');
      expect(e.isEmpty, isTrue);
      expect(e.resultPaisa, isNull);
    });

    test('removes a trailing operator', () {
      final e = exprOf('5 +');
      e.press('backspace');
      expect(e.exprText, '5');
    });

    test('removes the dot before the digits before it', () {
      final e = exprOf('1 2 . 5');
      e.press('backspace'); // '12.'
      expect(e.exprText, '12.');
      e.press('backspace'); // '12'
      expect(e.exprText, '12');
      e.press('backspace');
      e.press('backspace');
      expect(e.isEmpty, isTrue);
    });

    test('crosses an operator boundary', () {
      final e = exprOf('5 + 1 2');
      e.press('backspace');
      e.press('backspace'); // number gone
      expect(e.exprText, '5 +');
      e.press('backspace'); // operator gone
      expect(e.exprText, '5');
    });

    test('on empty does nothing', () {
      final e = AmountExpr();
      e.press('backspace');
      expect(e.isEmpty, isTrue);
    });
  });

  group('seed and clear', () {
    test('seedPaisa starts as a plain number', () {
      final e = AmountExpr.seedPaisa(25050);
      expect(e.exprText, '250.50');
      expect(e.resultPaisa, 25050);
      expect(e.hasOperator, isFalse);
      final whole = AmountExpr.seedPaisa(30000);
      expect(whole.exprText, '300');
      expect(whole.resultPaisa, 30000);
    });

    test('clear empties the expression', () {
      final e = exprOf('4 5 0 + 1 2 0 × 2');
      e.clear();
      expect(e.isEmpty, isTrue);
      expect(e.resultPaisa, isNull);
      expect(e.isValid, isFalse);
    });
  });

  group('formatCalcPaisa', () {
    test('groups en-IN and drops .00', () {
      expect(formatCalcPaisa(69000), '690');
      expect(formatCalcPaisa(0), '0');
      expect(formatCalcPaisa(12345650), '1,23,456.50');
      expect(formatCalcPaisa(69050), '690.50');
      expect(formatCalcPaisa(1000000000), '1,00,00,000');
    });

    test('decimals flag keeps .00 when a dot was typed', () {
      expect(formatCalcPaisa(500, decimals: true), '5.00');
      expect(formatCalcPaisa(500), '5');
    });

    test('negative keeps its sign', () {
      expect(formatCalcPaisa(-500), '-5');
    });
  });

  group('groupAmountText', () {
    test('groups the integer part live', () {
      expect(groupAmountText('125000'), '1,25,000');
      expect(groupAmountText('125000.5'), '1,25,000.5');
      expect(groupAmountText('999'), '999');
      expect(groupAmountText('1000'), '1,000');
      expect(groupAmountText('0.5'), '0.5');
    });
  });
}
