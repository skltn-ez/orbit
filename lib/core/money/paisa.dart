/// Money is stored as integer paisa (1 NPR = 100 paisa) — never doubles.
/// This type wraps that integer and knows how to format it for display.
library;

/// Largest allowed transaction amount: Rs 1,00,00,000 = 10^9 paisa.
const int maxTransactionPaisa = 1000000000;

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

  /// 'Rs 1,25,000.50' — Indian (lakh) grouping; '.00' dropped for whole
  /// rupees; sign before 'Rs' for negatives.
  String format() {
    final negative = paisa < 0;
    final abs = paisa.abs();
    final rupeePart = _groupIndian(abs ~/ 100);
    final frac = abs % 100;
    final suffix = frac == 0 ? '' : '.${frac.toString().padLeft(2, '0')}';
    return '${negative ? '-' : ''}Rs $rupeePart$suffix';
  }

  @override
  String toString() => format();

  /// Indian digit grouping: last three digits, then groups of two —
  /// 125000 -> '1,25,000', 999 -> '999', 1000 -> '1,000'.
  static String _groupIndian(int value) {
    final digits = value.toString();
    if (digits.length <= 3) return digits;
    final last3 = digits.substring(digits.length - 3);
    final head = digits.substring(0, digits.length - 3);
    final buffer = StringBuffer();
    for (var i = 0; i < head.length; i++) {
      if (i > 0 && (head.length - i) % 2 == 0) buffer.write(',');
      buffer.write(head[i]);
    }
    return '$buffer,$last3';
  }
}

/// Formats an integer paisa amount as 'Rs 1,25,000.50' ('.00' dropped).
String formatPaisa(int paisa) => Paisa(paisa).format();

/// Parses user input into integer paisa. Accepts "1250", "1250.5",
/// "1,250.50" (commas anywhere are ignored). Returns null for empty,
/// non-numeric, negative, zero, more than 2 decimals, or amounts over
/// [maxTransactionPaisa]. Never uses floating point.
int? parsePaisa(String text) {
  var t = text.trim().replaceAll(',', '');
  if (t.isEmpty || t.startsWith('-') || t.startsWith('+')) return null;
  final dot = t.indexOf('.');
  String intPart;
  String fracPart;
  if (dot == -1) {
    intPart = t;
    fracPart = '';
  } else {
    if (t.indexOf('.', dot + 1) != -1) return null; // two dots
    intPart = t.substring(0, dot);
    fracPart = t.substring(dot + 1);
    if (fracPart.length > 2) return null;
  }
  if (intPart.isEmpty) intPart = '0';
  if (!RegExp(r'^\d+$').hasMatch(intPart)) return null;
  if (fracPart.isNotEmpty && !RegExp(r'^\d+$').hasMatch(fracPart)) {
    return null;
  }
  final rupees = int.tryParse(intPart);
  if (rupees == null) return null;
  final frac = fracPart.isEmpty ? 0 : int.parse(fracPart.padRight(2, '0'));
  final paisa = rupees * 100 + frac;
  if (paisa <= 0 || paisa > maxTransactionPaisa) return null;
  return paisa;
}
