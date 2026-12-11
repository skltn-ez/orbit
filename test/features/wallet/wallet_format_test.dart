import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/money/paisa.dart';
import 'package:orbit/features/wallet/ui/wallet_format.dart';

void main() {
  group('formatPaisaShort', () {
    test('formats amounts under 1000 rupees plainly', () {
      expect(formatPaisaShort(0), 'Rs 0');
      expect(formatPaisaShort(50000), 'Rs 500');
      expect(formatPaisaShort(25050), 'Rs 250.50');
      expect(formatPaisaShort(99900), 'Rs 999');
      expect(formatPaisaShort(-50000), '-Rs 500');
    });

    test('formats thousands as K', () {
      expect(formatPaisaShort(100000), 'Rs 1K');
      expect(formatPaisaShort(1010000), 'Rs 10.1K');
      expect(formatPaisaShort(125000), 'Rs 1.3K');
      expect(formatPaisaShort(9990000), 'Rs 99.9K');
      expect(formatPaisaShort(-1010000), '-Rs 10.1K');
    });

    test('formats lakhs as L', () {
      expect(formatPaisaShort(10000000), 'Rs 1L');
      expect(formatPaisaShort(12500000), 'Rs 1.3L');
      expect(formatPaisaShort(150000000), 'Rs 15L');
      expect(formatPaisaShort(-12000000), '-Rs 1.2L');
    });
  });

  group('heroAmountSizeFor', () {
    test('9 chars or fewer use the base tier', () {
      expect(heroAmountSizeFor('a' * 8), HeroAmountSize.full);
      expect(heroAmountSizeFor('Rs 8,370'), HeroAmountSize.full);
      expect(heroAmountSizeFor('a' * 9), HeroAmountSize.full);
    });

    test('10 to 12 chars use the medium tier', () {
      expect(heroAmountSizeFor('a' * 10), HeroAmountSize.medium);
      expect(heroAmountSizeFor('a' * 12), HeroAmountSize.medium);
    });

    test('13 chars or more use the small tier', () {
      expect(heroAmountSizeFor('a' * 13), HeroAmountSize.small);
      expect(heroAmountSizeFor(formatPaisa(12500050)), HeroAmountSize.small);
    });
  });

  group('spendAxisDays', () {
    test('labels 1, 8, 15, 22 and the last day of the month', () {
      expect(spendAxisDays('2026-12'), [1, 8, 15, 22, 31]);
      expect(spendAxisDays('2026-02'), [1, 8, 15, 22, 28]);
      expect(spendAxisDays('2028-02'), [1, 8, 15, 22, 29]);
    });
  });
}
