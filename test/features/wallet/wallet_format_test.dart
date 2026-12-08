import 'package:flutter_test/flutter_test.dart';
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
}
