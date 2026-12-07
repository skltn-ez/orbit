import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/money/paisa.dart';

void main() {
  group('Paisa.format', () {
    test('zero', () {
      expect(const Paisa(0).format(), 'Rs 0.00');
      expect(formatPaisa(0), 'Rs 0.00');
    });

    test('under one rupee', () {
      expect(const Paisa(50).format(), 'Rs 0.50');
      expect(const Paisa(1).format(), 'Rs 0.01');
      expect(const Paisa(99).format(), 'Rs 0.99');
    });

    test('thousands separators', () {
      expect(const Paisa(123450).format(), 'Rs 1,234.50');
      expect(const Paisa(100000).format(), 'Rs 1,000.00');
      expect(const Paisa(123456789).format(), 'Rs 1,234,567.89');
    });

    test('large numbers', () {
      expect(
        const Paisa(99999999900).format(),
        'Rs 999,999,999.00',
      );
    });

    test('negative amounts keep their sign', () {
      expect(const Paisa(-150).format(), '-Rs 1.50');
    });
  });

  test('fromRupees converts to paisa', () {
    expect(Paisa.fromRupees(12.34).paisa, 1234);
    expect(Paisa.fromRupees(0).paisa, 0);
  });
}
