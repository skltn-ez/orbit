import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/data/quotes.dart';

/// The bundled Today quote list.
void main() {
  test('every quote is short and has no author', () {
    expect(quotes.length, greaterThanOrEqualTo(50));
    for (final quote in quotes) {
      expect(quote.length, lessThanOrEqualTo(40), reason: quote);
      expect(quote.trim(), quote, reason: 'leading/trailing space: $quote');
      expect(quote, isNot(contains('—')), reason: quote);
      expect(quote, isNot(contains(' - ')), reason: 'author line: $quote');
    }
  });

  test('the list has no duplicates', () {
    expect(quotes.toSet().length, quotes.length);
  });
}
