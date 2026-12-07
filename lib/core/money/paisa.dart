/// Money is stored as integer paisa (1 NPR = 100 paisa) — never doubles.
/// This type wraps that integer and knows how to format it for display.
library;

/// An amount of money in integer paisa.
class Paisa {
  const Paisa(this.paisa);

  /// The amount in paisa. Positive for normal amounts; sign is kept as-is.
  final int paisa;

  /// Creates a [Paisa] from a rupee amount (e.g. `Paisa.fromRupees(12.34)`).
  factory Paisa.fromRupees(num rupees) => Paisa((rupees * 100).round());

  /// Zero paisa.
  static const zero = Paisa(0);

  int get rupees => paisa ~/ 100;
  int get remainderPaisa => paisa % 100;

  /// 'Rs 1,234.50' — comma thousands, two decimals, sign before 'Rs'.
  String format() {
    final negative = paisa < 0;
    final abs = paisa.abs();
    final rupeePart = _groupThousands(abs ~/ 100);
    final frac = (abs % 100).toString().padLeft(2, '0');
    return '${negative ? '-' : ''}Rs $rupeePart.$frac';
  }

  @override
  String toString() => format();

  static String _groupThousands(int value) {
    final digits = value.toString();
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
      buffer.write(digits[i]);
    }
    return buffer.toString();
  }
}

/// Formats an integer paisa amount as 'Rs 1,234.50'.
String formatPaisa(int paisa) => Paisa(paisa).format();
