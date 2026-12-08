import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/money/paisa.dart';

void main() {
  group('Paisa.format', () {
    test('zero drops decimals', () {
      expect(const Paisa(0).format(), 'Rs 0');
      expect(formatPaisa(0), 'Rs 0');
    });

    test('under one rupee', () {
      expect(const Paisa(50).format(), 'Rs 0.50');
      expect(const Paisa(1).format(), 'Rs 0.01');
      expect(const Paisa(99).format(), 'Rs 0.99');
    });

    test('whole rupees drop .00', () {
      expect(const Paisa(100000).format(), 'Rs 1,000');
      expect(const Paisa(125000).format(), 'Rs 1,250');
    });

    test('Indian (lakh) grouping', () {
      expect(const Paisa(123450).format(), 'Rs 1,234.50');
      expect(const Paisa(12500050).format(), 'Rs 1,25,000.50');
      expect(const Paisa(100000000).format(), 'Rs 10,00,000');
      expect(
        const Paisa(12345678900).format(),
        'Rs 12,34,56,789',
      );
    });

    test('negative amounts keep their sign', () {
      expect(const Paisa(-150).format(), '-Rs 1.50');
      expect(const Paisa(-125000).format(), '-Rs 1,250');
    });
  });

  test('fromRupees converts to paisa', () {
    expect(Paisa.fromRupees(12.34).paisa, 1234);
    expect(Paisa.fromRupees(0).paisa, 0);
  });

  group('parsePaisa', () {
    test('plain and decimal inputs', () {
      expect(parsePaisa('1250'), 125000);
      expect(parsePaisa('1250.5'), 125050);
      expect(parsePaisa('0.5'), 50);
      expect(parsePaisa(' 42 '), 4200);
    });

    test('comma grouping is ignored', () {
      expect(parsePaisa('1,250.50'), 125050);
      expect(parsePaisa('1,00,000'), 10000000);
      expect(parsePaisa('1,2,3'), 12300);
    });

    test('rejects invalid input', () {
      for (final bad in [
        '',
        '   ',
        'abc',
        '-',
        '-5',
        '+5',
        '0',
        '0.00',
        '1.234', // more than 2 decimals
        '1.2.3',
        '.',
        'Rs 100',
      ]) {
        expect(parsePaisa(bad), isNull, reason: '"$bad" should be rejected');
      }
    });

    test('rejects amounts over Rs 1,00,00,000', () {
      expect(parsePaisa('10000000'), 1000000000); // exactly Rs 1 crore: ok
      expect(parsePaisa('10000000.01'), isNull);
      expect(parsePaisa('99999999'), isNull);
    });
  });
}
